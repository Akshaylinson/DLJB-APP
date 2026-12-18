import 'dart:io';

import 'package:dljb_app/db/app_database.dart';
import 'package:dljb_app/screens/invoice_form.dart';
import 'package:dljb_app/widgets/invoice_fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  testWidgets('invoice fields and actions remain available across layouts', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    late Directory directory;
    await tester.runAsync(() async {
      sqfliteFfiInit();
      directory = await Directory.systemTemp.createTemp('invo-form');
      await databaseFactoryFfi.setDatabasesPath(directory.path);
      expect((await AppDatabase.db).path, startsWith(directory.path));
    });
    addTearDown(() async {
      await (await AppDatabase.db).close();
      await directory.delete(recursive: true);
    });
    await tester.pumpWidget(const MaterialApp(home: InvoiceForm()));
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
    Future<void> edit(String label, String value) async {
      final field = find.descendant(
        of: find.widgetWithText(InvoiceField, label),
        matching: find.byType(TextField),
      );
      await tester.ensureVisible(field);
      await tester.enterText(field, value);
      await tester.pump();
    }

    await edit('Product / service', 'Almirah');
    await edit('Quantity', '2');
    await edit('Rate', '10000');
    await tester.ensureVisible(find.text('Add Item'));
    await tester.tap(find.text('Add Item'));
    await tester.pumpAndSettle();
    expect(find.text('Item 2'), findsOneWidget);
    final remove = find.byTooltip('Remove item').last;
    await tester.ensureVisible(remove);
    await tester.tap(remove);
    await tester.pumpAndSettle();

    for (final width in [320.0, 390.0, 760.0, 1024.0, 1440.0, 1920.0]) {
      tester.view.physicalSize = Size(width, 800);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNWidgets(31));
      expect(find.text('Almirah'), findsOneWidget);
      expect(find.text('23600.00'), findsOneWidget);
      for (final action in [
        'First',
        'Prev',
        'Next',
        'Last',
        'New',
        'Save',
        'Delete',
        'Preview',
        'Print',
      ]) {
        expect(find.text(action), findsOneWidget);
      }
      for (final field in tester.elementList(find.byType(TextField))) {
        final rect = tester.getRect(find.byWidget(field.widget));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(width));
      }
      expect(tester.takeException(), isNull);
    }
  });
}
