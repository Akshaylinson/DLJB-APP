import 'package:flutter/material.dart';

import '../sync/invoice_sync.dart';
import '../sync/sheets_client.dart';

class SheetsScreen extends StatefulWidget {
  const SheetsScreen({super.key});

  @override
  State<SheetsScreen> createState() => _SheetsScreenState();
}

class _SheetsScreenState extends State<SheetsScreen> {
  final _sync = InvoiceSync.instance;
  final _url = TextEditingController();
  final _key = TextEditingController();
  bool _linked = false, _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _sync.endpoint().then((url) {
      if (!mounted) return;
      _url.text = url ?? '';
      setState(() {
        _linked = url != null;
        _busy = false;
      });
    });
  }

  @override
  void dispose() {
    _url.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _change({bool disconnect = false}) async {
    final title = disconnect ? 'Disconnect this device?' : 'Sync all invoices?';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(
          disconnect
              ? 'Invoices stay on this device and in Sheets. Changes will no longer sync. Reconnecting imports local invoices again, including any deleted elsewhere.'
              : 'This shares all saved invoices, customer details, items, taxes, bank details and terms with the configured spreadsheet. Other linked devices can edit and delete them. Only use your own deployment.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(disconnect ? 'Disconnect' : 'Connect'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (disconnect) {
        await _sync.disconnect();
      } else {
        await _sync.connect(_url.text.trim(), _key.text.trim());
      }
      if (!mounted) return;
      _key.clear();
      if (disconnect) _url.clear();
      _linked = !disconnect;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _linked
                ? 'Invoices synced with Google Sheets'
                : 'Device disconnected',
          ),
        ),
      );
    } catch (e) {
      _error = e is SyncError ? e.message : 'Connection failed. Check device credential storage and the Apps Script setup.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      backgroundColor: const Color(0xFFF5F7FA),
      appBar: AppBar(
        title: const Text('Google Sheets'),
        backgroundColor: Colors.white,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Card(
                color: Colors.white,
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: [
                      Text(
                        _linked
                            ? 'Linked to Google Sheets'
                            : 'Local storage only',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const Text(
                        'Use the same Apps Script deployment and private key on each device. Linked invoices are saved locally and in Sheets. Saving or deleting requires internet access.',
                      ),
                      TextField(
                        controller: _url,
                        enabled: !_busy,
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        decoration: const InputDecoration(
                          labelText: 'Web app URL',
                          hintText: 'https://script.google.com/macros/s/…/exec',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      TextField(
                        controller: _key,
                        enabled: !_busy,
                        obscureText: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: const InputDecoration(
                          labelText: 'Private connection key',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      if (_error != null)
                        Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      if (_busy)
                        const LinearProgressIndicator()
                      else ...[
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFC74912),
                          ),
                          onPressed: () => _change(),
                          icon: const Icon(Icons.sync),
                          label: Text(
                            _linked ? 'Update connection' : 'Connect and sync',
                          ),
                        ),
                        if (_linked)
                          TextButton(
                            onPressed: () => _change(disconnect: true),
                            child: const Text('Disconnect this device'),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
