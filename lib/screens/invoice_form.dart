import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import '../db/app_database.dart';
import '../sync/invoice_sync.dart';
import '../sync/sheets_client.dart';
import '../db/invoice_history.dart';
import '../widgets/invoice_autocomplete.dart';
import '../db/settings_db.dart';
import '../models/sales_hdr.dart';
import '../widgets/delete_invoice_dialog.dart';
import '../models/sales_ln.dart';
import '../utils/amount_words.dart';
import '../utils/invoice_template.dart';
import 'invoice_preview_screen.dart';
import '../widgets/line_item_row.dart';
import '../widgets/invoice_fields.dart';

class InvoiceForm extends StatefulWidget {
  final int? hdrId;
  const InvoiceForm({super.key, this.hdrId});
  @override
  State<InvoiceForm> createState() => _InvoiceFormState();
}

class _InvoiceFormState extends State<InvoiceForm> {
  final _formKey = GlobalKey<FormState>();
  bool _loading = true;
  bool _saving  = false;

  // controllers
  final _invNo  = TextEditingController();
  String? _suggestedNumber;
  final _revCgC = TextEditingController(text: '0.00');
  final _state  = TextEditingController();
  final _staCd  = TextEditingController();
  final _traMd  = TextEditingController();
  final _vehNo  = TextEditingController();
  final _plSup  = TextEditingController();
  final _rName  = TextEditingController();
  final _rAdd   = TextEditingController();
  final _rGst   = TextEditingController();
  final _rPh    = TextEditingController();
  final _rStat  = TextEditingController();
  final _rSCd   = TextEditingController();
  final _sName  = TextEditingController();
  final _sAdd   = TextEditingController();
  final _sGst   = TextEditingController();
  final _sPh    = TextEditingController();
  final _sStat  = TextEditingController();
  final _ssCd   = TextEditingController();
  final _bDet   = TextEditingController();
  final _termc  = TextEditingController();

  DateTime? _invDt;
  DateTime? _dtSup;

  List<SalesLn> _lines = [];
  Map<String, double> _defaultRates = {};

  // navigation state
  List<int> _allIds = [];
  // An unsaved invoice sits just after the latest saved record.
  int _currentIndex = 0;
  int? get _currentId =>
      _currentIndex < _allIds.length ? _allIds[_currentIndex] : null;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      _defaultRates = await AppDatabase.getDefaultRates();
      _allIds = await AppDatabase.getAllHdrIds();

