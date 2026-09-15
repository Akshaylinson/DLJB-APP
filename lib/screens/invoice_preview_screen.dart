import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import '../models/sales_hdr.dart';
import '../models/sales_ln.dart';
import '../utils/invoice_pdf.dart';
import '../utils/invoice_pdf_classic.dart';

enum InvoiceTemplate { classic, modern }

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

  Future<Uint8List> _buildPdf(PdfPageFormat format) async {
    final doc = _template == InvoiceTemplate.classic
        ? await InvoicePdfClassic.build(widget.hdr, widget.lines)
        : await InvoicePdf.build(widget.hdr, widget.lines);
    return doc.save();
  }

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
              segments: const [
                ButtonSegment(
                  value: InvoiceTemplate.classic,
                  label: Text('Classic'),
                  icon: Icon(Icons.article_outlined, size: 16),
                ),
                ButtonSegment(
                  value: InvoiceTemplate.modern,
                  label: Text('Modern'),
                  icon: Icon(Icons.auto_awesome_outlined, size: 16),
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
        build: _buildPdf,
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
