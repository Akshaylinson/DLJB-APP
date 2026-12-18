import 'package:flutter/material.dart';

const invoiceInk = Color(0xFF192538);
const invoiceMuted = Color(0xFF5D6B80);
const invoiceBorder = Color(0xFFE1E6ED);
const invoiceAccent = Color(0xFFC74912);
const invoiceInput = TextStyle(fontSize: 14, height: 1.4, color: invoiceInk);
const invoiceLabel = TextStyle(
  fontSize: 13,
  fontWeight: FontWeight.w600,
  color: invoiceInk,
);

/// Fields span one or more tracks, keeping matching columns aligned as they wrap.
class InvoiceGrid extends StatelessWidget {
  const InvoiceGrid(this.columns, this.fields, {super.key});
  final int columns;
  final List<(int, Widget)> fields;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, constraints) {
      const gap = 12.0;
      final track = (constraints.maxWidth + gap) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final (span, field) in fields)
            SizedBox(
              width: (track * span - gap).truncateToDouble(),
              child: field,
            ),
        ],
      );
    },
  );
}

class InvoiceField extends StatelessWidget {
  const InvoiceField(this.label, this.child, {super.key});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label, style: invoiceLabel),
      const SizedBox(height: 5),
      Semantics(label: label, child: child),
    ],
  );
}
