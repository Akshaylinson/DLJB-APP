import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../db/app_database.dart';
import '../models/sales_hdr.dart';
import '../models/sales_ln.dart';
import 'sheets_client.dart';

class InvoiceSync {
  InvoiceSync(this._client);
  static final instance = InvoiceSync(SheetsClient());
  final SheetsClient _client;
  bool _busy = false;

  Future<T> _exclusive<T>(Future<T> Function() work) async {
    if (_busy) throw const SyncError('Sync in progress. Please wait.');
    _busy = true;
    try {
      return await work();
    } finally {
      _busy = false;
    }
  }

  Future<Json?> _config() async =>
      (await (await AppDatabase.db).query('sheets_config')).firstOrNull;
  Future<String?> endpoint() async => (await _config())?['url'] as String?;

  Json _encode(SalesHdr hdr, List<SalesLn> lines) {
    final header = hdr.toMap()
      ..remove('id')
      ..remove('dt_updt');
    for (final field in ['inv_dt', 'dt_sup']) {
      header[field] = (header[field] as String?)?.substring(0, 10);
    }
    return {
      'local': hdr.id,
      'header': header,
      'items': [
        for (final line in lines)
          line.toMap()
            ..remove('id')
            ..remove('hdr_id')
            ..remove('dt_updt'),
      ],
    };
  }

