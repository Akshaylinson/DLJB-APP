import 'dart:math' as math;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../db/app_database.dart';
import '../db/settings_db.dart';
import '../models/sales_hdr.dart';
import '../models/sales_ln.dart';
import 'amount_words.dart';

class InvoicePdfClassic {
  static Future<pw.Document> build(SalesHdr hdr, List<SalesLn> lines) async {
    final settings = await AppDatabase.getDefaultStrings();
    String setting(String key) => settings[key]?.trim() ?? '';
    final name = setting(SettingsDb.keyCoName).toUpperCase();
    final company = name.isEmpty || name == 'DLJB INDUSTRIES'
        ? 'D.L.J.B INDUSTRIES'
        : name;
    final contact = [
      if (setting(SettingsDb.keyCoAdd).isNotEmpty)
        setting(SettingsDb.keyCoAdd).toUpperCase(),
      if (setting(SettingsDb.keyCoPhone).isNotEmpty)
        'Phone : ${setting(SettingsDb.keyCoPhone)}',
    ].join(', ');
    final gst = setting(SettingsDb.keyCoGst);
    final doc = pw.Document();
    const perPage = 10;
    final pages = math.max(1, (lines.length / perPage).ceil());
    for (var page = 0; page < pages; page++) {
      final form = _ClassicForm()
        ..header(company, contact, gst)
        ..details(hdr)
        ..items(lines.skip(page * perPage).take(perPage));
      if (page == pages - 1) {
        form.summary(hdr, lines, company);
      } else {
        form.label('Continued on next page', 10, 622, 365, 32, bold: true);
      }
      if (pages > 1) {
        form.label('Page ${page + 1} of $pages', 10, 905, 200, 22, size: 13);
      }
      form.label(
        'E & OE',
        1150,
        905,
        60,
        22,
        size: 13,
        align: pw.Alignment.centerRight,
      );
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4.landscape,
          margin: pw.EdgeInsets.zero,
          build: (_) => form.build(),
        ),
      );
    }
    return doc;
  }
}

// The printed form uses a 1230-unit grid measured from its upper left.
// Scale the whole form once so adjoining sections share the same rules.
class _ClassicForm {
  static const _width = 1230.0;
  static const _height = 947.0;
  static const _center = pw.Alignment.center;
  static const _right = pw.Alignment.centerRight;
  final _fields = <pw.Widget>[];
  final _rules = <(double, double, double, double)>[];
  final _dashes = <(double, double, double)>[];

  pw.Widget build() => pw.Center(
    child: pw.FittedBox(
      child: pw.Padding(
        padding: const pw.EdgeInsets.symmetric(horizontal: 25),
        child: pw.SizedBox(
          width: _width,
          height: _height,
          child: pw.Stack(
            overflow: pw.Overflow.visible,
            children: [
              pw.CustomPaint(
                size: const PdfPoint(_width, _height),
                painter: (canvas, size) {
                  canvas.setLineWidth(1);
                  for (final (x, y, endX, endY) in _rules) {
                    canvas.drawLine(x, size.y - y, endX, size.y - endY);
                  }
                  canvas.strokePath();
                  canvas
                    ..setLineWidth(0.9)
                    ..setLineDashPattern([5, 3]);
                  for (final (x, y, endX) in _dashes) {
                    canvas.drawLine(x, size.y - y, endX, size.y - y);
                  }
                  canvas.strokePath();
                },
              ),
              ..._fields,
            ],
          ),
        ),
      ),
    ),
  );

  void _horizontal(double y, [double start = 0, double end = _width]) =>
      _rules.add((start, y, end, y));

  void _vertical(double x, double top, double bottom) =>
      _rules.add((x, top, x, bottom));

  void label(
    String value,
    double x,
    double y,
    double width,
    double height, {
    double size = 16,
    bool bold = false,
    bool wrap = false,
    pw.Alignment align = pw.Alignment.centerLeft,
  }) {
    if (value.isEmpty) return;
    final text = pw.Text(
      value,
      textAlign: align == _center ? pw.TextAlign.center : pw.TextAlign.left,
      style: pw.TextStyle(
        fontSize: size,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      ),
    );
    _fields.add(
      pw.Positioned(
        left: x,
        top: y,
        child: pw.SizedBox(
          width: width,
          height: height,
          child: pw.FittedBox(
            fit: pw.BoxFit.scaleDown,
            alignment: align,
            child: wrap ? pw.SizedBox(width: width, child: text) : text,
          ),
        ),
      ),
    );
  }

