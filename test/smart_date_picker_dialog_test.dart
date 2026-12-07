import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:untitled4/widgets/smart_date_picker_dialog.dart';

void main() {
  Future<DateTime?> openPicker(
    WidgetTester tester, {
    required DateTime initialDate,
    DateTime? firstDate,
    DateTime? lastDate,
    String? helpText,
  }) async {
    DateTime? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await showSmartDatePicker(
                    context: context,
                    initialDate: initialDate,
                    firstDate: firstDate ?? DateTime(2000),
                    lastDate: lastDate ?? DateTime(2100),
                    helpText: helpText,
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('allows changing only day, only month, or only year',
      (tester) async {
    DateTime? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  picked = await showSmartDatePicker(
                    context: context,
                    initialDate: DateTime(2026, 12, 7),
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

    // 1. Change ONLY Day: 07 -> 15
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(3));

    await tester.enterText(fields.at(0), '15');
    await tester.pump();
    await tester.tap(find.text('موافق'));
    await tester.pumpAndSettle();
    expect(picked, DateTime(2026, 12, 15));

    // 2. Change ONLY Month (single digit): 12 -> 3
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(1), '3');
    await tester.pump();
    await tester.tap(find.text('موافق'));
    await tester.pumpAndSettle();
    expect(picked, DateTime(2026, 3, 7));

    // 3. Change ONLY Year: 2026 -> 2024
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(2), '2024');
    await tester.pump();
    await tester.tap(find.text('موافق'));
    await tester.pumpAndSettle();
    expect(picked, DateTime(2024, 12, 7));
  });

  testWidgets('normalizes Arabic-Indic digits and clamps month day overflow',
      (tester) async {
    DateTime? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  picked = await showSmartDatePicker(
                    context: context,
                    initialDate: DateTime(2026, 1, 31),
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextField);
    // Enter Arabic-Indic digits "٠٢" in month -> day 31 must auto-clamp to 28
    await tester.enterText(fields.at(1), '٠٢');
    await tester.pump();

    expect(find.textContaining('28'), findsWidgets);

    await tester.tap(find.text('موافق'));
    await tester.pumpAndSettle();
    expect(picked, DateTime(2026, 2, 28));
  });

  testWidgets('rejects invalid day and clamps out-of-range initialDate safely',
      (tester) async {
    await openPicker(
      tester,
      initialDate: DateTime(1995, 5, 10),
      firstDate: DateTime(2000, 1, 1),
      lastDate: DateTime(2100, 12, 31),
    );

    // Clamped safely to 2000-01-01 without crashing
    expect(find.text('2000-01-01'), findsOneWidget);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), '35');
    await tester.pump();
    expect(find.textContaining('اليوم يجب أن يكون بين 1 و 31'), findsOneWidget);

    // Confirm button is disabled while invalid
    final confirmButton = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'موافق'),
    );
    expect(confirmButton.onPressed, isNull);
  });

  testWidgets('blocks entering month outside 1..12 such as 13 or 00',
      (tester) async {
    await openPicker(
      tester,
      initialDate: DateTime(2026, 6, 7),
      firstDate: DateTime(2000, 1, 1),
      lastDate: DateTime(2100, 12, 31),
    );

    final monthField = find.byType(TextField).at(1);
    TextField getMonthWidget() => tester.widget<TextField>(monthField);

    // Entering 1 is allowed
    await tester.enterText(monthField, '1');
    await tester.pump();
    expect(getMonthWidget().controller!.text, '1');

    // Trying to enter 13 is blocked and stays at 1
    await tester.enterText(monthField, '13');
    await tester.pump();
    expect(getMonthWidget().controller!.text, '1');

    // Trying Arabic-Indic ١٣ is also blocked
    await tester.enterText(monthField, '١٣');
    await tester.pump();
    expect(getMonthWidget().controller!.text, '1');

    // Entering 12 is allowed
    await tester.enterText(monthField, '12');
    await tester.pump();
    expect(getMonthWidget().controller!.text, '12');

    // Entering 0 as prefix is allowed, but 00 is blocked
    await tester.enterText(monthField, '0');
    await tester.pump();
    expect(getMonthWidget().controller!.text, '0');

    await tester.enterText(monthField, '00');
    await tester.pump();
    expect(getMonthWidget().controller!.text, '0');

    // Entering 05 is allowed
    await tester.enterText(monthField, '05');
    await tester.pump();
    expect(getMonthWidget().controller!.text, '05');
  });
}

