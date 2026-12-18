import 'dart:io';

import 'package:dljb_app/db/app_database.dart';
import 'package:dljb_app/db/settings_db.dart';
import 'package:dljb_app/screens/settings_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  testWidgets('settings keep all fields and edits across screen sizes', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late Directory directory;
    const strings = {
      SettingsDb.keyCoName: 'Test company',
      SettingsDb.keyCoAdd: 'Office\nBuilding',
      SettingsDb.keyCoPhone: '1234567890',
      SettingsDb.keyCoGst: '32AAAAA0000A1Z5',
      SettingsDb.keyCoState: 'Kerala',
      SettingsDb.keyCoStCd: '32',
      SettingsDb.keyBankDet: 'Bank\nAccount',
      SettingsDb.keyTermsc: 'Terms',
    };
    const rates = {
      SettingsDb.keyCgstR: 8.5,
      SettingsDb.keySgstR: 7.0,
      SettingsDb.keyIgstR: 15.5,
      SettingsDb.keyCessR: 1.0,
    };
    await tester.runAsync(() async {
      sqfliteFfiInit();
      directory = await Directory.systemTemp.createTemp('invo-settings');
      await databaseFactoryFfi.setDatabasesPath(directory.path);
      expect((await AppDatabase.db).path, startsWith(directory.path));
      for (final entry in strings.entries) {
        await AppDatabase.saveSetting(entry.key, entry.value);
      }
      for (final entry in rates.entries) {
        await AppDatabase.saveRate(entry.key, entry.value);
      }
    });
    addTearDown(() async {
      await (await AppDatabase.db).close();
      await directory.delete(recursive: true);
    });

    Future<void> waitForDatabase() async {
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

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pump();
    await waitForDatabase();
    await tester.pumpAndSettle();
    for (final value in [...strings.values, ...rates.values]) {
      expect(find.text('$value'), findsOneWidget);
    }
    await tester.enterText(find.byType(TextField).first, 'New company');
    for (final width in [1440.0, 1024.0, 768.0, 390.0, 320.0]) {
      tester.view.physicalSize = Size(width, 800);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNWidgets(12));
      expect(find.text('New company'), findsOneWidget);
      expect(find.text(width < 600 ? 'Save' : 'Save changes'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    await tester.ensureVisible(find.text('Terms'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await waitForDatabase();
    expect(find.text('Settings saved'), findsOneWidget);
    await tester.runAsync(() async {
      expect(await AppDatabase.getDefaultStrings(), {
        ...strings,
        SettingsDb.keyCoName: 'New company',
      });
      expect(await AppDatabase.getDefaultRates(), rates);
    });
  });
}