  void header(String company, String contact, String gst) {
    label(company, 350, 7, 600, 54, size: 44, bold: true, align: _center);
    label(contact, 355, 60, 585, 20, size: 17, bold: true, align: _center);
    if (gst.isNotEmpty) {
      label(
        'GSTIN : $gst',
        355,
        79,
        585,
        19,
        size: 17,
        bold: true,
        align: _center,
      );
    }
    label('INVOICE', 350, 100, 585, 51, size: 44, bold: true, align: _center);

    for (final x in [945.0, 981.0, _width]) {
      _vertical(x, 66, 153);
    }
    const copies = [
      'Original For Receipent',
      'Duplicate for Supplier/Transporter',
      'Triplicate for Supplier',
    ];
    for (var i = 0; i < copies.length; i++) {
      final top = 66.0 + 29 * i;
      _horizontal(top, 945);
      label(copies[i], 986, top, 240, 29);
    }
    _vertical(0, 153, 927);
    _vertical(_width, 153, 927);
    for (final y in [
      153.0,
      210.0,
      234.0,
      372.0,
      417.0,
      621.0,
      654.0,
      904.0,
      927.0,
    ]) {
      _horizontal(y);
    }
  }

  void _code(double x, double y, String code) {
    _horizontal(y, x, x + 150);
    _horizontal(y + 29, x, x + 150);
    _vertical(x, y, y + 29);
    _vertical(x + 150, y, y + 29);
    label('State Code : $code', x + 5, y, 140, 29);
  }

  void details(SalesHdr h) {
    String date(DateTime? d) => d == null
        ? ''
        : "${d.day.toString().padLeft(2, '0')}-${d.month.toString().padLeft(2, '0')}-${d.year}";
    label('Reverse Charge : ${h.revCg == 1 ? "Yes" : ""}', 10, 154, 200, 24);
    label(
      'Invoice No. :${h.invNo.isEmpty ? "01" : h.invNo}',
      220,
      154,
      390,
      24,
    );
    label('Transportation Mode : ${h.traMd}', 620, 154, 315, 24);
    label('Vehicle Number : ${h.vehNo}', 945, 154, 278, 24);
    label('Invoice Date', 10, 178, 110, 25);
    label(':  ${date(h.invDt)}', 125, 178, 125, 25);
    label('State : ${h.state}', 258, 178, 185, 25);
    _code(447, 178, h.staCd);
    label('Date of Supply', 620, 178, 140, 25);
    label(':  ${date(h.dtSup)}', 764, 178, 172, 25);
    label('Place of Supply : ${h.plSup}', 945, 178, 278, 25);

    _vertical(686, 210, 372);
    _party(
      0,
      686,
      'Details of Receiver (Billed to)',
      h.rName,
      h.rAdd,
      h.rPh,
      h.rGst,
      h.rStat,
      h.rSCd,
    );
    _party(
      686,
      _width,
      'Details of Consignee (Shipped to)',
      h.sName,
      h.sAdd,
      h.sPh,
      h.sGst,
      h.sStat,
      h.ssCd,
    );
  }

  void _party(
    double left,
    double right,
    String title,
    String name,
    String address,
    String phone,
    String gst,
    String state,
    String code,
  ) {
    label(title, left, 210, right - left, 24, bold: true, align: _center);
    final start = left + 98;
    final end = right - 6;
    final mid = (left + right) / 2 - 10;
    void field(String key, String value, double y, double limit) {
      label(key, left + 10, y, 67, 21);
      label(':', left + 79, y, 10, 21);
      label(value, start, y, limit - start, 21);
      _dashes.add((start, y + 20, limit));
    }

    field('Name', name, 237, end);
    field('Address', '', 263, end);
    label(
      address,
      start,
      264,
      end - start,
      40,
      wrap: true,
      align: pw.Alignment.topLeft,
    );
    _dashes.add((start, 305, end));
    field('Phone', phone, 317, mid);
    field('State', state, 346, mid);
    label('GSTIN', mid + 40, 317, 60, 21, align: _right);
    label(gst, mid + 113, 317, end - mid - 113, 21);
    _dashes.add((mid + 113, 337, end));
    _code(end - 150, 341, code);
  }

  String _money(double v) => v.toStringAsFixed(2);
  String _optional(double v) => v == 0 ? '' : _money(v);

  // Shared edges keep the headings, product rows and totals aligned.
  // Each tax group has 52 units for the percentage and 69 for the amount.
  static const _edges = <double>[
    0,
    36,
    200,
    268,
    316,
    360,
    434,
    512,
    574,
    652,
    704,
    773,
    825,
    894,
    946,
    1015,
    1067,
    1136,
    _width,
  ];

  void _cell(
    int i,
    String text,
    double y,
    double height, {
    double size = 14,
    pw.Alignment align = _center,
  }) {
    const padding = 4.0;
    label(
      text,
      _edges[i] + padding,
      y,
      _edges[i + 1] - _edges[i] - 2 * padding,
      height,
      size: size,
      align: align,
    );
  }

