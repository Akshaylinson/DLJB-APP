import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/sales_hdr.dart';
import '../models/sales_ln.dart';
import 'invoice_pdf.dart';
import 'invoice_pdf_classic.dart';

enum InvoiceTemplate {
  classic('Classic', Icons.article_outlined),
  modern('Modern', Icons.auto_awesome_outlined);

  const InvoiceTemplate(this.label, this.icon);

  final String label;
  final IconData icon;

  Future<Uint8List> buildPdf(SalesHdr hdr, List<SalesLn> lines) async {
    final doc = await switch (this) {
      classic => InvoicePdfClassic.build(hdr, lines),
      modern => InvoicePdf.build(hdr, lines),
    };
    return doc.save();
  }
}

Future<InvoiceTemplate?> choosePrintTemplate(BuildContext context) {
  return showDialog<InvoiceTemplate>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Choose print template'),
      contentPadding: const EdgeInsets.only(top: 12),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final template in InvoiceTemplate.values)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: Icon(template.icon),
              title: Text(template.label),
              onTap: () => Navigator.pop(context, template),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    ),
  );
}
