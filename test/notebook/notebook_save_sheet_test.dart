import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy/notebook/notebook.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

void main() {
  // 10:00 on 11 Dec: a later time today must not be pickable.
  final now = DateTime(2026, 12, 11, 10);

  Future<List<NotebookDraft?>> open(WidgetTester tester) async {
    final results = <NotebookDraft?>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => results.add(
                await showNotebookSaveSheet(context, text: 'rice', now: now),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return results;
  }

  CupertinoDatePicker wheel(WidgetTester tester) =>
      tester.widget<CupertinoDatePicker>(find.byType(CupertinoDatePicker));

  Future<void> openWheel(WidgetTester tester, {int? day}) async {
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    if (day != null) {
      await tester.tap(find.text('$day'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
  }

  testWidgets('today: the wheel stops at now', (tester) async {
    await open(tester);
    await openWheel(tester);
    expect(wheel(tester).maximumDate, now);
    expect(wheel(tester).initialDateTime, now);
  });

  testWidgets('an earlier day: any time of day', (tester) async {
    final results = await open(tester);
    await openWheel(tester, day: 9);
    expect(wheel(tester).maximumDate, isNull);
    expect(wheel(tester).initialDateTime, DateTime(2026, 12, 9, 10));

    // Scroll the hour wheel up to a later hour, then save the note.
    await tester.drag(
      find.text('10').hitTestable().first,
      const Offset(0, -64),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final at = results.single!.writtenAt;
    expect(DateUtils.isSameDay(at, DateTime(2026, 12, 9)), isTrue);
    expect(at.hour, greaterThan(10));
  });

  testWidgets('today: scrolling past now springs back', (tester) async {
    final results = await open(tester);
    await openWheel(tester);
    await tester.drag(
      find.text('10').hitTestable().first,
      const Offset(0, -64),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(results.single!.writtenAt.isAfter(now), isFalse);
  });
}
