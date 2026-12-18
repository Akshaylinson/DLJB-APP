import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/sales_hdr.dart';

Future<bool> confirmInvoiceDeletion(
  BuildContext context,
  SalesHdr invoice,
) async {
  final date = invoice.invDt;
  final amount = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Delete invoice ${invoice.invNo}?'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Invoice date: ${date == null ? '—' : DateFormat('dd-MM-yyyy').format(date)}',
          ),
          Text('Billed to: ${invoice.rName.isEmpty ? '—' : invoice.rName}'),
          Text('Total: ${amount.format(invoice.taxAt)}'),
          const SizedBox(height: 16),
          const Text(
            'This permanently deletes the saved invoice and all its items. This cannot be undone.',
          ),
        ],
      ),
      actions: [
        TextButton(
          autofocus: true,
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Delete invoice'),
        ),
      ],
    ),
  );
  return confirmed == true;
}
