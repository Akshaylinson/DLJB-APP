import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../db/app_database.dart';
import '../db/settings_db.dart';
import '../models/sales_hdr.dart';
import '../models/sales_ln.dart';
import '../utils/amount_words.dart';

const _kB = PdfColors.black;
const _kG = PdfColors.grey300;
const _bs = pw.BorderSide(color: _kB, width: 0.8);
const _bst = pw.BorderSide(color: _kB, width: 1.0);

// Fixed heights for each section so we can compute the table spacer precisely
const _kHeaderH = 100.0;
const _kInfoH = 56.0;
const _kPartyH = 118.0;
const _kTableHeaderH = 48.0; // top(32) + sub(16)
const _kTableTotH = 26.0;
const _kBottomH = 170.0;
const _kFooterH = 12.0;
const _kPageH = 595.0; // A4 landscape height minus margins (842 - 28 margins ≈ 814... use 595 = A4 width)
// A4 landscape: 841.89 x 595.28 pt, minus 28pt vertical margins = 567pt usable
const _kUsableH = 567.0;
const _kRowH = 20.0;

class InvoicePdfClassic {
  static Future<pw.Document> build(SalesHdr hdr, List<SalesLn> lines) async {
    final strings = await AppDatabase.getDefaultStrings();
    final companyName = (strings[SettingsDb.keyCoName] ?? '').trim();
    final companyAdd = (strings[SettingsDb.keyCoAdd] ?? '').trim();
    final companyPh = (strings[SettingsDb.keyCoPhone] ?? '').trim();
    final companyGst = (strings[SettingsDb.keyCoGst] ?? '').trim();

    final doc = pw.Document(
      theme: pw.ThemeData.withFont(
        base: pw.Font.helvetica(),
        bold: pw.Font.helveticaBold(),
      ),
    );

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        build: (_) => _page(hdr, lines, companyName, companyAdd, companyPh, companyGst),
      ),
    );
    return doc;
  }

  static pw.Widget _page(
    SalesHdr hdr,
    List<SalesLn> lines,
    String coName,
    String coAdd,
    String coPh,
    String coGst,
  ) {
    // Calculate how much vertical space the table body (spacer) gets
    final fixedH = _kHeaderH + _kInfoH + _kPartyH + _kTableHeaderH + _kTableTotH + _kBottomH + _kFooterH + 6;
    final dataH = lines.length * _kRowH;
    final spacerH = (_kUsableH - fixedH - dataH).clamp(0.0, 300.0);

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        _header(coName, coAdd, coPh, coGst),
        _infoRows(hdr),
        _partyRow(hdr),
        _table(lines, spacerH),
        _bottom(hdr, lines, coName),
        pw.SizedBox(height: 3),
        _footer(),
      ],
    );
  }

  // ── Header ────────────────────────────────────────────────────────────────
  static pw.Widget _header(String coName, String coAdd, String coPh, String coGst) {
    final name = coName.isNotEmpty ? coName.toUpperCase() : 'D.L.J.B INDUSTRIES';

    // Company block spans full width so text is truly centered on the page
    final companyBlock = pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      mainAxisAlignment: pw.MainAxisAlignment.center,
      children: [
        pw.Text(
          name,
          style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
          textAlign: pw.TextAlign.center,
        ),
        if (coAdd.isNotEmpty || coPh.isNotEmpty)
          pw.Text(
            [if (coAdd.isNotEmpty) coAdd, if (coPh.isNotEmpty) 'Phone : $coPh'].join(', '),
            style: const pw.TextStyle(fontSize: 9),
            textAlign: pw.TextAlign.center,
          ),
        if (coGst.isNotEmpty)
          pw.Text(
            'GSTIN : $coGst',
            style: const pw.TextStyle(fontSize: 9),
            textAlign: pw.TextAlign.center,
          ),
        pw.SizedBox(height: 2),
        pw.Text(
          'INVOICE',
          style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
          textAlign: pw.TextAlign.center,
        ),
      ],
    );

    // Three equal-height bordered rows, stacked on the right
    final copyBoxes = pw.Container(
      width: 210,
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          _copyRow('Original For Receipent'),
          _copyRow('Duplicate for Supplier/Transporter'),
          _copyRow('Triplicate for Supplier'),
        ],
      ),
    );

    // Use a Stack so the company block centers over the FULL page width
    // while the copy boxes sit in the top-right corner
    return pw.SizedBox(
      height: _kHeaderH,
      child: pw.Stack(
        children: [
          // Full-width centered company info
          pw.Positioned.fill(
            child: pw.Center(child: companyBlock),
          ),
          // Copy boxes pinned to top-right
          pw.Positioned(
            top: 0,
            right: 0,
            child: copyBoxes,
          ),
        ],
      ),
    );
  }

  static pw.Widget _copyRow(String label) => pw.Container(
        height: 28,
        width: 210,
        padding: const pw.EdgeInsets.symmetric(horizontal: 8),
        alignment: pw.Alignment.centerLeft,
        decoration: pw.BoxDecoration(border: pw.Border.all(color: _kB, width: 0.8)),
        child: pw.Text(label, style: const pw.TextStyle(fontSize: 8.5)),
      );

  // ── Info rows ─────────────────────────────────────────────────────────────
  static pw.Widget _infoRows(SalesHdr hdr) {
    final invDt = hdr.invDt != null ? _fd(hdr.invDt!) : '';
    final dtSup = hdr.dtSup != null ? _fd(hdr.dtSup!) : '';

    return pw.SizedBox(
      height: _kInfoH,
      child: pw.Container(
        decoration: pw.BoxDecoration(border: pw.Border.all(color: _kB, width: 0.8)),
        child: pw.Column(
          children: [
            pw.Expanded(
              child: pw.Row(
                children: [
                  _infoCell('Reverse Charge', hdr.revCg == 1 ? 'Yes' : 'No', flex: 2),
                  _infoDivider(),
                  _infoCell('Invoice No.', hdr.invNo.isNotEmpty ? hdr.invNo : '01', flex: 2),
                  _infoDivider(),
                  _infoCell('Transportation Mode', hdr.traMd, flex: 3),
                  _infoDivider(),
                  _infoCell('Vehicle Number', hdr.vehNo, flex: 3),
                ],
              ),
            ),
            pw.Container(height: 0.8, color: _kB),
            pw.Expanded(
              child: pw.Row(
                children: [
                  _infoCell('Invoice Date', invDt, flex: 2),
                  _infoDivider(),
                  _infoCell('State', hdr.state, flex: 2),
                  _infoDivider(),
                  _stateCodeCell('State Code :', hdr.staCd, flex: 2),
                  _infoDivider(),
                  _infoCell('Date of Supply', dtSup, flex: 2),
                  _infoDivider(),
                  _infoCell('Place of Supply', hdr.plSup, flex: 3),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static pw.Widget _infoDivider() => pw.Container(width: 0.8, color: _kB);

  static pw.Widget _infoCell(String label, String value, {int flex = 1}) => pw.Expanded(
        flex: flex,
        child: pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 8),
          child: pw.Row(
            children: [
              pw.Text('$label : ', style: const pw.TextStyle(fontSize: 8.0)),
              pw.Expanded(child: pw.Text(value, style: const pw.TextStyle(fontSize: 8.0))),
            ],
          ),
        ),
      );

  static pw.Widget _stateCodeCell(String label, String value, {int flex = 1}) => pw.Expanded(
        flex: flex,
        child: pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          child: pw.Container(
            height: 20,
            padding: const pw.EdgeInsets.symmetric(horizontal: 6),
            decoration: pw.BoxDecoration(border: pw.Border.all(color: _kB, width: 0.8)),
            child: pw.Row(
              mainAxisSize: pw.MainAxisSize.min,
              children: [
                pw.Text(label, style: const pw.TextStyle(fontSize: 8.0)),
                pw.SizedBox(width: 2),
                pw.Text(value, style: const pw.TextStyle(fontSize: 8.0)),
              ],
            ),
          ),
        ),
      );

  // ── Party row ─────────────────────────────────────────────────────────────
  static pw.Widget _partyRow(SalesHdr hdr) => pw.SizedBox(
        height: _kPartyH,
        child: pw.Container(
          decoration: pw.BoxDecoration(border: pw.Border(left: _bst, right: _bst, bottom: _bst)),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Expanded(
                child: _partyBlock(
                  'Details of Receiver (Billed to)',
                  hdr.rName,
                  hdr.rAdd,
                  hdr.rPh,
                  hdr.rGst,
                  hdr.rStat,
                  hdr.rSCd,
                  rightBorder: true,
                ),
              ),
              pw.Expanded(
                child: _partyBlock(
                  'Details of Consignee (Shipped to)',
                  hdr.sName,
                  hdr.sAdd,
                  hdr.sPh,
                  hdr.sGst,
                  hdr.sStat,
                  hdr.ssCd,
                ),
              ),
            ],
          ),
        ),
      );

  static pw.Widget _partyBlock(
    String title,
    String name,
    String addr,
    String phone,
    String gstin,
    String state,
    String stateCode, {
    bool rightBorder = false,
  }) =>
      pw.Container(
        decoration: pw.BoxDecoration(
          border: pw.Border(right: rightBorder ? _bs : pw.BorderSide.none),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Container(
              width: double.infinity,
              color: _kG,
              padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              child: pw.Text(
                title,
                style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold),
                textAlign: pw.TextAlign.center,
              ),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  _dashedField('Name', name),
                  _dashedField('Address', addr, lines: 2),
                  pw.Row(
                    children: [
                      pw.Expanded(child: _dashedField('Phone', phone)),
                      pw.SizedBox(width: 10),
                      pw.Expanded(child: _dashedField('GSTIN', gstin)),
                    ],
                  ),
                  pw.Row(
                    children: [
                      pw.Expanded(child: _dashedField('State', state)),
                      pw.SizedBox(width: 10),
                      pw.Expanded(child: _stateCodeMini(stateCode)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  static pw.Widget _stateCodeMini(String value) => pw.Container(
        height: 22,
        padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: pw.BoxDecoration(border: pw.Border.all(color: _kB, width: 0.8)),
        child: pw.Row(
          children: [
            pw.Text('State Code : ', style: const pw.TextStyle(fontSize: 8.0)),
            pw.Expanded(child: pw.Text(value, style: const pw.TextStyle(fontSize: 8.0))),
          ],
        ),
      );

  static pw.Widget _dashedField(String label, String value, {int lines = 1}) {
    const dash = '- ';
    final dashes = dash * 35;
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 3),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.SizedBox(
            width: 52,
            child: pw.Text('$label :', style: const pw.TextStyle(fontSize: 8.0)),
          ),
          pw.Expanded(
            child: pw.Stack(
              children: [
                pw.Text(
                  dashes * lines,
                  style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey500),
                  maxLines: lines,
                ),
                pw.Text(value, style: const pw.TextStyle(fontSize: 8.0)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Table ─────────────────────────────────────────────────────────────────
  static pw.Widget _table(List<SalesLn> lines, double spacerH) {
    const slW = 24.0;
    const prW = 108.0;
    const hsnW = 44.0;
    const uomW = 34.0;
    const qtyW = 34.0;
    const rateW = 44.0;
    const amtW = 48.0;
    const disW = 36.0;
    const taxValW = 48.0;
    const rateSubW = 32.0;
    const amtSubW = 40.0;
    const totalW = 50.0;

    final basicW = slW + prW + hsnW + uomW + qtyW + rateW + amtW + disW + taxValW;
    final groupW = rateSubW + amtSubW;

    pw.Widget hCell(String text, double width, {double height = 16, bool tall = false}) =>
        pw.Container(
          width: width,
          height: height,
          alignment: pw.Alignment.center,
          padding: const pw.EdgeInsets.symmetric(horizontal: 2),
          decoration: pw.BoxDecoration(
            border: pw.Border(
              right: const pw.BorderSide(color: _kB, width: 0.8),
              bottom: const pw.BorderSide(color: _kB, width: 0.8),
            ),
          ),
          child: pw.Text(
            text,
            style: pw.TextStyle(fontSize: 6.5, fontWeight: pw.FontWeight.bold),
            textAlign: pw.TextAlign.center,
          ),
        );

    final headerTop = pw.Row(
      children: [
        hCell('Sl\nNo.', slW, height: 32),
        hCell('Name of Product / Service', prW, height: 32),
        hCell('HSN\nACS', hsnW, height: 32),
        hCell('UOM', uomW, height: 32),
        hCell('Qty.', qtyW, height: 32),
        hCell('Rate', rateW, height: 32),
        hCell('Amount', amtW, height: 32),
        hCell('Less\nDisc.', disW, height: 32),
        hCell('Taxable\nValue', taxValW, height: 32),
        hCell('CGST', groupW, height: 16),
        hCell('SGST', groupW, height: 16),
        hCell('IGST', groupW, height: 16),
        hCell('CESS', groupW, height: 16),
        hCell('Total', totalW, height: 32),
      ],
    );

    final headerSub = pw.Row(
      children: [
        pw.SizedBox(width: basicW),
        hCell('Rate %', rateSubW),
        hCell('Amount', amtSubW),
        hCell('Rate %', rateSubW),
        hCell('Amount', amtSubW),
        hCell('Rate %', rateSubW),
        hCell('Amount', amtSubW),
        hCell('Rate %', rateSubW),
        hCell('Amount', amtSubW),
        pw.Container(
          width: totalW,
          height: 16,
          decoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: _kB, width: 0.8)),
          ),
        ),
      ],
    );

    final dataRows = <pw.Widget>[];
    for (int i = 0; i < lines.length; i++) {
      final l = lines[i];
      final vals = [
        '${l.slNo}', l.prod, l.hsn, l.uom,
        l.qty.toStringAsFixed(0), _n(l.rate), _n(l.amt), _n(l.dis), _n(l.amt),
        _n(l.cgstR), _n(l.cgstA),
        _n(l.sgstR), _n(l.sgstA),
        _n(l.igstR), _n(l.igstA),
        _n(l.cessR), _n(l.cessA),
        _n(l.total),
      ];
      final widths = [
        slW, prW, hsnW, uomW, qtyW, rateW, amtW, disW, taxValW,
        rateSubW, amtSubW, rateSubW, amtSubW, rateSubW, amtSubW, rateSubW, amtSubW,
        totalW,
      ];

      dataRows.add(pw.Row(
        children: [
          for (int c = 0; c < widths.length; c++)
            pw.Container(
              width: widths[c],
              height: _kRowH,
              alignment: c == 1
                  ? pw.Alignment.centerLeft
                  : (c == 0 ? pw.Alignment.center : pw.Alignment.centerRight),
              padding: const pw.EdgeInsets.symmetric(horizontal: 2),
              decoration: pw.BoxDecoration(
                border: pw.Border(
                  right: pw.BorderSide(color: _kB, width: 0.6),
                  bottom: pw.BorderSide(color: _kB, width: 0.4),
                ),
              ),
              child: pw.Text(vals[c], style: const pw.TextStyle(fontSize: 7.0), maxLines: 1),
            ),
        ],
      ));
    }

    final totalTableW = basicW + groupW * 4 + totalW;
    final grandTotal = lines.fold(0.0, (s, l) => s + l.total);

    final totRow = pw.Container(
      width: totalTableW,
      decoration: const pw.BoxDecoration(
        border: pw.Border(top: pw.BorderSide(color: _kB, width: 0.8)),
      ),
      child: pw.Row(
        children: [
          pw.Container(
            width: totalTableW - totalW,
            height: _kTableTotH,
            alignment: pw.Alignment.center,
            child: pw.Text('Total', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
          ),
          pw.Container(
            width: totalW,
            height: _kTableTotH,
            alignment: pw.Alignment.centerRight,
            padding: const pw.EdgeInsets.only(right: 4),
            decoration: const pw.BoxDecoration(
              border: pw.Border(left: pw.BorderSide(color: _kB, width: 0.8)),
            ),
            child: pw.Text(_n(grandTotal), style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
          ),
        ],
      ),
    );

    return pw.Container(
      decoration: pw.BoxDecoration(border: pw.Border.all(color: _kB, width: 0.8)),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          headerTop,
          headerSub,
          ...dataRows,
          if (spacerH > 0) pw.SizedBox(height: spacerH),
          totRow,
        ],
      ),
    );
  }

  // ── Bottom section ────────────────────────────────────────────────────────
  static pw.Widget _bottom(SalesHdr hdr, List<SalesLn> lines, String companyName) {
    final grandTotal = lines.fold(0.0, (s, l) => s + l.total);
    final cgst = lines.fold(0.0, (s, l) => s + l.cgstA);
    final sgst = lines.fold(0.0, (s, l) => s + l.sgstA);
    final igst = lines.fold(0.0, (s, l) => s + l.igstA);
    final cess = lines.fold(0.0, (s, l) => s + l.cessA);
    final amtBt = lines.fold(0.0, (s, l) => s + l.amt);
    final taxGst = cgst + sgst + igst;
    final company = companyName.isNotEmpty
        ? companyName.toUpperCase()
        : (hdr.sName.isNotEmpty ? hdr.sName.toUpperCase() : 'D.L.J.B INDUSTRIES');

    return pw.SizedBox(
      height: _kBottomH,
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Expanded(
            flex: 3,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                // Amount in words
                pw.Container(
                  height: 52,
                  decoration: pw.BoxDecoration(border: pw.Border.all(color: _kB, width: 0.8)),
                  padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('Total Invoice Amount in Words :', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                      pw.SizedBox(height: 4),
                      pw.Text(AmountWords.convert(grandTotal), style: const pw.TextStyle(fontSize: 8.5)),
                    ],
                  ),
                ),
                // Bank + Terms + Common Seal
                pw.Expanded(
                  child: pw.Row(
                    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                    children: [
                      pw.Expanded(
                        child: pw.Container(
                          decoration: pw.BoxDecoration(
                            border: pw.Border(
                              left: pw.BorderSide(color: _kB, width: 0.8),
                              right: pw.BorderSide(color: _kB, width: 0.8),
                              bottom: pw.BorderSide(color: _kB, width: 0.8),
                            ),
                          ),
                          padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          child: pw.Column(
                            crossAxisAlignment: pw.CrossAxisAlignment.start,
                            children: [
                              pw.Text('Bank Details :', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                              pw.SizedBox(height: 5),
                              pw.Text(hdr.bDet, style: const pw.TextStyle(fontSize: 8.0)),
                              pw.SizedBox(height: 8),
                              pw.Text('Terms and Conditions :', style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold)),
                              if (hdr.termc.isNotEmpty) ...[
                                pw.SizedBox(height: 3),
                                pw.Text(hdr.termc, style: const pw.TextStyle(fontSize: 8.0)),
                              ],
                            ],
                          ),
                        ),
                      ),
                      pw.Container(
                        width: 88,
                        decoration: pw.BoxDecoration(border: pw.Border.all(color: _kB, width: 0.8)),
                        alignment: pw.Alignment.bottomCenter,
                        padding: const pw.EdgeInsets.only(bottom: 8),
                        child: pw.Text('(Common Seal)', style: const pw.TextStyle(fontSize: 8.0)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(width: 4),
          // Tax summary
          pw.Expanded(
            flex: 2,
            child: pw.Container(
              decoration: pw.BoxDecoration(border: pw.Border.all(color: _kB, width: 0.8)),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  _sumRow('Total Amount Before Tax', _n(amtBt), bold: true),
                  _divider(),
                  _sumRow('Add : CGST', _n(cgst)),
                  _sumRow('Add : SGST', _n(sgst)),
                  _sumRow('Add : IGST', _n(igst)),
                  _sumRow('Add : CESS', cess == 0 ? '' : _n(cess)),
                  _sumRow('Tax Amount : GST', _n(taxGst)),
                  _divider(),
                  _sumRow('Total Amount After Tax', _n(grandTotal), bold: true),
                  _divider(),
                  _sumRow('GST Payable on Reverse charge', hdr.gstRv > 0 ? _n(hdr.gstRv) : ''),
                  _divider(),
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: pw.Text(
                      'Certified that the particulars given above are true and correct',
                      style: const pw.TextStyle(fontSize: 6.5),
                      textAlign: pw.TextAlign.center,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    'FOR $company',
                    style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold),
                    textAlign: pw.TextAlign.center,
                  ),
                  pw.Spacer(),
                  pw.Text(
                    'Authorised Signatory',
                    style: const pw.TextStyle(fontSize: 8.0),
                    textAlign: pw.TextAlign.center,
                  ),
                  pw.SizedBox(height: 4),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _divider() => pw.Container(height: 0.8, color: _kB);

  static pw.Widget _sumRow(String label, String value, {bool bold = false}) => pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(label, style: pw.TextStyle(fontSize: 7.5, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
            pw.Text(value, style: pw.TextStyle(fontSize: 7.5, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
          ],
        ),
      );

  static pw.Widget _footer() => pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.end,
        children: [
          pw.Text('E & OE', style: const pw.TextStyle(fontSize: 7.0)),
        ],
      );

  static String _n(double v) => v.toStringAsFixed(2);

  static String _fd(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';
}