  Future<void> connect(String url, String key) => _exclusive(() async {
    if (!SheetsClient.endpoint.hasMatch(url) ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(key)) {
      throw const SyncError(
        'Enter the deployed /exec URL and the 64-character key from setupInvo.',
      );
    }
    final db = await AppDatabase.db;
    final previous = await _config();
    final secret = 'invo-sheets-${DateTime.now().microsecondsSinceEpoch}';
    final config = <String, dynamic>{
      'singleton': 1,
      'book': previous?['book'],
      'url': url,
      'secret_id': secret,
    };
    try {
      await _client.store(secret, key);
      // Authenticate before uploading any invoice data.
      final snapshot = await _client.send(config, {'action': 'pull'});
      config['book'] = snapshot['book'];
      final local = <Json>[];
      if (previous == null) {
        for (final hdr in (await AppDatabase.getAllHdr()).reversed) {
          local.add(_encode(hdr, await AppDatabase.getLinesForHdr(hdr.id!)));
        }
      }
      final result = local.isEmpty
          ? snapshot
          : await _client.send(config, {
              'action': 'connect',
              'invoices': local,
            });
      await db.transaction((txn) async {
        await txn.insert(
          'sheets_config',
          config,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        if (local.isNotEmpty) {
          final links = result['links'] as List;
          if (links.length != local.length) {
            throw const SyncError('Incomplete import. Reconnect to retry.');
          }
          for (final link in links) {
            await _link(txn, link['local'], link);
          }
        }
        await _merge(txn, result);
      });
    } catch (_) {
      await _client.forget(secret);
      rethrow;
    }
    if (previous != null) await _client.forget(previous['secret_id']);
  });

  Future<void> disconnect() => _exclusive(() async {
    final config = await _config();
    if (config == null) return;
    await (await AppDatabase.db).transaction((txn) async {
      await txn.delete('sheets_config');
      await txn.delete('sheets_links');
    });
    await _client.forget(config['secret_id']);
  });

  Future<bool> refresh() => _exclusive(() async {
    final config = await _config();
    if (config == null) return false;
    final result = await _client.send(config, {'action': 'pull'});
    await (await AppDatabase.db).transaction((txn) => _merge(txn, result));
    return true;
  });

  Future<void> _merge(Transaction txn, Json result) async {
    final links = {
      for (final row in await txn.query('sheets_links')) row['remote_id']: row,
    };
    final seen = <String>{};
    for (final data in result['invoices'] as List) {
      final id = data['id'] as String;
      final existing = links[id];
      if (!seen.add(id)) {
        throw const SyncError('Repeated invoice ID. Check Sheets.');
      }
      if (existing != null && existing['revision'] == data['rev']) continue;
      final hdr = SalesHdr.fromMap(data['header'])
          .copyWith(id: existing?['local_id'] as int?);
      final lines = [
        for (final row in data['items'] as List) SalesLn.fromMap(row),
      ];
      final localId = await _write(txn, hdr, lines);
      await _link(txn, localId, data);
    }
    // Never interpret a partial response or a missing row as a deletion.
    for (final id in result['deleted'] as List) {
      if (!seen.add(id)) throw const SyncError('Inconsistent deletion log.');
      final local = links[id];
      if (local != null) await _remove(txn, local['local_id'] as int);
    }
    if (!seen.containsAll(links.keys)) {
      throw const SyncError('Missing rows in Sheets. Local data retained.');
    }
  }

  Future<Json> _identity(int localId) async {
    final rows = await (await AppDatabase.db).query(
      'sheets_links',
      where: 'local_id = ?',
      whereArgs: [localId],
    );
    if (rows.isEmpty) {
      throw const SyncError(
        'Refresh the dashboard before editing this invoice.',
      );
    }
    return {'id': rows.single['remote_id'], 'rev': rows.single['revision']};
  }

  Future<int> save(SalesHdr hdr, List<SalesLn> lines) => _exclusive(() async {
    final config = await _config();
    Json? remote;
    if (config != null) {
      final invoice = _encode(hdr, lines);
      if (hdr.id != null) invoice.addAll(await _identity(hdr.id!));
      remote = await _client.send(config, {
        'action': 'save',
        'invoice': invoice,
      });
      if (remote['id'] is! String ||
          remote['rev'] is! String ||
          (hdr.id != null && remote['id'] != invoice['id'])) {
        throw const SyncError('Unconfirmed save. Refresh before retrying.');
      }
    }
    return (await AppDatabase.db).transaction((txn) async {
      final id = await _write(txn, hdr, lines);
      if (remote != null) await _link(txn, id, remote);
      return id;
    });
  });

  Future<void> delete(int id) => _exclusive(() async {
    final config = await _config();
    if (config != null) {
      final identity = await _identity(id);
      final response = await _client.send(config, {
        'action': 'delete',
        'invoice': identity,
      });
      if (response['removed'] != identity['id']) {
        throw const SyncError('Unconfirmed deletion. Refresh to check.');
      }
    }
    await (await AppDatabase.db).transaction((txn) => _remove(txn, id));
  });

  Future<void> _link(Transaction txn, int local, Json data) async {
    await txn.insert('sheets_links', {
      'local_id': local,
      'remote_id': data['id'],
      'revision': data['rev'],
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> _remove(Transaction txn, int id) async {
    await txn.delete('sales_ln', where: 'hdr_id = ?', whereArgs: [id]);
    await txn.delete('sales_hdr', where: 'id = ?', whereArgs: [id]);
    await txn.delete('sheets_links', where: 'local_id = ?', whereArgs: [id]);
  }

  Future<int> _write(Transaction txn, SalesHdr hdr, List<SalesLn> lines) async {
    final now = DateTime.now().toIso8601String();
    final row = hdr.toMap()
      ..remove('id')
      ..['dt_updt'] = now;
    final id = hdr.id ?? await txn.insert('sales_hdr', row);
    if (hdr.id != null) {
      final count = await txn.update(
        'sales_hdr',
        row,
        where: 'id = ?',
        whereArgs: [id],
      );
      if (count != 1) {
        throw const SyncError('Invoice missing. Refresh the dashboard.');
      }
      await txn.delete('sales_ln', where: 'hdr_id = ?', whereArgs: [id]);
    }
    for (final line in lines) {
      await txn.insert(
        'sales_ln',
        line.toMap()
          ..remove('id')
          ..['hdr_id'] = id
          ..['dt_updt'] = now,
      );
    }
    return id;
  }
}
