import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy/assistant/data/mic_test.dart';
import 'package:jabhouy/assistant/data/offline_voice.dart';
import 'package:jabhouy/assistant/ui/mic_test_page.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

void main() {
  test('every line is right when it is written as it is said', () {
    for (final line in MicTestLine.all) {
      final text = writeHeardNumbers(line.say);
      expect(line.isRight(text), isTrue, reason: '${line.say} -> $text');
    }
  });

  test('a wrong or a second amount is not right', () {
    const price = MicTestLine(MicTestKind.price, 'មួយម៉ឺនប្រាំពាន់រៀល', 15000);
    expect(price.isRight('15000 រៀល'), isTrue);
    expect(price.isRight('១៥,០០០ រៀល'), isTrue);
    expect(price.isRight('10000 5000 រៀល'), isFalse);
    expect(price.isRight('150000 រៀល'), isFalse);
    expect(price.isRight(''), isFalse);
    const owes = MicTestLine(MicTestKind.sentence, 'មួយដប 1200', 1200);
    expect(owes.isRight('1 ដប 1200'), isTrue);
    expect(owes.isRight('1 ដប 200'), isFalse);
  });

  testWidgets('says a line, scores it, and keeps what is needed to look into '
      'it', (tester) async {
    const mic = MethodChannel('jabhouy/voice');
    const models = MethodChannel('jabhouy/offline_voice');
    final calls = <String>[];
    final written = <Object?>[];
    var id = 0;
    var words = 'មួយ';
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(mic, (call) async {
        calls.add(call.method);
        if (call.method != 'start') return null;
        id = (call.arguments as Map<Object?, Object?>)['id']! as int;
        return true;
      })
      ..setMockMethodCallHandler(models, (call) async {
        final args = call.arguments as Map<Object?, Object?>;
        if (call.method == 'finish') written.add(args['model']);
        return switch (call.method) {
          'ready' || 'load' => true,
          'hear' || 'finish' => args['model'] == 'tiny' ? 'បួន' : words,
          _ => null,
        };
      });
    addTearDown(() {
      messenger
        ..setMockMethodCallHandler(mic, null)
        ..setMockMethodCallHandler(models, null);
    });
    Future<void> event(String name, Object value) =>
        messenger.handlePlatformMessage(
          mic.name,
          mic.codec.encodeMethodCall(
            MethodCall(name, {'id': id, 'value': value}),
          ),
          (_) {},
        );
    Future<void> say() async {
      await tester.tap(find.byIcon(Icons.mic_rounded));
      await tester.pump();
      await event('level', 0.5);
      await event('sound', Uint8List(6400));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.stop_rounded));
      await tester.pump();
      await tester.pump();
    }

    tester.view.physicalSize = const Size(780, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final round = MicTestRound();
    final offline = OfflineVoice.forTest();
    await offline.look();
    final rounds = {OfflineModel.kiri: round};
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MicTestPage(
          offline: offline,
          model: OfflineModel.kiri,
          rounds: rounds,
        ),
      ),
    );
    expect(find.text('1 of 30 · Numbers alone'), findsOneWidget);

    await say();
    expect(calls, ['touch', 'start', 'stop']);
    expect(find.text('2 of 30 · Numbers alone'), findsOneWidget);
    expect(find.text('Numbers alone: 1 of 1'), findsOneWidget);
    final first = round.results.single;
    expect(first.tried.raw, 'មួយ');
    expect(first.tried.sound, hasLength(6400));
    expect(first.tried.hears, isNotNull);
    expect(first.tried.stopped, isNotNull);

    // The second line is heard as something else; then said again.
    words = 'ប្រាំ';
    await tester.tap(find.text('I talk fast'));
    await say();
    expect(find.text('Numbers alone: 1 of 2'), findsOneWidget);
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    await tester.tap(find.text('Again').first);
    await tester.pump();
    expect(find.text('2 of 30 · Numbers alone'), findsOneWidget);
    words = 'បី';
    await say();
    expect(find.text('Numbers alone: 2 of 2'), findsOneWidget);
    expect(find.text('3 of 30 · Numbers alone'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pump();
    expect(find.text('4 of 30 · Numbers alone'), findsOneWidget);

    // Thrown away: no try, and the same line again.
    await tester.tap(find.byIcon(Icons.mic_rounded));
    await tester.pump();
    await event('sound', Uint8List(6400));
    await tester.pump();
    await tester.tap(find.byTooltip('Cancel'));
    await tester.pump();
    expect(round.results, hasLength(3));
    expect(find.text('4 of 30 · Numbers alone'), findsOneWidget);

    // The voice is only in it when asked for.
    expect(
      round.report(model: 'Kiri', sound: false),
      isNot(contains('"sound"')),
    );
    final last = round.report(model: 'Kiri', sound: true).split('\n').last;
    final shared = jsonDecode(last) as Map<String, Object?>;
    expect(shared['fast'], isTrue);
    expect(base64Decode(shared['sound']! as String), hasLength(6400));

    // The same recordings, written by the other model.
    written.clear();
    await tester.tap(find.text('Same recordings with TinyASR'));
    await tester.pump();
    await tester.pump();
    expect(written, ['tiny', 'tiny', 'tiny']);
    final other = rounds[OfflineModel.tiny]!;
    expect(other.results.map((r) => r.text), everyElement('4'));
    expect(other.results.last.tried.sound, hasLength(6400));
    expect(round.results, hasLength(3), reason: 'its own round stays');
    expect(find.text('Numbers alone: 0 of 2'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Kiri'));
    await tester.pump();
    expect(find.text('Numbers alone: 2 of 2'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
  });
}
