import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy/assistant/data/mic_test.dart';
import 'package:jabhouy/assistant/data/offline_voice.dart';
import 'package:jabhouy/assistant/ui/mic_test_page.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

void main() {
  test('each line, written as said, is right; with a wrong amount not', () {
    for (final line in MicTestLine.all) {
      final text = writeHeardNumbers(line.say);
      expect(line.isRight(text), isTrue, reason: '${line.say} -> $text');
      expect(line.letters(text), 1);
      expect(line.isRight(''), isFalse);
      if (line.amounts.isNotEmpty) {
        final wrong = text.replaceAll('${line.amounts.first}', '7');
        expect(line.isRight(wrong), isFalse, reason: wrong);
      }
    }
  });

  testWidgets('says a line, scores it, and keeps what is needed to look into '
      'it', (tester) async {
    const mic = MethodChannel('jabhouy/voice');
    const models = MethodChannel('jabhouy/offline_voice');
    final calls = <String>[];
    final written = <Object?>[];
    var id = 0;
    var words = 'ពូសំជំពាក់ មួយម៉ឺនប្រាំពាន់រៀល';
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
    expect(find.text('1 of 24 · Who owes'), findsOneWidget);

    await say();
    expect(calls, ['touch', 'start', 'stop']);
    expect(find.text('2 of 24 · Who owes'), findsOneWidget);
    expect(find.text('Who owes: 1 of 1'), findsOneWidget);
    final first = round.results.single;
    expect(first.tried.raw, 'ពូសំជំពាក់ មួយម៉ឺនប្រាំពាន់រៀល');
    expect(find.text('Letters right: 100%'), findsOneWidget);
    expect(first.tried.sound, hasLength(6400));
    expect(first.tried.hears, isNotNull);
    expect(first.tried.stopped, isNotNull);

    // The second line is heard as something else; then said again.
    words = 'មីងហេងសងលុយ ប្រាំរៀល';
    await tester.tap(find.text('I talk fast'));
    await say();
    expect(find.text('Who owes: 1 of 2'), findsOneWidget);
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    await tester.tap(find.text('Again').first);
    await tester.pump();
    expect(find.text('2 of 24 · Who owes'), findsOneWidget);
    words = 'មីងហេងសងលុយ ១ ម៉ឺន ពីរពាន់';
    await say();
    expect(find.text('Who owes: 2 of 2'), findsOneWidget);
    expect(find.text('3 of 24 · Who owes'), findsOneWidget);
    await tester.tap(find.text('Skip'));
    await tester.pump();
    expect(find.text('4 of 24 · Who owes'), findsOneWidget);

    // Thrown away: no try, and the same line again.
    await tester.tap(find.byIcon(Icons.mic_rounded));
    await tester.pump();
    await event('sound', Uint8List(6400));
    await tester.pump();
    await tester.tap(find.byTooltip('Cancel'));
    await tester.pump();
    expect(round.results, hasLength(3));
    expect(find.text('4 of 24 · Who owes'), findsOneWidget);

    // The voice is only in it when asked for.
    expect(round.report(model: 'Kiri'), isNot(contains('.wav')));
    final files = ZipDecoder().decodeBytes(round.zip(model: 'Kiri'));
    expect(files.files.map((f) => f.name), [
      'results.txt',
      '01.wav',
      '02.wav',
      '02-2.wav',
    ]);
    final wav = files.findFile('02-2.wav')!.content;
    expect(wav, hasLength(44 + 6400));
    expect(ascii.decode(wav.sublist(0, 4)), 'RIFF');
    final last = utf8
        .decode(files.findFile('results.txt')!.content)
        .split('\n')
        .last;
    final shared = jsonDecode(last) as Map<String, Object?>;
    expect(shared['fast'], isTrue);
    expect(shared['file'], '02-2.wav');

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
    expect(find.text('Who owes: 0 of 2'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Kiri'));
    await tester.pump();
    expect(find.text('Who owes: 2 of 2'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
  });
}
