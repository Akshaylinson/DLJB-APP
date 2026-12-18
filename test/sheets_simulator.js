// Run the deployed handler with a temporary JSON workbook and simulated Google APIs.
const fs = require('node:fs');
const vm = require('node:vm');
const {randomUUID} = require('node:crypto');
const file = process.argv[2];
const props = {key:'a'.repeat(64), book:'test'};
const tabs = fs.existsSync(file) ? JSON.parse(fs.readFileSync(file,'utf8')) : {};
const spreadsheet = {
  getId: () => 'test',
  insertSheet(name) {
    tabs[name] = [];
    return this.getSheetByName(name);
  },
  getSheetByName(name) {
    if (!tabs[name]) return null;
    return {
      getSheetId: () => name,
      getLastRow: () => tabs[name].length,
      getDataRange: () => ({getValues: () => tabs[name].slice()}),
      getMaxColumns: () => 26,
      insertColumnsAfter() {}, setFrozenRows() {}, setFrozenColumns() {},
      setColumnWidths() {}, setTabColor() {},
      getRange: () => ({
        setValues(rows) { tabs[name] = rows; return this; },
        setFontWeight() { return this; },
        setBackground() { return this; },
        setFontColor() { return this; },
      }),
    };
  }
};
function decode(row) {
  return row.values.map(cell=>cell.userEnteredValue.stringValue ?? cell.userEnteredValue.numberValue);
}
function batchUpdate({requests}) {
  for(const {appendCells:a,updateCells:u,deleteDimension:d} of requests) {
    if (a) tabs[a.sheetId].push(...a.rows.map(decode));
    else if(u) tabs[u.start.sheetId][u.start.rowIndex]=decode(u.rows[0]);
    else if(d) tabs[d.range.sheetId].splice(d.range.startIndex,d.range.endIndex-d.range.startIndex);
    else throw Error('Unexpected request');
  }
  fs.writeFileSync(file,JSON.stringify(tabs));
}
const context = vm.createContext({
  PropertiesService:{getScriptProperties:()=>({getProperty:k=>props[k],setProperties:v=>Object.assign(props,v)})},
  LockService:{getScriptLock:()=>({tryLock:()=>true,releaseLock:()=>{}})},
  Utilities:{getUuid:randomUUID},
  SpreadsheetApp:{openById:()=>spreadsheet,getActiveSpreadsheet:()=>spreadsheet,
    flush() {},getUi:()=>({showModalDialog() {}})},
  HtmlService:{createHtmlOutput:()=>({setHeight() {}})},
  Sheets:{Spreadsheets:{batchUpdate}},
  ContentService:{createTextOutput:text=>({setMimeType:()=>text}),MimeType:{JSON:'json'}},
  tabs, request:fs.readFileSync(0, 'utf8')
});
const output=vm.runInContext(fs.readFileSync('google_sheets/Code.gs','utf8')+`
  setupInvo();
  doPost({postData:{contents:request}});
`,context);
process.stdout.write(output);