      final initialId = widget.hdrId;
      if (initialId != null && _allIds.contains(initialId)) {
        _currentIndex = _allIds.indexOf(initialId);
        await _loadRecord(initialId);
      } else {
        await _prepareNewRecord();
      }
    } catch (e) {
      debugPrint('_loadData error: $e');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadRecord(int id) async {
    final hdr = await AppDatabase.getHdr(id);
    if (hdr != null) _populateHdr(hdr);
    _lines = await AppDatabase.getLinesForHdr(id);
    if (_lines.isEmpty) _lines = [_emptyLine(1)];
  }

  void _populateHdr(SalesHdr h) {
    _invNo.text  = h.invNo;
    _revCgC.text = h.revCg.toStringAsFixed(2);
    _invDt  = h.invDt;
    _dtSup  = h.dtSup;
    _state.text  = h.state;
    _staCd.text  = h.staCd;
    _traMd.text  = h.traMd;
    _vehNo.text  = h.vehNo;
    _plSup.text  = h.plSup;
    _rName.text  = h.rName;
    _rAdd.text   = h.rAdd;
    _rGst.text   = h.rGst;
    _rPh.text    = h.rPh;
    _rStat.text  = h.rStat;
    _rSCd.text   = h.rSCd;
    _sName.text  = h.sName;
    _sAdd.text   = h.sAdd;
    _sGst.text   = h.sGst;
    _sPh.text    = h.sPh;
    _sStat.text  = h.sStat;
    _ssCd.text   = h.ssCd;
    _bDet.text   = h.bDet;
    _termc.text  = h.termc;
  }

  SalesLn _emptyLine(int slNo) => SalesLn(
        hdrId: 0, slNo: slNo,
        cgstR: _defaultRates[SettingsDb.keyCgstR] ?? 9.0,
        sgstR: _defaultRates[SettingsDb.keySgstR] ?? 9.0,
        igstR: _defaultRates[SettingsDb.keyIgstR] ?? 0.0,
        cessR: _defaultRates[SettingsDb.keyCessR] ?? 0.0,
      );

  double get _amtBt     => _lines.fold(0, (s, l) => s + l.amt);
  double get _totalCgst => _lines.fold(0, (s, l) => s + l.cgstA);
  double get _totalSgst => _lines.fold(0, (s, l) => s + l.sgstA);
  double get _totalIgst => _lines.fold(0, (s, l) => s + l.igstA);
  double get _totalCess => _lines.fold(0, (s, l) => s + l.cessA);
  double get _taxGst    => _totalCgst + _totalSgst + _totalIgst;
  double get _grandTotal => _lines.fold(0, (s, l) => s + l.total);
  double get _gstRv     => double.tryParse(_revCgC.text) ?? 0;

  Future<void> _save() async {
    if (_loading || _saving || !_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final hdr = _currentHdr();
    try {
      final id = await InvoiceSync.instance.save(hdr, List.of(_lines));
      if (hdr.id == null) {
        _allIds.add(id);
        _currentIndex = _allIds.length - 1;
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(error is SyncError ? error.message :
            'Save could not be confirmed. Refresh the dashboard before retrying.'),
      ));
      return;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (mounted) {
      _showRecordMessage('Invoice saved');
    }
  }

  void _showRecordMessage(String message) {
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        backgroundColor: Colors.green,
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 68),
        duration: const Duration(seconds: 2),
      ));
  }

  Future<void> _deleteRecord() async {
    final id = _currentId;
    if (id == null || _loading || _saving) return;

    // Identify the saved bill even if the user has edited the form.
    final saved = await AppDatabase.getHdr(id);
    if (!mounted || saved == null || _currentId != id || _loading || _saving) return;
    final confirmed = await confirmInvoiceDeletion(context, saved);
    if (!confirmed || !mounted || _currentId != id || _loading || _saving) return;

    setState(() => _loading = true);
    var deleted = false;
    try {
      await InvoiceSync.instance.delete(id);
      deleted = true;
      if (!mounted) return;
      _allIds.removeAt(_currentIndex);
      if (_allIds.isEmpty) {
        await _prepareNewRecord();
      } else {
        // Keep the same position unless the last record was removed.
        if (_currentIndex == _allIds.length) _currentIndex--;
        await _loadRecord(_allIds[_currentIndex]);
      }
      if (mounted) {
        _showRecordMessage('Invoice ${saved.invNo} deleted');
      }
    } catch (error) {
      if (!mounted) return;
      if (deleted) {
        Navigator.pop(context);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(deleted
            ? 'Invoice deleted. Could not load the next invoice: $error'
            : 'Could not delete invoice: $error')),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _newRecord() async {
    if (_loading || _saving) return;
    setState(() => _loading = true);
    try {
      await _prepareNewRecord();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _prepareNewRecord() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final strings = await AppDatabase.getDefaultStrings();
    final number = await AppDatabase.nextInvoiceNumber(today);
    if (!mounted) return;

    _currentIndex = _allIds.length;
    for (final controller in _allControllers) {
      controller.clear();
    }
    _revCgC.text = '0.00';
    _invDt = today;
    _dtSup = today;
    _suggestedNumber = number;
    _invNo.text = number;
    _bDet.text   = strings[SettingsDb.keyBankDet] ?? '';
    _termc.text  = strings[SettingsDb.keyTermsc]  ?? '';
    _sName.text  = strings[SettingsDb.keyCoName]  ?? '';
    _sAdd.text   = strings[SettingsDb.keyCoAdd]   ?? '';
    _sPh.text    = strings[SettingsDb.keyCoPhone] ?? '';
    _sGst.text   = strings[SettingsDb.keyCoGst]   ?? '';
    _sStat.text  = strings[SettingsDb.keyCoState] ?? '';
    _ssCd.text   = strings[SettingsDb.keyCoStCd]  ?? '';
    _lines = [_emptyLine(1)];
  }

  Future<void> _navigate(int newIndex) async {
    if (_loading || _saving || newIndex < 0 || newIndex >= _allIds.length) return;
    setState(() { _loading = true; _currentIndex = newIndex; });
    await _loadRecord(_allIds[newIndex]);
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _printPreview() async {
    try {
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => InvoicePreviewScreen(
            hdr: _currentHdr(),
            lines: List<SalesLn>.from(_lines),
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Preview error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _printDirect() async {
    try {
      if (await InvoiceSync.instance.endpoint() != null) {
        final saved = _currentId == null ? null : await AppDatabase.getHdr(_currentId!);
        if (!mounted) return;
        if (saved == null || saved.invNo != _invNo.text.trim() ||
            !DateUtils.isSameDay(saved.invDt, _invDt)) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Save the invoice in Sheets to confirm its number before printing.'),
          ));
          return;
        }
      }
      if (!mounted) return;
      final template = await choosePrintTemplate(context);
      if (template == null || !mounted) return;

      final bytes = await template.buildPdf(_currentHdr(), List.of(_lines));
      if (!mounted) return;
      await Printing.layoutPdf(
        format: PdfPageFormat.a4.landscape,
        onLayout: (_) async => bytes,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Print error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  SalesHdr _currentHdr() => SalesHdr(
        id: _currentId,
        invNo: _invNo.text.trim(),
        invDt: _invDt,
        revCg: double.tryParse(_revCgC.text) ?? 0,
        state: _state.text.trim(),
        staCd: _staCd.text.trim(),
        traMd: _traMd.text.trim(),
        vehNo: _vehNo.text.trim(),
        dtSup: _dtSup,
        plSup: _plSup.text.trim(),
        rName: _rName.text.trim(),
        rAdd:  _rAdd.text.trim(),
        rGst:  _rGst.text.trim(),
        rPh:   _rPh.text.trim(),
        rStat: _rStat.text.trim(),
        rSCd:  _rSCd.text.trim(),
        sName: _sName.text.trim(),
        sAdd:  _sAdd.text.trim(),
        sGst:  _sGst.text.trim(),
        sPh:   _sPh.text.trim(),
        sStat: _sStat.text.trim(),
        ssCd:  _ssCd.text.trim(),
        wAmt:  AmountWords.convert(_grandTotal),
        bDet:  _bDet.text.trim(),
        termc: _termc.text.trim(),
        amtBt: _amtBt, cgst: _totalCgst, sgst: _totalSgst,
        igst: _totalIgst, txgst: _taxGst, taxAt: _grandTotal,
        gstRv: _gstRv, cess: _totalCess,
      );

  Future<void> _pickDate(bool isInvDt) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: (isInvDt ? _invDt : _dtSup) ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (!mounted || picked == null) return;
    if (!isInvDt) {
      setState(() => _dtSup = picked);
      return;
    }

    final refreshNumber = _currentId == null &&
        _invNo.text == _suggestedNumber &&
        _invDt?.year != picked.year;
    setState(() => _invDt = picked);
    if (refreshNumber) {
      final number = await AppDatabase.nextInvoiceNumber(picked);
      if (!mounted || _saving || _loading || _currentId != null ||
          _invDt != picked || _invNo.text != _suggestedNumber) {
        return;
      }
      _suggestedNumber = number;
      _invNo.text = number;
    }
  }

  List<TextEditingController> get _allControllers => [
    _invNo, _revCgC, _state, _staCd, _traMd, _vehNo, _plSup,
    _rName, _rAdd, _rGst, _rPh, _rStat, _rSCd,
    _sName, _sAdd, _sGst, _sPh, _sStat, _ssCd,
    _bDet, _termc,
  ];

  @override
  Widget build(BuildContext context) {
    final recLabel = _currentId == null
        ? 'New Record'
        : '${_currentIndex + 1} of ${_allIds.length} records';
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(9),
      borderSide: const BorderSide(color: Color(0xFFCBD3DF)),
    );
    final theme = Theme.of(context);
    final form = Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(primary: invoiceAccent),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 11,
            vertical: 12,
          ),
          border: border,
          enabledBorder: border,
          focusedBorder: border.copyWith(
            borderSide: const BorderSide(color: invoiceAccent, width: 1.6),
          ),
        ),
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F7FA),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, size) {
              final narrow = size.maxWidth < 760;
              final pad = narrow ? 12.0 : 24.0;
              return Column(
                children: [
                  _header(recLabel, narrow),
                  Expanded(
                    child: _loading
                        ? const Center(child: CircularProgressIndicator())
                        : Form(
                            key: _formKey,
                            child: SingleChildScrollView(
                              padding: EdgeInsets.all(pad),
                              child: Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 1560,
                                  ),
                                  child: LayoutBuilder(
                                    builder: (_, box) {
                                      final cols = box.maxWidth >= 900 ? 2 : 1;
                                      return Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        spacing: 16,
                                        children: [
                                          _details(),
                                          InvoiceGrid(cols, [
                                            (
                                              1,
                                              _party(
                                                'Receiver (billed to)',
                                                Icons.person_outline_rounded,
                                                const Color(0xFF0B877F),
                                                _rName,
                                                _rAdd,
                                                _rGst,
                                                _rPh,
                                                _rStat,
                                                _rSCd,
                                              ),
                                            ),
                                            (
                                              1,
                                              _party(
                                                'Consignee (shipped to)',
                                                Icons.local_shipping_outlined,
                                                const Color(0xFF8152BB),
                                                _sName,
                                                _sAdd,
                                                _sGst,
                                                _sPh,
                                                _sStat,
                                                _ssCd,
                                              ),
                                            ),
                                          ]),
                                          _items(),
                                          InvoiceGrid(cols, [
                                            (1, _notes()),
                                            (1, _totals()),
                                          ]),
                                        ],
                                      );
                                    },
                                  ),
                                ),
                              ),
                            ),
                          ),
                  ),
                  _actions(narrow),
                ],
              );
            },
          ),
        ),
      ),
    );
    return PopScope(
      canPop: !_saving,
      child: AbsorbPointer(absorbing: _saving, child: form),
    );
  }

  Widget _header(String record, bool narrow) {
    final navigation = [
      _button('First', Icons.first_page, () => _navigate(0), compact: narrow),
      _button(
        'Prev',
        Icons.chevron_left,
        () => _navigate(_currentIndex - 1),
        compact: narrow,
      ),
      _button(
        'Next',
        Icons.chevron_right,
        () => _navigate(_currentIndex + 1),
        compact: narrow,
      ),
      _button(
        'Last',
        Icons.last_page,
        () => _navigate(_allIds.length - 1),
        compact: narrow,
      ),
    ];
    return Container(
      padding: EdgeInsets.fromLTRB(4, 6, narrow ? 10 : 22, 6),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: invoiceBorder)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              BackButton(
                color: invoiceInk,
                onPressed: () => Navigator.pop(context),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'Invoice form',
                        style: TextStyle(
                          color: invoiceInk,
                          fontWeight: FontWeight.w700,
                          fontSize: 21,
                          letterSpacing: -.5,
                        ),
                      ),
                    ),
                    Text(
                      record,
                      style: const TextStyle(color: invoiceMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              if (!narrow) ...[...navigation, const SizedBox(width: 20)],
              FilledButton.icon(
                onPressed: _save,
                icon: _saving
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.check_rounded, size: 20),
                label: const Text('Save'),
                style: FilledButton.styleFrom(
                  backgroundColor: invoiceAccent,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
          if (narrow)
            Row(
              children: [
                for (final button in navigation) Expanded(child: button),
              ],
            ),
        ],
      ),
    );
  }

  Widget _actions(bool narrow) {
    final actions = [
      _button(
        'New',
        Icons.add_rounded,
        _newRecord,
        compact: narrow,
        color: invoiceAccent,
      ),
      _button(
        'Delete',
        Icons.delete_outline_rounded,
        _currentId == null || _loading || _saving ? null : _deleteRecord,
        compact: narrow,
        color: const Color(0xFFB33D3D),
      ),
      if (!narrow) const Spacer(),
      _button(
        'Preview',
        Icons.preview_outlined,
        _printPreview,
        compact: narrow,
      ),
      _button('Print', Icons.print_outlined, _printDirect, compact: narrow),
    ];
    return Container(
      padding: EdgeInsets.symmetric(horizontal: narrow ? 4 : 20, vertical: 6),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: invoiceBorder)),
      ),
      child: Row(
        children: narrow
            ? [for (final action in actions) Expanded(child: action)]
            : actions,
      ),
    );
  }

  Widget _button(
    String name,
    IconData icon,
    VoidCallback? action, {
    required bool compact,
    Color color = invoiceInk,
  }) {
    return TextButton(
      onPressed: action,
      style: TextButton.styleFrom(
        foregroundColor: color,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 3 : 12,
          vertical: 4,
        ),
        minimumSize: const Size(0, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
      ),
      child: compact
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 19),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(name, style: const TextStyle(fontSize: 12)),
                ),
              ],
            )
          : Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [Icon(icon, size: 19), Text(name)],
            ),
    );
  }

  Widget _section(String title, IconData icon, Color color, Widget body) =>
      Container(
        padding: EdgeInsets.all(
          MediaQuery.sizeOf(context).width < 600 ? 14 : 18,
        ),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: invoiceBorder),
          boxShadow: const [
            BoxShadow(
              color: Color(0x050F243D),
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Row(
              spacing: 10,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: color, size: 20),
                ),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: invoiceInk,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.35,
                    ),
                  ),
                ),
              ],
            ),
            body,
          ],
        ),
      );

  Widget _details() => _section(
    'Invoice details',
    Icons.receipt_long_outlined,
    const Color(0xFF4764C6),
    LayoutBuilder(
      builder: (_, box) {
        final cols = box.maxWidth >= 880
            ? 5
            : box.maxWidth >= 560
            ? 3
            : box.maxWidth >= 300
            ? 2
            : 1;
        return InvoiceGrid(cols, [
          (1, _field('Invoice no.', _invNo, required: true)),
          (1, _field('Reverse charge', _revCgC, type: TextInputType.number)),
          (1, _field('State', _state, history: InvoiceHistoryField.state)),
          (1, _field('Transport mode', _traMd, history: InvoiceHistoryField.transport)),
          (1, _date('Date of supply', _dtSup, false)),
          (1, _date('Invoice date', _invDt, true)),
          (1, _field('State code', _staCd, history: InvoiceHistoryField.stateCode)),
          (1, _field('Vehicle number', _vehNo, history: InvoiceHistoryField.vehicle)),
          (cols == 5 || cols == 2 ? 2 : 1, _field('Place of supply', _plSup, history: InvoiceHistoryField.place)),
        ]);
      },
    ),
  );

  Widget _date(String label, DateTime? date, bool invoice) => InvoiceField(
    label,
    InkWell(
      onTap: () => _pickDate(invoice),
      borderRadius: BorderRadius.circular(9),
      child: InputDecorator(
        decoration: const InputDecoration(),
        child: Row(
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  date == null ? '' : DateFormat('dd-MM-yyyy').format(date),
                  style: invoiceInput,
                ),
              ),
            ),
            const Icon(
              Icons.calendar_today_outlined,
              size: 16,
              color: invoiceMuted,
            ),
          ],
        ),
      ),
    ),
  );

  Widget _field(
    String label,
    TextEditingController controller, {
    int lines = 1,
    bool required = false,
    TextInputType? type,
    InvoiceHistoryField? history,
  }) {
    String? validate(String? value) =>
        value == null || value.trim().isEmpty ? 'Required' : null;
    return InvoiceField(
      label,
      history != null && _currentId == null
          ? InvoiceAutocomplete(
              key: ValueKey(history),
              field: history,
              controller: controller,
              validator: required ? validate : null,
              onReceiverSelected: _fillReceiver,
            )
          : TextFormField(
              controller: controller,
              maxLines: lines,
              keyboardType: type,
              textInputAction: lines == 1 ? TextInputAction.next : TextInputAction.newline,
              onFieldSubmitted: lines == 1 ? (_) => FocusScope.of(context).nextFocus() : null,
              style: invoiceInput,
              validator: required ? validate : null,
            ),
    );
  }

  void _fillReceiver(ReceiverDetails details) {
    _rAdd.text = details.address;
    _rGst.text = details.gst;
    _rPh.text = details.phone;
    _rStat.text = details.state;
    _rSCd.text = details.code;
  }

  Widget _party(
    String title,
    IconData icon,
    Color color,
    TextEditingController name,
    TextEditingController address,
    TextEditingController gst,
    TextEditingController phone,
    TextEditingController state,
    TextEditingController code,
  ) => _section(
    title,
    icon,
    color,
    LayoutBuilder(
      builder: (_, box) {
        final cols = box.maxWidth >= 400 ? 2 : 1;
        return InvoiceGrid(cols, [
          (cols, _field('Name', name, required: true, history: name == _rName ? InvoiceHistoryField.receiver : null)),
          (cols, _field('Address', address, lines: 2)),
          (1, _field('GSTIN', gst)),
          (1, _field('Phone', phone, type: TextInputType.phone)),
          (1, _field('State', state)),
          (1, _field('State code', code)),
        ]);
      },
    ),
  );

  Widget _items() => _section(
    'Products & services',
    Icons.inventory_2_outlined,
    invoiceAccent,
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._lines.asMap().entries.map(
          (e) => LineItemRow(
            key: ValueKey((_currentId, e.key)),
            line: e.value,
            index: e.key,
            onChanged: (updated) => setState(() => _lines[e.key] = updated),
            onRemove: _lines.length > 1
                ? () => setState(() {
                    _lines.removeAt(e.key);
                    for (int i = 0; i < _lines.length; i++) {
                      _lines[i] = _lines[i].copyWith(slNo: i + 1);
                    }
                  })
                : null,
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () =>
                setState(() => _lines.add(_emptyLine(_lines.length + 1))),
            icon: const Icon(Icons.add, size: 19),
            label: const Text('Add Item'),
          ),
        ),
      ],
    ),
  );

  Widget _notes() => _section(
    'Payment details',
    Icons.account_balance_outlined,
    const Color(0xFF4764C6),
    Column(
      spacing: 14,
      children: [
        InvoiceField(
          'Bank details',
          TextField(controller: _bDet, maxLines: 5, style: invoiceInput),
        ),
        InvoiceField(
          'Terms and conditions',
          TextField(controller: _termc, maxLines: 5, style: invoiceInput),
        ),
      ],
    ),
  );

  Widget _totals() => _section(
    'Invoice summary',
    Icons.account_balance_wallet_outlined,
    const Color(0xFF0B877F),
    Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        _total('Total amount before tax', _amtBt),
        _total('Add CGST', _totalCgst),
        _total('Add SGST', _totalSgst),
        _total('Add IGST', _totalIgst),
        _total('Add CESS', _totalCess),
        _total('Tax amount (GST)', _taxGst),
        const Divider(height: 1, color: invoiceBorder),
        _total('Total amount after tax', _grandTotal, highlight: true),
        _total('GST payable on reverse charge', _gstRv),
        const Divider(height: 1, color: invoiceBorder),
        const Text('Total invoice amount in words', style: invoiceLabel),
        Text(AmountWords.convert(_grandTotal), style: invoiceInput),
      ],
    ),
  );

  Widget _total(String name, double value, {bool highlight = false}) => Row(
    spacing: 10,
    children: [
      Expanded(
        flex: 3,
        child: Text(
          name,
          style: highlight
              ? invoiceLabel
              : invoiceInput.copyWith(color: invoiceMuted),
        ),
      ),
      Expanded(
        flex: 2,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerRight,
          child: Text(
            '₹${value.toStringAsFixed(2)}',
            style: highlight
                ? invoiceLabel.copyWith(color: invoiceAccent, fontSize: 18)
                : invoiceInput,
          ),
        ),
      ),
    ],
  );

  @override
  void dispose() {
    for (final c in _allControllers) { c.dispose(); }
    super.dispose();
  }
}
