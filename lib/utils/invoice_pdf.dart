import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../db/app_database.dart';
import '../db/settings_db.dart';
import '../models/sales_hdr.dart';
import '../models/sales_ln.dart';
import 'amount_words.dart';

const _ink = PdfColor.fromInt(0xFF17213A);
const _muted = PdfColor.fromInt(0xFF505E77);
const _accent = PdfColor.fromInt(0xFF3548BC);
const _rule = PdfColor.fromInt(0xFFD5DCEC);
const _wash = PdfColor.fromInt(0xFFF6F8FD);
const _tint = PdfColor.fromInt(0xFFE9EDFC);
const _white = PdfColors.white;
const _left = pw.Alignment.centerLeft;
const _right = pw.Alignment.centerRight;
const _center = pw.Alignment.center;

class InvoicePdf {
  static final _outline = pw.BoxDecoration(
    border: pw.Border.all(
      color: const PdfColor.fromInt(0xFF6977CE),
      width: 1.15,
    ),
  );

  static Future<pw.Document> build(SalesHdr hdr, List<SalesLn> lines) async {
    final strings = await AppDatabase.getDefaultStrings();
    final companyName = (strings[SettingsDb.keyCoName] ?? '').trim();
    final doc = pw.Document();
    final total = lines.fold(0.0, (sum, l) => sum + l.total);

    // Earlier pages can use the summary area for items. Keep up to
    // seven rows together with the full invoice totals and signature.
    const lastCapacity = 7;
    const continuationCapacity = 15;
    final pages =
        1 +
        (math.max(0, lines.length - lastCapacity) / continuationCapacity)
            .ceil();
    var start = 0;
    for (var page = 1; page <= pages; page++) {
      final last = page == pages;
      final end = last
          ? lines.length
          : math.min(start + continuationCapacity, lines.length - 3);
      final items = lines.sublist(start, end);
      // Reserve the summary on the final page and cap spacing on short bills.
      final tableBodyHeight = last ? 136.0 : 294.0;
      final rowHeight = math.min(
        32.0,
        tableBodyHeight / math.max(1, items.length),
      );
      start = end;
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4.landscape,
          margin: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 18),
          build: (_) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              _header(hdr),
              pw.SizedBox(height: 6),
              _information(hdr),
              pw.SizedBox(height: 6),
              pw.Row(
                children: [
                  pw.Expanded(
                    child: _party(
                      'BILLED TO',
                      hdr.rName,
                      hdr.rAdd,
                      hdr.rPh,
                      hdr.rGst,
                      hdr.rStat,
                      hdr.rSCd,
                    ),
                  ),
                  pw.SizedBox(width: 6),
                  pw.Expanded(
                    child: _party(
                      'SHIPPED TO',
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
              pw.SizedBox(height: 6),
              pw.Expanded(
                child: pw.Container(
                  foregroundDecoration: _outline,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                    children: [
                      _tableHeader(),
                      for (var i = 0; i < items.length; i++)
                        _row(items[i], i, rowHeight),
                      pw.Spacer(),
                      if (last)
                        _totalBar(lines.length, total)
                      else
                        pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 8),
                          child: _text(
                            'Continued on the next page',
                            height: 20,
                            align: _right,
                            color: _muted,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (last) ...[
                pw.SizedBox(height: 6),
                _summary(hdr, lines, companyName, total),
              ],
              pw.SizedBox(height: 3),
              _footer(page, pages),
            ],
          ),
        ),
      );
    }
    return doc;
  }

  // Fit long values inside their own cells without truncating the text.
  static pw.Widget _text(
    String value, {
    double size = 9,
    double height = 12,
    bool bold = false,
    PdfColor color = _ink,
    pw.Alignment align = _left,
    bool wrap = false,
  }) {
    final text = pw.Text(
      value,
      style: pw.TextStyle(
        fontSize: size,
        color: color,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      ),
      textAlign: align == _center
          ? pw.TextAlign.center
          : align == _right
          ? pw.TextAlign.right
          : pw.TextAlign.left,
    );
    return pw.SizedBox(
      height: height,
      child: pw.LayoutBuilder(
        builder: (_, box) => pw.FittedBox(
          fit: pw.BoxFit.scaleDown,
          alignment: align,
          child: wrap ? pw.SizedBox(width: box!.maxWidth, child: text) : text,
        ),
      ),
    );
  }

  static pw.Widget _label(String title) =>
      _text(title, size: 7.4, bold: true, color: _accent);

  static pw.Widget _invoiceField(String label, String value) => pw.Expanded(
    child: pw.Container(
      foregroundDecoration: _outline,
      padding: const pw.EdgeInsets.symmetric(horizontal: 7),
      child: _text(
        '$label:  $value',
        size: 10,
        height: 24,
        bold: true,
        align: _center,
      ),
    ),
  );

  static pw.Widget _header(SalesHdr h) {
    final name = h.sName.isNotEmpty
        ? h.sName.toUpperCase()
        : 'D.L.J.B INDUSTRIES';
    return pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: [
        _invoiceField('INVOICE NO', h.invNo),
        pw.Expanded(
          flex: 3,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              _text(
                'TAX INVOICE',
                size: 11,
                height: 14,
                bold: true,
                color: _accent,
                align: _center,
              ),
              _text(name, size: 21, height: 25, bold: true, align: _center),
              _text(
                h.sAdd.replaceAll('\n', ', '),
                size: 9.5,
                height: 12,
                align: _center,
              ),
              _text(
                [
                  if (h.sPh.isNotEmpty) 'Phone  ${h.sPh}',
                  'GSTIN  ${h.sGst}',
                ].join('     |     '),
                size: 9,
                height: 13,
                color: _muted,
                align: _center,
              ),
            ],
          ),
        ),
        _invoiceField('INVOICE DATE', _date(h.invDt)),
      ],
    );
  }

  static pw.Widget _footer(int page, int pages) => pw.Row(
    children: [
      for (final label in [
        'Original for Recipient',
        'Duplicate for Supplier/Transporter',
        'Triplicate for Supplier',
      ]) ...[
        pw.Container(
          width: 8,
          height: 8,
          decoration: pw.BoxDecoration(
            border: pw.Border.all(color: _muted, width: .65),
          ),
        ),
        pw.SizedBox(width: 5),
        pw.Text(label, style: const pw.TextStyle(fontSize: 8, color: _muted)),
        pw.SizedBox(width: 18),
      ],
      pw.Expanded(
        child: _text(
          'This is a computer generated invoice.     E & OE',
          align: _right,
          color: _muted,
          size: 7.5,
        ),
      ),
      pw.SizedBox(width: 18),
      pw.SizedBox(
        width: 75,
        child: _text(
          'Page $page of $pages',
          size: 8,
          height: 22,
          align: _right,
          bold: true,
          color: _accent,
        ),
      ),
    ],
  );

  static pw.Widget _information(SalesHdr h) {
    final fields = [
      ('Date of supply', _date(h.dtSup), 12),
      ('Place of supply', h.plSup, 18),
      ('Transport mode', h.traMd, 14),
      ('Vehicle number', h.vehNo, 14),
      ('State', h.state, 14),
      ('State code', h.staCd, 9),
      ('Reverse charge', h.revCg == 1 ? 'Yes' : 'No', 12),
    ];
    return pw.Container(
      color: _wash,
      foregroundDecoration: _outline,
      padding: const pw.EdgeInsets.symmetric(vertical: 5),
      child: pw.Row(
        children: [
          for (final (index, (label, value, weight)) in fields.indexed) ...[
            if (index > 0) pw.Container(width: .6, height: 22, color: _rule),
            pw.Expanded(
              flex: weight,
              child: pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 10),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    _text(label, size: 8.5, color: _muted),
                    _text(
                      value.isEmpty ? '-' : value,
                      size: 10,
                      height: 14,
                      bold: true,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static pw.Widget _detail(String label, String value) => pw.Row(
    children: [
      pw.SizedBox(width: 56, child: _text(label, color: _muted, size: 8.5)),
      pw.Expanded(
        child: _text(value.isEmpty ? '-' : value, align: _right, bold: true),
      ),
    ],
  );

  static pw.Widget _party(
    String title,
    String name,
    String address,
    String phone,
    String gst,
    String state,
    String code,
  ) => pw.Container(
    foregroundDecoration: _outline,
    padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    child: pw.Row(
      children: [
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              _label(title),
              _text(name, size: 14, bold: true, height: 22),
              _text(
                address,
                height: 22,
                wrap: true,
                align: pw.Alignment.topLeft,
              ),
            ],
          ),
        ),
        pw.SizedBox(width: 12),
        pw.SizedBox(
          width: 170,
          child: pw.Column(
            children: [
              _detail('Phone', phone),
              pw.SizedBox(height: 4),
              _detail('GSTIN', gst),
              pw.SizedBox(height: 4),
              _detail(
                'State / code',
                [state, code].where((v) => v.isNotEmpty).join('  /  '),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  // The same weights drive the two-level header and all 18 data columns.
  static const _basic = [
    ('Sl no.', 25, _center),
    ('Product / service', 119, _left),
    ('HSN\nACS', 42, _center),
    ('UOM', 32, _center),
    ('Qty', 30, _right),
    ('Rate', 47, _right),
    ('Amount', 51, _right),
    ('Less\ndisc.', 42, _right),
    ('Taxable\nvalue', 51, _right),
  ];
  static const _taxes = ['CGST', 'SGST', 'IGST', 'CESS'];
  static const _percentWidth = 28;
  static const _taxAmountWidth = 46;
  static const _totalWidth = 59;

  static pw.Widget _cell(
    String value,
    int width, {
    pw.Alignment align = _right,
    bool header = false,
    bool bold = false,
    required double height,
    bool wrap = false,
  }) => pw.Expanded(
    flex: width,
    child: pw.Padding(
      padding: pw.EdgeInsets.symmetric(horizontal: 3, vertical: wrap ? 1.5 : 0),
      child: _text(
        value,
        height: wrap ? height - 3 : height,
        align: align,
        size: header ? 7.4 : 8,
        bold: header || bold,
        wrap: wrap,
      ),
    ),
  );

  static pw.Widget _tableHeader() => pw.Container(
    decoration: pw.BoxDecoration(
      color: _tint,
      border: const pw.Border(bottom: pw.BorderSide(color: _accent, width: .8)),
    ),
    child: pw.Row(
      children: [
        for (final (title, width, alignment) in _basic)
          _cell(title, width, header: true, height: 31, align: alignment),
        for (final tax in _taxes)
          pw.Expanded(
            flex: _percentWidth + _taxAmountWidth,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                _text(
                  tax,
                  color: _accent,
                  bold: true,
                  align: _center,
                  height: 15,
                  size: 7.5,
                ),
                pw.Container(
                  height: .5,
                  margin: const pw.EdgeInsets.symmetric(horizontal: 4),
                  color: const PdfColor.fromInt(0xFFBBC5ED),
                ),
                pw.Row(
                  children: [
                    _cell('Rate %', _percentWidth, header: true, height: 15),
                    _cell('Amount', _taxAmountWidth, header: true, height: 15),
                  ],
                ),
              ],
            ),
          ),
        _cell('Total', _totalWidth, header: true, height: 31),
      ],
    ),
  );

  static pw.Widget _row(SalesLn l, int index, double height) {
    final values = [
      '${l.slNo}',
      l.prod,
      l.hsn,
      l.uom,
      l.qty.toStringAsFixed(0),
      _n(l.rate),
      _n(l.amt),
      _n(l.dis),
      _n(l.amt),
    ];
    return pw.Container(
      decoration: pw.BoxDecoration(
        color: index.isEven ? _white : _wash,
        border: const pw.Border(bottom: pw.BorderSide(color: _rule, width: .4)),
      ),
      child: pw.Row(
        children: [
          for (var i = 0; i < _basic.length; i++)
            _cell(
              values[i],
              _basic[i].$2,
              height: height,
              align: _basic[i].$3,
              bold: i == 1,
              wrap: i == 1,
            ),
          for (final (rate, amount) in [
            (l.cgstR, l.cgstA),
            (l.sgstR, l.sgstA),
            (l.igstR, l.igstA),
            (l.cessR, l.cessA),
          ]) ...[
            _cell(_n(rate), _percentWidth, height: height),
            _cell(_n(amount), _taxAmountWidth, height: height),
          ],
          _cell(_n(l.total), _totalWidth, height: height, bold: true),
        ],
      ),
    );
  }

  static pw.Widget _totalBar(int count, double total) => pw.Container(
    decoration: const pw.BoxDecoration(
      color: _wash,
      border: pw.Border(top: pw.BorderSide(color: _rule, width: .6)),
    ),
    padding: const pw.EdgeInsets.symmetric(horizontal: 8),
    child: pw.Row(
      children: [
        pw.Expanded(
          child: _text(
            '$count line item${count == 1 ? "" : "s"}',
            size: 8,
            bold: true,
            height: 22,
            color: _accent,
          ),
        ),
        _text('Total', bold: true, height: 22),
        pw.SizedBox(
          width: 90,
          child: _text(
            _n(total),
            align: _right,
            size: 10,
            height: 22,
            bold: true,
          ),
        ),
      ],
    ),
  );

  static pw.Widget _summary(
    SalesHdr h,
    List<SalesLn> lines,
    String companyName,
    double total,
  ) {
    double sum(double Function(SalesLn) read) =>
        lines.fold(0.0, (s, l) => s + read(l));
    final cgst = sum((l) => l.cgstA),
        sgst = sum((l) => l.sgstA),
        igst = sum((l) => l.igstA);
    final company = companyName.isNotEmpty
        ? companyName.toUpperCase()
        : (h.sName.isNotEmpty ? h.sName.toUpperCase() : 'D.L.J.B INDUSTRIES');
    return pw.SizedBox(
      height: 142,
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Expanded(
            flex: 44,
            child: pw.Container(
              foregroundDecoration: _outline,
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 6,
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  _label('TOTAL INVOICE AMOUNT IN WORDS'),
                  _text(
                    AmountWords.convert(total),
                    height: 24,
                    bold: true,
                    wrap: true,
                    align: pw.Alignment.topLeft,
                  ),
                  pw.Container(height: .6, color: _rule),
                  pw.SizedBox(height: 6),
                  _label('BANK DETAILS'),
                  _text(
                    h.bDet,
                    height: 38,
                    size: 8.5,
                    wrap: true,
                    align: pw.Alignment.topLeft,
                  ),
                  _label('TERMS & CONDITIONS'),
                  _text(
                    h.termc,
                    height: 24,
                    size: 8.5,
                    wrap: true,
                    align: pw.Alignment.topLeft,
                  ),
                ],
              ),
            ),
          ),
          pw.SizedBox(width: 6),
          pw.Expanded(
            flex: 23,
            child: pw.Container(
              foregroundDecoration: _outline,
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 6,
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  _text(
                    'Certified that the particulars given above are true and correct.',
                    size: 8,
                    height: 25,
                    wrap: true,
                    align: _center,
                    color: _muted,
                  ),
                  pw.SizedBox(height: 5),
                  _text(
                    'FOR $company',
                    size: 9,
                    height: 16,
                    bold: true,
                    align: _center,
                  ),
                  pw.Spacer(),
                  _text(
                    '(Common Seal)',
                    size: 7.5,
                    color: _muted,
                    align: _center,
                  ),
                  pw.Spacer(),
                  pw.Container(height: .6, color: _rule),
                  _text(
                    'Authorised Signatory',
                    height: 18,
                    bold: true,
                    size: 8,
                    align: _center,
                  ),
                ],
              ),
            ),
          ),
          pw.SizedBox(width: 6),
          pw.Expanded(
            flex: 35,
            child: pw.Container(
              color: _wash,
              foregroundDecoration: _outline,
              padding: const pw.EdgeInsets.only(top: 6),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  _summaryLine(
                    'Total amount before tax',
                    sum((l) => l.amt),
                    bold: true,
                  ),
                  _summaryLine('Add CGST', cgst),
                  _summaryLine('Add SGST', sgst),
                  _summaryLine('Add IGST', igst),
                  _summaryLine('Add CESS', sum((l) => l.cessA)),
                  pw.Container(height: .6, color: _rule),
                  _summaryLine(
                    'Tax amount (GST)',
                    cgst + sgst + igst,
                    bold: true,
                  ),
                  _summaryLine('GST payable on reverse charge', h.gstRv),
                  pw.Spacer(),
                  pw.Container(
                    color: _accent,
                    padding: const pw.EdgeInsets.symmetric(horizontal: 10),
                    child: pw.Row(
                      children: [
                        pw.Expanded(
                          flex: 3,
                          child: _text(
                            'TOTAL AFTER TAX',
                            height: 31,
                            color: _white,
                            bold: true,
                            size: 9,
                          ),
                        ),
                        pw.Expanded(
                          flex: 2,
                          child: _text(
                            'INR  ${_n(total)}',
                            height: 31,
                            align: _right,
                            size: 13,
                            color: _white,
                            bold: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _summaryLine(
    String label,
    double value, {
    bool bold = false,
  }) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 10),
    child: pw.Row(
      children: [
        pw.Expanded(
          flex: 2,
          child: _text(label, height: 14, bold: bold, size: 8.5),
        ),
        pw.Expanded(
          child: _text(_n(value), align: _right, height: 14, bold: bold),
        ),
      ],
    ),
  );
  static final _amount = NumberFormat('#,##,##0.00', 'en_IN');
  static String _n(double value) => _amount.format(value);
  static String _date(DateTime? d) => d == null
      ? ''
      : '${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}';
}
