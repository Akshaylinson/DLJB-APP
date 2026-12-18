import 'package:flutter/material.dart';
import '../db/app_database.dart';
import '../db/settings_db.dart';
import 'sheets_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  // Tax rates
  final _cgstR  = TextEditingController();
  final _sgstR  = TextEditingController();
  final _igstR  = TextEditingController();
  final _cessR  = TextEditingController();
  // Company details
  final _coName  = TextEditingController();
  final _coAdd   = TextEditingController();
  final _coPhone = TextEditingController();
  final _coGst   = TextEditingController();
  final _coState = TextEditingController();
  final _coStCd  = TextEditingController();
  // Invoice defaults
  final _bankDet = TextEditingController();
  final _termc   = TextEditingController();

  bool _loading = true;
  bool _saving  = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rates   = await AppDatabase.getDefaultRates();
    final strings = await AppDatabase.getDefaultStrings();
    _cgstR.text   = (rates[SettingsDb.keyCgstR]  ?? 9.0).toString();
    _sgstR.text   = (rates[SettingsDb.keySgstR]  ?? 9.0).toString();
    _igstR.text   = (rates[SettingsDb.keyIgstR]  ?? 0.0).toString();
    _cessR.text   = (rates[SettingsDb.keyCessR]  ?? 0.0).toString();
    _coName.text  = strings[SettingsDb.keyCoName]  ?? '';
    _coAdd.text   = strings[SettingsDb.keyCoAdd]   ?? '';
    _coPhone.text = strings[SettingsDb.keyCoPhone] ?? '';
    _coGst.text   = strings[SettingsDb.keyCoGst]   ?? '';
    _coState.text = strings[SettingsDb.keyCoState] ?? '';
    _coStCd.text  = strings[SettingsDb.keyCoStCd]  ?? '';
    _bankDet.text = strings[SettingsDb.keyBankDet] ?? '';
    _termc.text   = strings[SettingsDb.keyTermsc]  ?? '';
    setState(() => _loading = false);
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await AppDatabase.saveRate(SettingsDb.keyCgstR, double.tryParse(_cgstR.text) ?? 0);
    await AppDatabase.saveRate(SettingsDb.keySgstR, double.tryParse(_sgstR.text) ?? 0);
    await AppDatabase.saveRate(SettingsDb.keyIgstR, double.tryParse(_igstR.text) ?? 0);
    await AppDatabase.saveRate(SettingsDb.keyCessR, double.tryParse(_cessR.text) ?? 0);
    await AppDatabase.saveSetting(SettingsDb.keyCoName,  _coName.text.trim());
    await AppDatabase.saveSetting(SettingsDb.keyCoAdd,   _coAdd.text.trim());
    await AppDatabase.saveSetting(SettingsDb.keyCoPhone, _coPhone.text.trim());
    await AppDatabase.saveSetting(SettingsDb.keyCoGst,   _coGst.text.trim());
    await AppDatabase.saveSetting(SettingsDb.keyCoState, _coState.text.trim());
    await AppDatabase.saveSetting(SettingsDb.keyCoStCd,  _coStCd.text.trim());
    await AppDatabase.saveSetting(SettingsDb.keyBankDet, _bankDet.text.trim());
    await AppDatabase.saveSetting(SettingsDb.keyTermsc,  _termc.text.trim());
    setState(() => _saving = false);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Settings saved'), backgroundColor: Colors.green),
      );
    }
  }

  static const _ink = Color(0xFF192538);
  static const _muted = Color(0xFF5D6B80);
  static const _border = Color(0xFFE1E6ED);
  static const _accent = Color(0xFFC74912);

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 600;
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        foregroundColor: _ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: compact ? 62 : 72,
        shape: const Border(bottom: BorderSide(color: _border)),
        centerTitle: false,
        titleSpacing: 0,
        title: const FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'Settings',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 22,
              letterSpacing: -.6,
            ),
          ),
        ),
        actions: [
          Padding(
            padding: EdgeInsets.only(right: compact ? 14 : 28),
            child: FilledButton.icon(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: _accent,
                foregroundColor: Colors.white,
                disabledBackgroundColor: _accent,
                disabledForegroundColor: Colors.white,
                minimumSize: const Size(0, 44),
                padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : const Icon(Icons.check_rounded, size: 20),
              label: Text(
                compact ? 'Save' : 'Save changes',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _accent))
          : SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: EdgeInsets.all(compact ? 14 : 28),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1160),
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final wide = constraints.maxWidth >= 800;
                        final gap = compact ? 14.0 : 18.0;
                        final name = _field('Company name', _coName);
                        final address = _field('Address', _coAdd, maxLines: 2);
                        final phone = _field(
                          'Phone',
                          _coPhone,
                          keyboardType: TextInputType.phone,
                        );
                        final gst = _field('GSTIN', _coGst);
                        final state = _pair(
                          _field('State', _coState),
                          _field('State code', _coStCd),
                          stacked: constraints.maxWidth < 350,
                          leftFlex: 2,
                        );

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: gap,
                          children: [
                            _section(
                              title: 'Company & consignee',
                              description: 'These details appear on printed invoices and fill the consignee fields on new invoices.',
                              icon: Icons.business_outlined,
                              color: const Color(0xFF4764C6),
                              child: wide
                                  ? _pair(
                                      Column(
                                        spacing: 14,
                                        children: [name, address],
                                      ),
                                      Column(
                                        spacing: 14,
                                        children: [_pair(phone, gst), state],
                                      ),
                                    )
                                  : Column(
                                      spacing: 14,
                                      children: [
                                        name,
                                        address,
                                        _pair(phone, gst, stacked: compact),
                                        state,
                                      ],
                                    ),
                            ),
                            _section(
                              title: 'Default tax rates',
                              description: 'These rates apply to new items. You can change them for each item.',
                              icon: Icons.percent_rounded,
                              color: _accent,
                              child: _pair(
                                _pair(
                                  _rate('CGST', _cgstR),
                                  _rate('SGST', _sgstR),
                                ),
                                _pair(
                                  _rate('IGST', _igstR),
                                  _rate('CESS', _cessR),
                                ),
                                stacked: constraints.maxWidth < 660,
                              ),
                            ),
                            _pair(
                              _section(
                                title: 'Bank details',
                                icon: Icons.account_balance_outlined,
                                color: const Color(0xFF0B877F),
                                child: _field(
                                  'Bank details',
                                  _bankDet,
                                  maxLines: 4,
                                  showLabel: false,
                                ),
                              ),
                              _section(
                                title: 'Terms & conditions',
                                icon: Icons.article_outlined,
                                color: const Color(0xFF8152BB),
                                child: _field(
                                  'Terms & conditions',
                                  _termc,
                                  maxLines: 4,
                                  showLabel: false,
                                ),
                              ),
                              stacked: !wide,
                              gap: gap,
                            ),
                            Material(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              child: ListTile(
                                leading: const Icon(Icons.cloud_sync_outlined, color: _accent),
                                title: const Text('Google Sheets'),
                                subtitle: const Text('Manage invoice sync across devices'),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => Navigator.push(context, MaterialPageRoute(
                                  builder: (_) => const SheetsScreen(),
                                )),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _pair(
    Widget left,
    Widget right, {
    bool stacked = false,
    int leftFlex = 1,
    double gap = 16,
  }) {
    if (stacked) return Column(spacing: gap, children: [left, right]);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: gap,
      children: [
        Expanded(flex: leftFlex, child: left),
        Expanded(child: right),
      ],
    );
  }

  Widget _section({
    required String title,
    required IconData icon,
    required Color color,
    required Widget child,
    String? description,
  }) {
    return Container(
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width < 600 ? 16 : 22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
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
        children: [
          Row(
            children: [
              Container(
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .10),
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.all(9),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.35,
                  ),
                ),
              ),
            ],
          ),
          if (description != null) ...[
            const SizedBox(height: 8),
            Text(
              description,
              style: const TextStyle(fontSize: 13, color: _muted, height: 1.45),
            ),
          ],
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  Widget _rate(String label, TextEditingController controller) => _field(
    label,
    controller,
    suffix: '%',
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
  );

  Widget _field(
    String label,
    TextEditingController controller, {
    int maxLines = 1,
    TextInputType? keyboardType,
    String? suffix,
    bool showLabel = true,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(9),
      borderSide: const BorderSide(color: Color(0xFFCBD3DF)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showLabel) ...[
          Text(
            label,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: _ink,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 6),
        ],
        Semantics(
          label: label,
          child: TextField(
            controller: controller,
            keyboardType: keyboardType,
            maxLines: maxLines,
            cursorColor: _accent,
            style: const TextStyle(fontSize: 15, height: 1.4, color: _ink),
            decoration: InputDecoration(
              suffixText: suffix,
              suffixStyle: const TextStyle(color: _muted),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 13,
                vertical: 13,
              ),
              isDense: true,
              border: border,
              enabledBorder: border,
              focusedBorder: border.copyWith(
                borderSide: const BorderSide(color: _accent, width: 1.6),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    for (final c in [_cgstR, _sgstR, _igstR, _cessR, _coName, _coAdd,
        _coPhone, _coGst, _coState, _coStCd, _bankDet, _termc]) {
      c.dispose();
    }
    super.dispose();
  }
}
