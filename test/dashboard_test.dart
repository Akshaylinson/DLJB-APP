import 'dart:io';

import 'package:dljb_app/db/app_database.dart';
import 'package:dljb_app/db/settings_db.dart';
import 'package:dljb_app/models/sales_hdr.dart';
import 'package:dljb_app/screens/invoice_list.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  testWidgets('dashboard adapts to phone, tablet and desktop widths', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late Directory directory;
    await tester.runAsync(() async {
      sqfliteFfiInit();
      directory = await Directory.systemTemp.createTemp('invo-dashboard');
      await databaseFactoryFfi.setDatabasesPath(directory.path);
      expect((await AppDatabase.db).path, startsWith(directory.path));
      await AppDatabase.saveSetting(
        SettingsDb.keyCoName,
        'Long Company Name for Dashboard Testing',
      );
      await AppDatabase.insertHdr(
        SalesHdr(
          invNo: '01',
          rName: 'Customer with a long name',
          invDt: DateTime(2026, 10, 21),
          taxAt: 12345678.9,
        ),
      );
    });
    addTearDown(() async {
      await (await AppDatabase.db).close();
      await directory.delete(recursive: true);
    });

    await tester.pumpWidget(const MaterialApp(home: InvoiceListScreen()));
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
    for (final width in [320.0, 390.0, 768.0, 1024.0, 1440.0]) {
      tester.view.physicalSize = Size(width, 844);
      await tester.pumpAndSettle();
      expect(find.text('Invoice dashboard'), findsOneWidget);
      expect(find.byTooltip('Settings'), findsOneWidget);
      expect(find.text('New Invoice'), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -750));
      await tester.pumpAndSettle();
      expect(find.text('October 2026'), findsOneWidget);
      expect(find.byTooltip('Delete invoice'), findsOneWidget);
      expect(
        find.text('Receiver'),
        width >= 768 ? findsOneWidget : findsNothing,
      );
      tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position
          .jumpTo(0);
      await tester.pumpAndSettle();
    }
  });
}
