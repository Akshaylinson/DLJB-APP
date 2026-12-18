import 'package:flutter/material.dart';
import '../models/sales_ln.dart';
import 'invoice_fields.dart';

class LineItemRow extends StatefulWidget {
  final SalesLn line;
  final int index;
  final ValueChanged<SalesLn> onChanged;
  final VoidCallback? onRemove;

  const LineItemRow({
    super.key,
    required this.line,
    required this.index,
    required this.onChanged,
    this.onRemove,
  });

  @override
  State<LineItemRow> createState() => _LineItemRowState();
}

class _LineItemRowState extends State<LineItemRow> {
  late final TextEditingController _prod, _hsn, _uom, _qty, _rate, _dis, _cgstR, _sgstR, _igstR, _cessR;
  late final List<FocusNode> _nodes;

  @override
  void initState() {
    super.initState();
    final l = widget.line;
    _prod  = TextEditingController(text: l.prod);
    _hsn   = TextEditingController(text: l.hsn);
    _uom   = TextEditingController(text: l.uom.isNotEmpty ? l.uom : 'NOS');
    _qty   = TextEditingController(text: l.qty   == 0 ? '' : l.qty.toStringAsFixed(0));
    _rate  = TextEditingController(text: l.rate  == 0 ? '' : l.rate.toStringAsFixed(2));
    _dis   = TextEditingController(text: l.dis   == 0 ? '' : l.dis.toStringAsFixed(2));
    _cgstR = TextEditingController(text: l.cgstR.toStringAsFixed(2));
    _sgstR = TextEditingController(text: l.sgstR.toStringAsFixed(2));
    _igstR = TextEditingController(text: l.igstR.toStringAsFixed(2));
    _cessR = TextEditingController(text: l.cessR.toStringAsFixed(2));
    // 10 focus nodes: prod, hsn, uom, qty, rate, dis, cgstR, sgstR, igstR, cessR
    _nodes = List.generate(10, (_) => FocusNode());

    for (final c in [_qty, _rate, _dis, _cgstR, _sgstR, _igstR, _cessR]) {
      c.addListener(_recalc);
    }
    _prod.addListener(_notifyText);
    _hsn.addListener(_notifyText);
    _uom.addListener(_notifyText);
  }

  void _notifyText() => widget.onChanged(_buildLine());

  void _recalc() {
    final ln    = _buildLine();
    final amt   = ln.qty * ln.rate;
    final cgstA = amt * ln.cgstR / 100;
    final sgstA = amt * ln.sgstR / 100;
    final igstA = amt * ln.igstR / 100;
    final cessA = amt * ln.cessR / 100;
    final total = amt + cgstA + sgstA + igstA + cessA - ln.dis;
    widget.onChanged(ln.copyWith(
      amt: amt, cgstA: cgstA, sgstA: sgstA,
      igstA: igstA, cessA: cessA, total: total,
    ));
  }

  SalesLn _buildLine() => widget.line.copyWith(
        prod:  _prod.text,
        hsn:   _hsn.text,
        uom:   _uom.text,
        qty:   double.tryParse(_qty.text)   ?? 0,
        rate:  double.tryParse(_rate.text)  ?? 0,
        dis:   double.tryParse(_dis.text)   ?? 0,
        cgstR: double.tryParse(_cgstR.text) ?? 0,
        sgstR: double.tryParse(_sgstR.text) ?? 0,
        igstR: double.tryParse(_igstR.text) ?? 0,
        cessR: double.tryParse(_cessR.text) ?? 0,
      );

  Widget _input(
    String label,
    TextEditingController controller,
    int nodeIndex, {
    bool numeric = false,
  }) => InvoiceField(
    label,
    TextField(
      controller: controller,
      focusNode: _nodes[nodeIndex],
      keyboardType: numeric
          ? const TextInputType.numberWithOptions(decimal: true)
          : null,
      textInputAction: TextInputAction.next,
      onSubmitted: (_) => _nodes[(nodeIndex + 1) % _nodes.length].requestFocus(),
      style: invoiceInput,
    ),
  );

  Widget _amount(String label, double value, {bool total = false}) =>
      InvoiceField(
        label,
        InputDecorator(
          decoration: InputDecoration(
            fillColor: total ? const Color(0xFFE6F6F3) : const Color(0xFFF5F7FA),
            enabledBorder: OutlineInputBorder(
              borderSide: BorderSide.none,
              borderRadius: BorderRadius.circular(9),
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              value.toStringAsFixed(2),
              style: total
                  ? invoiceInput.copyWith(
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF086D66),
                    )
                  : invoiceInput,
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final line = widget.line;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 1, color: invoiceBorder),
        Row(
          children: [
            Expanded(
              child: Text(
                'Item ${widget.index + 1}',
                style: invoiceLabel.copyWith(color: invoiceMuted),
              ),
            ),
            if (widget.onRemove != null)
              IconButton(
                tooltip: 'Remove item',
                icon: const Icon(
                  Icons.remove_circle_outline,
                  color: Color(0xFFB33D3D),
                  size: 20,
                ),
                onPressed: widget.onRemove,
              )
            else
              const SizedBox(height: 42),
          ],
        ),
        LayoutBuilder(
          builder: (_, box) {
            final columns = box.maxWidth >= 1100
                ? 10
                : box.maxWidth >= 560
                ? 5
                : 2;
            return InvoiceGrid(columns, [
              (columns == 2 ? 2 : 3, _input('Product / service', _prod, 0)),
              (1, _input('HSN ACS', _hsn, 1)),
              (1, _input('UOM', _uom, 2)),
              (1, _input('Quantity', _qty, 3, numeric: true)),
              (1, _input('Rate', _rate, 4, numeric: true)),
              (1, _amount('Amount', line.amt)),
              (1, _input('Less discount', _dis, 5, numeric: true)),
              (columns == 2 ? 2 : 1, _amount('Taxable value', line.amt)),
              (1, _input('CGST rate', _cgstR, 6, numeric: true)),
              (1, _amount('CGST amount', line.cgstA)),
              (1, _input('SGST rate', _sgstR, 7, numeric: true)),
              (1, _amount('SGST amount', line.sgstA)),
              (1, _input('IGST rate', _igstR, 8, numeric: true)),
              (1, _amount('IGST amount', line.igstA)),
              (1, _input('CESS rate', _cessR, 9, numeric: true)),
              (1, _amount('CESS amount', line.cessA)),
              (2, _amount('Total', line.total, total: true)),
            ]);
          },
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  @override
  void dispose() {
    for (final c in [_prod, _hsn, _uom, _qty, _rate, _dis, _cgstR, _sgstR, _igstR, _cessR]) {
      c.dispose();
    }
    for (final n in _nodes) n.dispose();
    super.dispose();
  }
}
