import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

String press(List<String> keys) => keys.fold('', pressCalcKey);

void main() {
  group('evaluateCalc', () {
    test('× and ÷ before + and −', () {
      expect(evaluateCalc('60000×2+3200'), 123200);
      expect(evaluateCalc('100−20÷4'), 95);
      expect(evaluateCalc('2+3×4−1'), 13);
    });

    test('decimals, commas and a leading minus', () {
      expect(evaluateCalc('0.1+0.2'), 0.3);
      expect(evaluateCalc('1,500×2'), 3000);
      expect(evaluateCalc('−500+2000'), 1500);
      expect(evaluateCalc('2.5×4'), 10);
    });

    test('not finished or impossible: null', () {
      expect(evaluateCalc(''), isNull);
      expect(evaluateCalc('5+'), isNull);
      expect(evaluateCalc('−'), isNull);
      expect(evaluateCalc('5÷0'), isNull);
      expect(evaluateCalc('5+×2'), isNull);
    });
  });

  test('formatCalc groups thousands and keeps at most 2 decimals', () {
    expect(formatCalc(123200), '123,200');
    expect(formatCalc(2.5), '2.5');
    expect(formatCalc(1234.567), '1,234.57');
    expect(formatCalc(-1500), '-1,500');
    expect(formatCalc(0), '0');
  });

  test('groupCalcDigits puts commas in every number', () {
    expect(groupCalcDigits('60000×2+3200.5'), '60,000×2+3,200.5');
  });

  group('pressCalcKey', () {
    test('digits, 000 and the dot', () {
      expect(press(['6', '000']), '6000');
      expect(press(['000']), '', reason: '000 needs a digit first');
      expect(press(['0', '5']), '5', reason: 'not 05');
      expect(press(['.', '5']), '0.5');
      expect(press(['1', '.', '.', '5']), '1.5');
    });

    test('a second operator replaces the first', () {
      expect(press(['5', '+', '×', '2']), '5×2');
      expect(press(['+']), '', reason: 'no leading +');
      expect(press(['−', '5']), '−5');
      expect(press(['5', '.', '+']), '5+');
    });

    test('⌫ removes one, C clears', () {
      expect(press(['1', '2', '⌫']), '1');
      expect(press(['1', '+', '2', 'C']), '');
    });
  });

  test('calcStart turns an amount into keypad text', () {
    expect(calcStart(60000), '60000');
    expect(calcStart(2.5), '2.5');
    expect(calcStart(100), '100');
    expect(calcStart(null), '');
    expect(calcStart(0), '');
  });

  group('CalculatorSheet', () {
    late CalcResult? result;

    Future<void> open(WidgetTester tester, {double? initial}) async {
      result = null;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  result = await showCalculatorSheet(context, initial: initial),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    Future<void> tapKeys(WidgetTester tester, List<String> keys) async {
      for (final key in keys) {
        await tester.tap(find.text(key).last);
        await tester.pump();
      }
    }

    String shown(WidgetTester tester, String key) =>
        tester.widget<Text>(find.byKey(ValueKey(key))).data!;

    testWidgets('the answer updates as keys are pressed; Use returns it', (
      tester,
    ) async {
      await open(tester);
      final use = find.widgetWithText(FilledButton, 'Use this number');
      expect(tester.widget<FilledButton>(use).onPressed, isNull);

      await tapKeys(tester, ['6', '000', '×', '2', '+', '3', '2', '0', '0']);
      expect(shown(tester, 'calc-expression'), '6,000×2+3,200');
      expect(shown(tester, 'calc-result'), '= 15,200');

      await tester.tap(use);
      await tester.pumpAndSettle();
      expect(result?.value, 15200);
      expect(result?.expression, '6,000×2+3,200');
    });

    testWidgets('ending in an operator: no answer, Use is off', (tester) async {
      await open(tester);
      await tapKeys(tester, ['5', '+']);
      expect(shown(tester, 'calc-result').trim(), isEmpty);
      final use = find.widgetWithText(FilledButton, 'Use this number');
      expect(tester.widget<FilledButton>(use).onPressed, isNull);
    });

    testWidgets('starts from the amount already typed', (tester) async {
      await open(tester, initial: 60000);
      expect(shown(tester, 'calc-expression'), '60,000');
      await tapKeys(tester, ['+', '5', '000']);
      expect(shown(tester, 'calc-result'), '= 65,000');
    });

    testWidgets('closing without Use returns nothing', (tester) async {
      await open(tester);
      await tapKeys(tester, ['7']);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(result, isNull);
    });

    testWidgets('fits a small phone', (tester) async {
      tester.view.physicalSize = const Size(360, 640) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await open(tester);
      expect(tester.takeException(), isNull);
    });
  });
}
