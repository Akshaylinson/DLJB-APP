import 'dart:io';

import 'package:dljb_app/db/app_database.dart';
import 'package:dljb_app/models/sales_hdr.dart';
import 'package:dljb_app/screens/invoice_form.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() async {
    sqfliteFfiInit();
    final directory = await Directory.systemTemp.createTemp('invo-number');
    await databaseFactoryFfi.setDatabasesPath(directory.path);
    expect((await AppDatabase.db).path, startsWith(directory.path));
    addTearDown(() async {
      await (await AppDatabase.db).close();
      await directory.delete(recursive: true);
    });
  });

  test(
    'monthly numbering handles skipped months, years and manual numbers',
    () async {
      final september = DateTime(2026, 9, 24);
      final december = DateTime(2026, 12, 18);
      expect(await AppDatabase.nextInvoiceNumber(september), '01');
      await AppDatabase.insertHdr(SalesHdr(invNo: '09', invDt: september));
      expect(await AppDatabase.nextInvoiceNumber(DateTime(2026, 9, 30)), '10');
      expect(await AppDatabase.nextInvoiceNumber(december), '01');
      expect(await AppDatabase.nextInvoiceNumber(DateTime(2027, 9)), '01');
      await AppDatabase.insertHdr(SalesHdr(invNo: '08', invDt: september));
      await AppDatabase.insertHdr(SalesHdr(invNo: 'Manual', invDt: september));
      expect(await AppDatabase.nextInvoiceNumber(september), '10');
      await AppDatabase.insertHdr(SalesHdr(invNo: '01', invDt: december));
      expect(await AppDatabase.nextInvoiceNumber(december), '02');
      await (await AppDatabase.db).delete('sales_hdr');
    },
  );

  testWidgets('new form suggests a number and preserves manual edits', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final today = DateTime.now();
    final date = DateFormat('dd-MM-yyyy').format(today);
    await tester.runAsync(
      () => AppDatabase.insertHdr(SalesHdr(invNo: '09', invDt: today)),
    );
    await tester.pumpWidget(const MaterialApp(home: InvoiceForm()));
    Future<void> waitFor(String text) async {
      for (var i = 0; i < 100 && find.text(text).evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(find.text(text), findsOneWidget);
    }

    await waitFor('10');
    expect(find.text(date), findsNWidgets(2));

    Future<void> changeMonth(String currentDate, String direction) async {
      await tester.tap(find.text(currentDate).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(direction));
      await tester.pumpAndSettle();
      await tester.tap(find.text('15').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }

    await changeMonth(date, 'Previous month');
    await waitFor('01');
    expect(find.text(date), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Custom');
    final previous = DateTime(today.year, today.month - 1, 15);
    await changeMonth(DateFormat('dd-MM-yyyy').format(previous), 'Next month');
    expect(find.text('Custom'), findsOneWidget);
  });
}
