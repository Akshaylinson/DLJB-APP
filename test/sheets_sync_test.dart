import 'dart:convert';
import 'dart:io';

import 'package:dljb_app/db/app_database.dart';
import 'package:dljb_app/models/sales_hdr.dart';
import 'package:dljb_app/models/sales_ln.dart';
import 'package:dljb_app/sync/invoice_sync.dart';
import 'package:dljb_app/sync/sheets_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Simulator extends SheetsClient {
  _Simulator(this.file);
  final String file;
  bool offline = false;
  final keys = <String, String>{};
  @override
  Future<void> store(String id, String key) async {
    keys[id] = key;
  }

  @override
  Future<void> forget(String id) async {
    keys.remove(id);
  }

  @override
  Future<Json> send(Json config, Json payload) async {
    if (offline) throw const SyncError('Offline');
    final p = await Process.start('node', ['test/sheets_simulator.js', file]);
    p.stdin.write(
      jsonEncode({
        ...payload,
        'key': keys[config['secret_id']],
        'version': 1,
        'book': config['book'],
      }),
    );
    await p.stdin.close();
    final output = await utf8.decoder.bind(p.stdout).join();
    expect(
      await p.exitCode,
      0,
      reason: await utf8.decoder.bind(p.stderr).join(),
    );
    final result = jsonDecode(output) as Json;
    if (result['error'] != null) throw SyncError(result['error']);
    return result;
  }
}

void main() {
  test(
    'Code.gs and SQLite agree on imports, versions, collisions and deletions',
    () async {
      sqfliteFfiInit();
      final directory = await Directory.systemTemp.createTemp('invo-sync');
      await databaseFactoryFfi.setDatabasesPath(directory.path);
      final db = await AppDatabase.db;
      expect(db.path, startsWith(directory.path));
      addTearDown(() async {
        await db.close();
        await directory.delete(recursive: true);
      });
      final client = _Simulator('${directory.path}/sheet.json');
      final sync = InvoiceSync(client);
      const url = 'https://script.google.com/macros/s/test/exec';
      final key = 'a' * 64;
      final h = SalesHdr(
        invNo: '01',
        invDt: DateTime(2026, 9, 1),
        dtSup: DateTime(2026, 9, 2),
        rName: 'Buyer',
        sName: 'Recipient',
        rPh: '0123',
        taxAt: 118,
        termc: 'Terms',
        bDet: 'Bank\nDetails',
      );
      final line = SalesLn(
        hdrId: 0,
        prod: '=literal',
        hsn: '0012',
        qty: 1,
        rate: 100,
        amt: 100,
        sgstR: 9,
        sgstA: 9,
        cgstR: 9,
        cgstA: 9,
        total: 118,
      );
      final first = await sync.save(h, [line]);
      await expectLater(sync.connect(url, 'b' * 64), throwsA(isA<SyncError>()));
      expect(await sync.endpoint(), isNull);
      await sync.connect(url, key);
      expect(await sync.endpoint(), url);
      final cfg = (await db.query('sheets_config')).single;
      Future<Json> pull() async => client.send(
        (await db.query('sheets_config')).single,
        {'action': 'pull'},
      );
      final remote = (await pull())['invoices'].single as Json;
      expect(remote['header']['b_det'], h.bDet);
      expect(remote['items'][0]['taxable'], 100);
      expect(remote['items'][0]['prod'], '=literal');
      expect(remote['items'][0]['hsn'], '0012');
      await expectLater(
        sync.save(h.copyWith(invNo: '1', invDt: DateTime(2026, 9, 23)), [line]),
        throwsA(isA<SyncError>()),
      );
      expect(await AppDatabase.getAllHdr(), hasLength(1));
      final second = await sync.save(h.copyWith(invNo: '02'), [
        line,
        line.copyWith(slNo: 2),
      ]);
      await sync.save(h.copyWith(id: second, invNo: '02'), [line]);
      await sync.save(h.copyWith(invDt: DateTime(2026, 10, 1)), [line]);
      expect((await pull())['invoices'], hasLength(3));
      client.offline = true;
      await expectLater(sync.delete(first), throwsA(isA<SyncError>()));
      await expectLater(
        sync.save(h.copyWith(id: first, rName: 'Offline'), [line]),
        throwsA(isA<SyncError>()),
      );
      expect((await AppDatabase.getHdr(first))!.rName, 'Buyer');
      client.offline = false;
      // Another device edits the first invoice.
      final other = await client.send(cfg, {
        'action': 'save',
        'invoice': {
          ...remote,
          'header': {...remote['header'] as Json, 'r_name': 'Updated'},
        },
      });
      await expectLater(
        sync.save(h.copyWith(id: first), [line]),
        throwsA(isA<SyncError>()),
      );
      await expectLater(sync.delete(first), throwsA(isA<SyncError>()));
      await sync.refresh();
      expect((await AppDatabase.getHdr(first))!.rName, 'Updated');
      await client.send(cfg, {'action': 'delete', 'invoice': other});
      await sync.refresh();
      expect(await AppDatabase.getHdr(first), isNull);
      expect(await AppDatabase.getLinesForHdr(first), isEmpty);
      await sync.delete(second);
      expect((await pull())['invoices'], hasLength(1));
      await sync.disconnect();
      await sync.connect(url, key);
      expect((await pull())['invoices'], hasLength(1));
      // Simulate a fresh device connecting to the same book.
      await sync.disconnect();
      await db.delete('sales_ln');
      await db.delete('sales_hdr');
      await sync.connect(url, key);
      final restored = (await AppDatabase.getAllHdr()).single;
      expect(restored.invNo, '01');
      expect(restored.rPh, '0123');
      expect(restored.termc, 'Terms');
      expect(
        (await AppDatabase.getLinesForHdr(restored.id!)).single.total,
        118,
      );
    },
  );
}
