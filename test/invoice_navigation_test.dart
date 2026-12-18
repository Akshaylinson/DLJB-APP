import 'dart:io';

import 'package:dljb_app/db/app_database.dart';
import 'package:dljb_app/models/sales_hdr.dart';
import 'package:dljb_app/models/sales_ln.dart';
import 'package:dljb_app/screens/invoice_form.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  testWidgets('invoice navigation and saves follow creation order', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1920, 1080);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late int middle;
    late Directory directory;
    await tester.runAsync(() async {
      sqfliteFfiInit();
      directory = await Directory.systemTemp.createTemp('invo-navigation');
      await databaseFactoryFfi.setDatabasesPath(directory.path);
      expect((await AppDatabase.db).path, startsWith(directory.path));
      await AppDatabase.insertHdr(
        SalesHdr(
          rName: 'Buyer',
          sName: 'Recipient',
          invNo: 'Z',
          invDt: DateTime(2026, 3),
        ),
      );
      middle = await AppDatabase.insertHdr(
        SalesHdr(
          rName: 'Buyer',
          sName: 'Recipient',
          invNo: 'A',
          taxAt: 1250,
          invDt: DateTime(2026, 2),
        ),
      );
      await AppDatabase.insertHdr(
        SalesHdr(
          rName: 'Buyer',
          sName: 'Recipient',
          invNo: 'M',
          invDt: DateTime(2026, 1),
        ),
      );
      await AppDatabase.insertLn(
        SalesLn(hdrId: middle, prod: 'Table', total: 1250),
      );
    });
    addTearDown(() async {
      await (await AppDatabase.db).close();
      await directory.delete(recursive: true);
    });

    Future<void> waitForForm() async {
      await tester.pump();
      for (
        var i = 0;
        i < 100 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(find.byType(CircularProgressIndicator), findsNothing);
    }

    Future<void> check(String button, String number, String position) async {
      await tester.tap(find.text(button));
      await waitForForm();
      expect(find.text('Required'), findsNothing);
      expect(find.text(number), findsOneWidget);
      expect(find.text(position), findsOneWidget);
    }

    await tester.pumpWidget(MaterialApp(home: InvoiceForm(hdrId: middle)));
    await waitForForm();
    expect(find.text('2 of 3 records'), findsOneWidget);
    await check('First', 'Z', '1 of 3 records');
    await check('Prev', 'Z', '1 of 3 records');
    await check('Next', 'A', '2 of 3 records');
    await check('Last', 'M', '3 of 3 records');
    await check('Next', 'M', '3 of 3 records');
    await check('Prev', 'A', '2 of 3 records');
    await check('First', 'Z', '1 of 3 records');
    await tester.enterText(find.byType(TextFormField).first, 'Edited');
    await check('Save', 'Edited', '1 of 3 records');
    await check('Next', 'A', '2 of 3 records');
    await check('Prev', 'Edited', '1 of 3 records');
    await tester.tap(find.text('New'));
    await waitForForm();
    expect(find.text('New Record'), findsOneWidget);
    expect(find.text('01'), findsOneWidget);
    expect(
      find.text(DateFormat('dd-MM-yyyy').format(DateTime.now())),
      findsNWidgets(2),
    );
    await tester.enterText(find.byType(TextFormField).at(7), 'Buyer');
    await tester.enterText(find.byType(TextFormField).at(13), 'Recipient');
    await tester.enterText(find.byType(TextFormField).first, 'Newest');
    await check('Save', 'Newest', '4 of 4 records');
    await check('Prev', 'M', '3 of 4 records');
    await check('Last', 'Newest', '4 of 4 records');

    Future<void> openDelete(String number) async {
      await tester.tap(find.text('Delete'));
      for (
        var i = 0;
        i < 100 && find.byType(AlertDialog).evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text('Delete invoice $number?'), findsOneWidget);
    }

    Future<void> confirmDelete(String number) async {
      await openDelete(number);
      await tester.tap(find.text('Delete invoice'));
      await waitForForm();
      await tester.pumpAndSettle();
    }

    await check('Prev', 'M', '3 of 4 records');
    await check('Prev', 'A', '2 of 4 records');
    await tester.enterText(find.byType(TextFormField).first, 'Unsaved');
    await openDelete('A');
    expect(find.text('Invoice date: 01-02-2026'), findsOneWidget);
    expect(find.text('Billed to: Buyer'), findsOneWidget);
    expect(find.text('Total: ₹1,250.00'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Unsaved'), findsOneWidget);
    await tester.runAsync(() async {
      expect((await AppDatabase.getHdr(middle))?.invNo, 'A');
      expect(await AppDatabase.getLinesForHdr(middle), hasLength(1));
    });

    await confirmDelete('A');
    expect(find.text('M'), findsOneWidget);
    expect(find.text('2 of 3 records'), findsOneWidget);
    await tester.runAsync(() async {
      expect(await AppDatabase.getHdr(middle), isNull);
      expect(await AppDatabase.getLinesForHdr(middle), isEmpty);
    });
    await check('Last', 'Newest', '3 of 3 records');
    await confirmDelete('Newest');
    expect(find.text('M'), findsOneWidget);
    await confirmDelete('M');
    await confirmDelete('Edited');
    expect(find.text('New Record'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });
}
