// Invo — paste into a spreadsheet-bound Apps Script project.
// Enable the Google Sheets advanced service, then run setupInvo once.
const HEADER = {
  inv_no:'Invoice no.', inv_dt:'Invoice date', rev_cg:'Reverse charge',
  state:'State', sta_cd:'State code', tra_md:'Transport mode', veh_no:'Vehicle number',
  dt_sup:'Supply date', pl_sup:'Place of supply',
  r_name:'Receiver', r_add:'Receiver address', r_gst:'Receiver GSTIN', r_ph:'Receiver phone',
  r_stat:'Receiver state', r_s_cd:'Receiver state code',
  s_name:'Consignee', s_add:'Consignee address', s_gst:'Consignee GSTIN', s_ph:'Consignee phone',
  s_stat:'Consignee state', s_s_cd:'Consignee state code',
  amt_bt:'Before tax', cgst:'CGST', sgst:'SGST', igst:'IGST', cess:'CESS',
  txgst:'GST total', gst_rv:'GST on reverse charge', tax_at:'After tax', w_amt:'Amount in words',
  b_det:'Bank details', termc:'Terms and conditions'
};
const LINE = {
  sl_no:'Sl no.', prod:'Product / service', hsn:'HSN', uom:'UOM', qty:'Quantity',
  rate:'Rate', amt:'Amount', dis:'Discount', taxable:'Taxable value', tax:'Tax',
  cgst_r:'CGST %', cgst_a:'CGST amount', sgst_r:'SGST %', sgst_a:'SGST amount',
  igst_r:'IGST %', igst_a:'IGST amount', cess_r:'CESS %', cess_a:'CESS amount', total:'Line total'
};
const TABS = {
  Invoices:[...Object.values(HEADER),'Invoice ID','Revision','Synced UTC','Item count'],
  Items:['Invoice no.','Invoice date',...Object.values(LINE),'Invoice ID'],
  Deleted:['Invoice ID','Deleted UTC']
};
const NUMBERS = new Set(('rev_cg amt_bt cgst sgst igst cess txgst gst_rv tax_at sl_no qty rate amt dis taxable tax cgst_r cgst_a sgst_r sgst_a igst_r igst_a cess_r cess_a total').split(' '));

function setupInvo() {
  const book = SpreadsheetApp.getActiveSpreadsheet();
  const props = PropertiesService.getScriptProperties();
  if (typeof Sheets === 'undefined') throw Error('Add Google Sheets API under Services first.');
  if (props.getProperty('book') && props.getProperty('book') !== book.getId()) throw Error('Wrong spreadsheet.');
  for (const [name, columns] of Object.entries(TABS)) {
    const sheet = book.getSheetByName(name) || book.insertSheet(name);
    if (sheet.getLastRow()) {
      checkColumns_(sheet.getDataRange().getValues()[0], columns);
      continue;
    }
    const extra = columns.length - sheet.getMaxColumns();
    if (extra > 0) sheet.insertColumnsAfter(sheet.getMaxColumns(),extra);
    sheet.getRange(1,1,1,columns.length).setValues([columns]).setFontWeight('bold')
      .setBackground('#192538').setFontColor('#ffffff');
    sheet.setFrozenRows(1);
    sheet.setFrozenColumns(name === 'Deleted' ? 0 : 2);
    sheet.setColumnWidths(1,columns.length,155);
    sheet.setTabColor(name === 'Invoices' ? '#ec6729' : '#0b877f');
  }
  const key = props.getProperty('key') || (Utilities.getUuid()+Utilities.getUuid()).replace(/-/g,'');
  props.setProperties({book:book.getId(),key:key});
  SpreadsheetApp.flush();
  SpreadsheetApp.getUi().showModalDialog(HtmlService.createHtmlOutput(
    '<p>Copy this private key into Invo on each trusted device.</p><input readonly style="width:100%" onclick="this.select()" value="'+key+'">'
  ).setHeight(110),'Invo connection key');
}

function checkColumns_(actual, expected) {
  if (JSON.stringify(actual) !== JSON.stringify(expected)) throw Error('Unexpected sheet columns.');
}

function reply_(data) {
  return ContentService.createTextOutput(JSON.stringify(data)).setMimeType(ContentService.MimeType.JSON);
}

function doPost(e) {
  const props = PropertiesService.getScriptProperties();
  const key = props.getProperty('key');
  let req;
  try { req = JSON.parse(e.postData.contents); } catch (_) { return reply_({error:'Invalid request.'}); }
  if (!key || !req || req.key !== key) return reply_({error:'Check the private connection key.'});
  const book = props.getProperty('book');
  if (!book || req.version !== 1 || (req.book && req.book !== book))
    return reply_({error:'Spreadsheet or API version mismatch.'});
  const lock = LockService.getScriptLock();
  if (!lock.tryLock(15000)) return reply_({error:'Sheets is busy. Try again.'});
  try {
    const spreadsheet = SpreadsheetApp.openById(book);
    const tabs = {};
    for (const [name, columns] of Object.entries(TABS)) {
      const sheet = spreadsheet.getSheetByName(name);
      const rows = sheet.getDataRange().getValues();
      checkColumns_(rows.shift(), columns);
      tabs[name] = {id:sheet.getSheetId(), rows};
    }
    const result = process_(req, tabs);
    if (result.requests.length) {
      Sheets.Spreadsheets.batchUpdate({requests:result.requests},book);
    }
    return reply_({version:1,book,...result.response});
  } catch (err) {
    return reply_({error:err instanceof InputError ? err.message :
      'Sheets could not confirm the operation. Refresh before retrying. Check setup and sheet structure.'});
  } finally { lock.releaseLock(); }
}