  void items(Iterable<SalesLn> lines) {
    const headings = [
      'Sl\nNo.',
      'Name of Product /\nService',
      'HSN\nACS',
      'UOM',
      'Qty.',
      'Rate',
      'Amount',
      'Less\nDisc.',
      'Taxable\nValue',
    ];
    const taxes = ['CGST', 'SGST', 'IGST', 'CESS'];
    for (var i = 1; i < _edges.length - 1; i++) {
      final sub = i >= 10 && i.isEven;
      _vertical(_edges[i], sub ? 393 : 372, i < 4 ? 621 : 654);
    }
    _horizontal(393, _edges[9], _edges[17]);
    for (var i = 0; i < headings.length; i++) {
      _cell(i, headings[i], 372, 45);
    }
    for (var i = 0; i < taxes.length; i++) {
      final col = 9 + 2 * i;
      label(
        taxes[i],
        _edges[col],
        372,
        _edges[col + 2] - _edges[col],
        21,
        size: 14,
        align: _center,
      );
      _cell(col, 'Rate %', 393, 24, size: 13);
      _cell(col + 1, 'Amount', 393, 24, size: 13);
    }
    _cell(17, 'Total', 372, 45);
    var y = 421.0;
    for (final l in lines) {
      final values = [
        '${l.slNo}',
        l.prod,
        l.hsn,
        l.uom,
        l.qty.toString().replaceFirst(RegExp(r'\.0$'), ''),
        _money(l.rate),
        _money(l.amt),
        _optional(l.dis),
        _money(l.amt),
        _optional(l.cgstR),
        _optional(l.cgstA),
        _optional(l.sgstR),
        _optional(l.sgstA),
        _optional(l.igstR),
        _optional(l.igstA),
        _optional(l.cessR),
        _optional(l.cessA),
        _money(l.total),
      ];
      for (var i = 0; i < values.length; i++) {
        _cell(
          i,
          values[i],
          y,
          19,
          align: i == 1 ? pw.Alignment.centerLeft : _center,
        );
      }
      y += 19.5;
    }
  }

  void summary(SalesHdr h, List<SalesLn> lines, String company) {
    double sum(double Function(SalesLn) value) =>
        lines.fold(0.0, (s, l) => s + value(l));
    final total = sum((l) => l.total);
    final cgst = sum((l) => l.cgstA);
    final sgst = sum((l) => l.sgstA);
    final igst = sum((l) => l.igstA);
    label('Total', 0, 621, _edges[4], 33, bold: true, align: _center);
    _cell(17, _money(total), 621, 33, size: 16);

    _vertical(797, 654, 904);
    _horizontal(727, 0, 797);
    label('Total Invoice Amount in Words :', 12, 655, 770, 24, bold: true);
    label(
      AmountWords.convert(total),
      13,
      681,
      770,
      40,
      wrap: true,
      align: pw.Alignment.topLeft,
    );
    _vertical(660, 727, 904);
    _horizontal(845, 0, 660);
    label('Bank Details :', 10, 734, 640, 26, bold: true, align: _center);
    label(h.bDet, 13, 762, 637, 78, wrap: true, align: pw.Alignment.topLeft);
    label('Terms and Conditions :', 10, 846, 640, 22, bold: true);
    label(h.termc, 10, 868, 640, 34, wrap: true, align: pw.Alignment.topLeft);
    label('(Common Seal)', 660, 875, 137, 24, align: _center);

    final rows = [
      ('Total Amount Before Tax', _money(sum((l) => l.amt))),
      ('Add : CGST', _optional(cgst)),
      ('Add : SGST', _optional(sgst)),
      ('Add : IGST', _optional(igst)),
      ('Add : CESS', _optional(sum((l) => l.cessA))),
      ('Tax Amount : GST', _money(cgst + sgst + igst)),
      ('Total Amount After Tax', _money(total)),
      ('GST Payable on Reverse charge', _optional(h.gstRv)),
    ];
    const borders = <double>[655, 678, 699, 720, 741, 762, 782, 804, 823];
    _vertical(1227, 655, 901);
    _vertical(1049, 655, h.gstRv == 0 ? 804 : 823);
    for (final y in [...borders, 901.0]) {
      _horizontal(y, 797, 1227);
    }
    for (var i = 0; i < rows.length; i++) {
      final height = borders[i + 1] - borders[i];
      final bold = i == 0 || i == 6;
      label(rows[i].$1, 810, borders[i], 236, height, bold: bold);
      label(
        rows[i].$2,
        1054,
        borders[i],
        168,
        height,
        bold: bold,
        align: _right,
      );
    }
    label(
      'Certified that the particulars given above are true and correct',
      807,
      824,
      410,
      24,
      size: 15,
      align: _center,
    );
    label('FOR $company', 807, 850, 410, 25, bold: true, align: _center);
    label('Authorised Signatory', 807, 877, 410, 23, align: _center);
  }
}
