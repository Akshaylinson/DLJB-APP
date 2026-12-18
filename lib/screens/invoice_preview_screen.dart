import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import '../models/sales_hdr.dart';
import '../models/sales_ln.dart';
import '../utils/invoice_template.dart';

class InvoicePreviewScreen extends StatefulWidget {
  final SalesHdr hdr;
  final List<SalesLn> lines;

  const InvoicePreviewScreen({
    super.key,
    required this.hdr,
    required this.lines,
  });

  @override
  State<InvoicePreviewScreen> createState() => _InvoicePreviewScreenState();
}

class _InvoicePreviewScreenState extends State<InvoicePreviewScreen> {
  InvoiceTemplate _template = InvoiceTemplate.classic;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEDEDED),
      appBar: AppBar(
        title: const Text('Invoice Preview'),
        backgroundColor: const Color(0xFF2B2B2B),
        foregroundColor: Colors.white,
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: SegmentedButton<InvoiceTemplate>(
              style: SegmentedButton.styleFrom(
                backgroundColor: const Color(0xFF3B3B3B),
                foregroundColor: Colors.white70,
                selectedForegroundColor: Colors.white,
                selectedBackgroundColor: const Color(0xFF1A3A6B),
                textStyle: const TextStyle(fontSize: 12),
              ),
              segments: [
                for (final template in InvoiceTemplate.values)
                  ButtonSegment(
                    value: template,
                    label: Text(template.label),
                    icon: Icon(template.icon, size: 16),
                  ),
              ],
              selected: {_template},
              onSelectionChanged: (s) => setState(() => _template = s.first),
            ),
          ),
        ],
      ),
      body: PdfPreview(
        key: ValueKey(_template),
        build: (_) => _template.buildPdf(widget.hdr, widget.lines),
        initialPageFormat: PdfPageFormat.a4.landscape,
        allowPrinting: false,
        allowSharing: false,
        canChangePageFormat: false,
        canChangeOrientation: false,
        useActions: false,
        maxPageWidth: 1200,
        pdfFileName: 'invoice_preview.pdf',
        previewPageMargin: const EdgeInsets.all(8),
      ),
    );
  }
}