class InputError extends Error {}
function require_(ok,message) { if (!ok) throw new InputError(message); }

function clean_(schema,obj) {
  const out = {};
  for (const key of Object.keys(schema)) {
    const v = obj[key];
    if ((key === 'inv_dt' || key === 'dt_sup') && v === null) { out[key]=null; continue; }
    require_(NUMBERS.has(key) ? Number.isFinite(v) : typeof v === 'string','Invalid invoice field: '+key);
    out[key] = v;
  }
  return out;
}

function numberKey_(h) {
  const n = h.inv_no.trim().toUpperCase().replace(/^0+(?=\d+$)/,'');
  require_(n && (!h.inv_dt || /^\d{4}-\d\d-\d\d$/.test(h.inv_dt)), 'Check invoice number and date.');
  return (h.inv_dt || 'undated').slice(0,7)+'/'+n;
}

function parse_(schema, row) {
  const obj = {};
  Object.keys(schema).forEach((key,i) => {
    obj[key] = (key === 'inv_dt' || key === 'dt_sup') && row[i] === '' ? null : row[i];
  });
  return clean_(schema,obj);
}

// Explicit stringValue keeps leading zeroes, phone numbers and formula-like text literal.
function cells_(values) {
  return {values:values.map(v=>({userEnteredValue: typeof v === 'number' ?
    {numberValue:v} : {stringValue:v == null ? '' : v}}))};
}
function append_(sheet,rows) {
  return {appendCells:{sheetId:sheet.id,rows:rows.map(cells_),fields:'userEnteredValue'}};
}
function remove_(sheet,index) {
  return {deleteDimension:{range:{sheetId:sheet.id,dimension:'ROWS',startIndex:index+1,endIndex:index+2}}};
}

function process_(req,tabs) {
  const invoices = new Map(), numbers = new Map(), requests = [];
  const deleted = tabs.Deleted.rows.map(r=>r[0]);
  const offset = Object.keys(HEADER).length;
  tabs.Invoices.rows.forEach((row,index)=>{
    const header = parse_(HEADER,row);
    const id = row[offset], rev = row[offset+1], key = numberKey_(header);
    if (!id || !rev || invoices.has(id) || numbers.has(key)) throw Error('Invalid invoice index');
    invoices.set(id,{id,rev,header,items:[],index});
    numbers.set(key,id);
  });
  const lineId = 2 + Object.keys(LINE).length;
  tabs.Items.rows.forEach(row=>{
    const item = parse_(LINE,row.slice(2));
    invoices.get(row[lineId]).items.push(item);
  });
  for (const inv of invoices.values()) {
    if (inv.items.length !== tabs.Invoices.rows[inv.index][offset+3]) throw Error('Missing invoice items');
    inv.items.sort((a,b)=>a.sl_no-b.sl_no);
  }
  const snapshot = () => ({invoices:Array.from(invoices.values(),({id,rev,header,items})=>({id,rev,header,items})),deleted});
  if (req.action === 'pull') return {requests,response:snapshot()};
  const now = new Date().toISOString();
  const adding = [], lines = [], links = [];
  const isImport = req.action === 'connect';
  require_(isImport || req.action === 'save' || req.action === 'delete','Unknown action.');
  for (const change of isImport ? req.invoices : [req.invoice]) {
    const old = invoices.get(change.id);
    if (change.id) {
      require_(!isImport && old && old.rev === change.rev,
        'This invoice changed or was deleted on another device. Refresh the dashboard and reopen it.');
      for (let i=tabs.Items.rows.length-1;i>=0;i--) {
        if (tabs.Items.rows[i][lineId]===old.id) requests.push(remove_(tabs.Items,i));
      }
    }
    if (req.action === 'delete') {
      require_(old,'Missing invoice.');
      requests.push(remove_(tabs.Invoices,old.index),append_(tabs.Deleted,[[old.id,now]]));
      return {requests,response:{removed:old.id}};
    }
    const header = clean_(HEADER,change.header);
    const items = change.items.map(item=>clean_(LINE,{...item,taxable:item.amt}));
    const key = numberKey_(header);
    const same = invoices.get(numbers.get(key));
    if (same && same!==old) {
      if (isImport && !links.some(link=>link.id===same.id) &&
          JSON.stringify([header,items])===JSON.stringify([same.header,same.items])) {
        links.push({local:change.local,id:same.id,rev:same.rev});
        continue;
      }
      throw new InputError('Invoice '+key+' already exists. Choose a different number or refresh the dashboard.');
    }
    const id = old ? old.id : Utilities.getUuid(), rev = Utilities.getUuid();
    const head = [...Object.values(header),id,rev,now,items.length];
    if (old) {
      requests.push({updateCells:{start:{sheetId:tabs.Invoices.id,rowIndex:old.index+1,columnIndex:0},
        rows:[cells_(head)],fields:'userEnteredValue'}});
    } else adding.push(head);
    for (const item of items) lines.push([header.inv_no,header.inv_dt,...Object.values(item),id]);
    invoices.set(id,{id,rev,header,items});
    numbers.set(key,id);
    links.push({local:change.local,id,rev});
  }
  if (adding.length) requests.push(append_(tabs.Invoices,adding));
  if (lines.length) requests.push(append_(tabs.Items,lines));
  return {requests,response:isImport ? {...snapshot(),links} : links[0]};
}
