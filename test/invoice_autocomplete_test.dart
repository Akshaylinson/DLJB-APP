import 'dart:io';

import 'package:dljb_app/db/app_database.dart';
import 'package:dljb_app/db/invoice_history.dart';
import 'package:dljb_app/models/sales_hdr.dart';
import 'package:dljb_app/screens/invoice_form.dart';
import 'package:dljb_app/widgets/invoice_autocomplete.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  testWidgets('saved suggestions fill only selected values and stay editable', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    late Directory directory;
    await tester.runAsync(() async {
      sqfliteFfiInit();
      directory = await Directory.systemTemp.createTemp('invo-history');
      await databaseFactoryFfi.setDatabasesPath(directory.path);
      expect((await AppDatabase.db).path, startsWith(directory.path));
      await AppDatabase.insertHdr(
        SalesHdr(rName: 'Babu', rPh: '222', vehNo: 'KL08E1010'),
      );
      for (var i = 0; i < 2; i++) {
        await AppDatabase.insertHdr(
          SalesHdr(
            state: 'Kerala',
            staCd: '32',
            plSup: 'Alakoda',
            vehNo: 'KL 08-E 1010',
            traMd: 'Minidor',
            rName: 'Babu',
            rAdd: 'Aloor',
            rPh: '111',
            rGst: 'GST01',
            rStat: 'Kerala',
            rSCd: '32',
          ),
        );
      }
    });
    addTearDown(() async {
      await (await AppDatabase.db).close();
      await directory.delete(recursive: true);
    });
    Future<void> waitFor(Finder target) async {
      for (var i = 0; i < 100 && target.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(target, findsWidgets);
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(const MaterialApp(home: InvoiceForm()));
    await waitFor(find.byType(InvoiceAutocomplete));
    expect(find.byType(InvoiceAutocomplete), findsNWidgets(6));

    Finder input(InvoiceHistoryField field) => find.descendant(
      of: find.byKey(ValueKey(field)),
      matching: find.byType(TextField),
    );
    String value(Finder finder) =>
        tester.widget<TextField>(finder).controller!.text;
    Future<void> type(InvoiceHistoryField field, String prefix) async {
      final finder = input(field);
      await Scrollable.ensureVisible(tester.element(finder), alignment: 0.25);
      await tester.pumpAndSettle();
      await tester.enterText(finder, prefix);
      await tester.pump();
    }

    for (final (field, prefix, expected) in [
      (InvoiceHistoryField.state, 'ke', 'Kerala'),
      (InvoiceHistoryField.stateCode, '3', '32'),
      (InvoiceHistoryField.transport, 'MIN', 'Minidor'),
      (InvoiceHistoryField.vehicle, 'kl08 e', 'KL 08-E 1010'),
      (InvoiceHistoryField.place, 'ala', 'Alakoda'),
    ]) {
      await type(field, prefix);
      final option = find.text(expected);
      await waitFor(option);
      expect(option, findsOneWidget);
      await tester.tap(option);
      await tester.pumpAndSettle();
      expect(value(input(field)), expected);
    }
    await type(InvoiceHistoryField.place, 'Another place');
    expect(value(input(InvoiceHistoryField.place)), 'Another place');
    const receiver = InvoiceHistoryField.receiver;
    await type(receiver, 'babu');
    await waitFor(find.text('Babu'));
    expect(find.text('Babu'), findsNWidgets(2));
    final inputs = find.byType(TextField);
    expect(value(inputs.at(8)), isEmpty);
    await tester.tap(find.text('Babu').first);
    await tester.pumpAndSettle();
    List<String> details() => [
      for (var i = 7; i < 13; i++) value(inputs.at(i)),
    ];
    expect(details(), ['Babu', 'Aloor', 'GST01', '111', 'Kerala', '32']);
    await tester.enterText(inputs.at(8), 'Edited');
    expect(value(inputs.at(8)), 'Edited');
    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpAndSettle();
    await type(receiver, 'Ba');
    await waitFor(find.text('222'));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(details(), ['Babu', '', '', '222', '', '']);
    expect(value(inputs.at(13)), isEmpty);
    await tester.enterText(inputs.at(13), 'Consignee');
    await tester.tap(find.text('Save'));
    await tester.pump();
    await waitFor(find.text('Invoice saved'));
    await tester.tap(find.text('New'));
    await tester.pump();
    await waitFor(find.byType(InvoiceAutocomplete));
    await type(InvoiceHistoryField.place, 'ano');
    await waitFor(find.text('Another place'));
  });
}
