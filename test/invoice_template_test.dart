import 'package:dljb_app/utils/invoice_template.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'each print asks for a template and dismissal returns no choice',
    (tester) async {
      final choices = <InvoiceTemplate?>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  choices.add(await choosePrintTemplate(context));
                },
                child: const Text('Print'),
              ),
            ),
          ),
        ),
      );

      for (final action in ['Classic', 'Modern', 'Cancel', 'Dismiss']) {
        await tester.tap(find.text('Print'));
        await tester.pumpAndSettle();
        expect(find.text('Classic'), findsOneWidget);
        expect(find.text('Modern'), findsOneWidget);
        if (action == 'Dismiss') {
          await tester.tapAt(const Offset(5, 5));
        } else {
          await tester.tap(find.text(action));
        }
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
      }

      expect(choices, [
        InvoiceTemplate.classic,
        InvoiceTemplate.modern,
        null,
        null,
      ]);
    },
  );
}
