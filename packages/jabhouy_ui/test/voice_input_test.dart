import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

/// A speech engine the test talks through: [say] is the transcript of the
/// current listen, [pause] is the engine stopping on its own.
class _FakeSpeech implements SpeechService {
  _FakeSpeech({this.ok = true});

  final bool ok;

  /// The phone asks for the microphone: start answers after this.
  Completer<void>? asking;

  /// What the next starts answer, before falling back to [ok].
  final answers = <bool>[];
  final locales = <String>[];
  int stops = 0;
  late void Function(String) _onText;
  late void Function() _onStopped;
  late void Function(double) _onLevel;
  void Function()? _onMissing;
  void Function()? _onPhraseDone;

  /// The engine finished a phrase and goes on listening.
  void phraseDone() => _onPhraseDone!();

  void say(String text) => _onText(text);
  void loud(double level) => _onLevel(level);
  void pause() => _onStopped();
  void languageMissing() => _onMissing!();

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text) onText,
    required void Function(double level) onLevel,
    required void Function() onStopped,
    void Function()? onLanguageMissing,
    void Function()? onPhraseDone,
  }) async {
    locales.add(localeId);
    _onText = onText;
    _onStopped = onStopped;
    _onLevel = onLevel;
    _onMissing = onLanguageMissing;
    _onPhraseDone = onPhraseDone;
    await asking?.future;
    return answers.isEmpty ? ok : answers.removeAt(0);
  }

  @override
  Future<void> stop({bool discard = false}) async {
    stops++;
    discards.add(discard);
    if (!discard) await lastWords?.call();
  }

  final discards = <bool>[];

  /// What still happens between stop and the end.
  Future<void> Function()? lastWords;
}

/// One that kept the sound.
class _ReplaySpeech extends _FakeSpeech implements ReplaySpeechService {
  @override
  bool hasSound = true;

  final events = <String>[];
  Completer<void>? _over;

  void playedToTheEnd() => _over!.complete();

  @override
  Future<void> play() {
    events.add('play');
    return (_over = Completer()).future;
  }

  @override
  Future<void> quiet() async {
    events.add('quiet');
    if (!(_over?.isCompleted ?? true)) _over!.complete();
  }
}

/// One that listens from the finger's touch.
class _EarlySpeech extends _FakeSpeech implements EarlySpeechService {
  final events = <String>[];

  @override
  void touch() => events.add('touch');

  @override
  void untouch() => events.add('untouch');

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text) onText,
    required void Function(double level) onLevel,
    required void Function() onStopped,
    void Function()? onLanguageMissing,
    void Function()? onPhraseDone,
  }) {
    events.add('start');
    return super.start(
      localeId: localeId,
      onText: onText,
      onLevel: onLevel,
      onStopped: onStopped,
    );
  }
}

void main() {
  testWidgets('listens from the touch, and is red once it hears', (
    tester,
  ) async {
    final speech = _EarlySpeech();
    final field = TextEditingController();
    addTearDown(field.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: VoiceScope(
            service: speech,
            child: Center(
              child: MicButton(fieldLabel: 'Note', controller: field),
            ),
          ),
        ),
      ),
    );
    final finger = await tester.startGesture(
      tester.getCenter(find.byType(MicButton)),
    );
    expect(speech.events, ['touch']);
    await finger.up();
    await tester.pump();
    expect(speech.events, ['touch', 'start']);

    Color? button() =>
        (tester
                    .widget<Container>(
                      find
                          .ancestor(
                            of: find.byIcon(Icons.stop_rounded),
                            matching: find.byType(Container),
                          )
                          .first,
                    )
                    .decoration!
                as BoxDecoration)
            .color;
    final waiting = button();
    speech.loud(0.2);
    await tester.pump();
    expect(button(), isNot(waiting));
    await tester.tap(find.byIcon(Icons.stop_rounded));
    await tester.pump();
  });

  testWidgets('a panel shows the words, on more lines as they grow; the field '
      'gets them at stop', (tester) async {
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final speech = _FakeSpeech();
    final field = TextEditingController(text: 'ដារា');
    addTearDown(field.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: VoiceScope(
            service: speech,
            panel: true,
            child: Center(
              child: MicButton(fieldLabel: 'Note', controller: field),
            ),
          ),
        ),
      ),
    );
    final mic = find.byIcon(Icons.mic_none_rounded);
    await tester.tap(mic);
    await tester.pump();
    expect(find.byIcon(Icons.stop_rounded), findsOneWidget);

    speech.say('ជំពាក់');
    await tester.pump();
    final line = tester.getSize(find.text('ជំពាក់')).height;
    expect(field.text, 'ដារា', reason: 'not yet');
    final long = 'ជំពាក់ទឹកសុទ្ធ ' * 12;
    speech.say(long);
    await tester.pump();
    expect(
      tester.getSize(find.text(long.trim())).height,
      greaterThan(line * 2),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.byIcon(Icons.stop_rounded));
    await tester.pump();
    await tester.pump();
    expect(field.text, 'ដារា ${long.trim()}');
    expect(find.byIcon(Icons.stop_rounded), findsNothing);

    // ✕, and Back, drop the round and stay on the page.
    for (final drop in <Future<void> Function()>[
      () => tester.tap(find.byIcon(Icons.close_rounded)),
      () async => tester.binding.handlePopRoute(),
    ]) {
      field.text = 'ដារា';
      await tester.tap(mic);
      await tester.pump();
      speech.say('អត់ទេ');
      await tester.pump();
      await drop();
      await tester.pump();
      await tester.pump();
      expect(find.byIcon(Icons.stop_rounded), findsNothing);
      expect(field.text, 'ដារា');
      expect(find.byType(MicButton), findsOneWidget);
    }

    // Beside the panel: done, words kept.
    await tester.tap(mic);
    await tester.pump();
    speech.say('ហើយ');
    await tester.pump();
    await tester.tapAt(const Offset(20, 20));
    await tester.pump();
    await tester.pump();
    expect(field.text, 'ដារា ហើយ');
  });

  group('the bar', () {
    late _ReplaySpeech speech;
    late TextEditingController field;

    Future<void> open(
      WidgetTester tester, {
      Size size = const Size(960, 600),
      bool keepEmpty = true,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      speech = _ReplaySpeech();
      field = TextEditingController();
      addTearDown(field.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: VoiceScope(
                  service: speech,
                  khmerOnly: true,
                  panel: true,
                  keepEmpty: keepEmpty,
                  child: VoiceBarArea(
                    child: TextField(
                      controller: field,
                      decoration: InputDecoration(
                        suffixIcon: MicButton(
                          fieldLabel: 'Ask',
                          controller: field,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byIcon(Icons.mic_none_rounded));
      await tester.pump();
    }

    Rect bar(WidgetTester tester) => tester.getRect(
      find
          .ancestor(
            of: find.byIcon(Icons.close_rounded),
            matching: find.byType(Material),
          )
          // The button's own, then the bar's.
          .at(1),
    );

    for (final size in const [Size(960, 600), Size(360, 640)]) {
      testWidgets('lies on the field and grows up from it at $size', (
        tester,
      ) async {
        await open(tester, size: size);
        expect(find.textContaining('Wait'), findsOneWidget);
        speech.loud(0.8);
        await tester.pump();
        expect(find.textContaining('Wait'), findsNothing);
        final on = tester.getRect(find.byType(TextField));
        final small = bar(tester);
        expect(small.left, on.left);
        expect(small.right, on.right);
        expect(small.bottom, on.bottom);
        expect(small.height, lessThan(70));
        speech.say('ជំពាក់ទឹកសុទ្ធ ' * 40);
        await tester.pump();
        expect(bar(tester).bottom, on.bottom);
        expect(bar(tester).height, inInclusiveRange(120, 200));
        expect(tester.takeException(), isNull);
        await tester.tap(find.byIcon(Icons.stop_rounded));
        await tester.pump();
        await tester.pump();
        expect(field.text, isNotEmpty);
        expect(speech.events, isEmpty);
      });
    }

    testWidgets('hear myself: stops, plays, then the words go in', (
      tester,
    ) async {
      await open(tester);
      speech
        ..loud(0.8)
        ..say('បួន');
      await tester.pump();
      await tester.tap(find.text('Hear myself'));
      await tester.pump();
      await tester.pump();
      expect(speech.discards, [false]);
      expect(speech.events, ['play']);
      expect(field.text, isEmpty);
      expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
      speech.playedToTheEnd();
      await tester.pump();
      await tester.pump();
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
      // Again, and stopped halfway.
      await tester.tap(find.text('Hear myself'));
      await tester.pump(const Duration(milliseconds: 20));
      await tester.tap(find.text('Hear myself'));
      await tester.pump();
      await tester.pump();
      expect(speech.events, ['play', 'play', 'quiet']);
      await tester.tap(find.byIcon(Icons.check_rounded));
      await tester.pump();
      expect(field.text, '4');
      expect(find.byIcon(Icons.close_rounded), findsNothing);
    });

    testWidgets('no words: says so, plays, and listens again', (tester) async {
      await open(tester);
      speech.loud(0.8);
      await tester.pump();
      await tester.tap(find.byIcon(Icons.stop_rounded));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('No words found'), findsOneWidget);
      await tester.tap(find.byTooltip('Tap to listen again'));
      await tester.pump();
      await tester.pump();
      expect(find.byIcon(Icons.stop_rounded), findsOneWidget);
      expect(speech.locales, hasLength(2));
      // Back drops it, also while the recording is looked at.
      speech.loud(0.8);
      await tester.pump();
      await tester.tap(find.byIcon(Icons.stop_rounded));
      await tester.pump();
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byIcon(Icons.close_rounded), findsNothing);
      expect(field.text, isEmpty);
    });

    testWidgets('no words, not kept: over at stop', (tester) async {
      await open(tester, keepEmpty: false);
      speech.loud(0.8);
      await tester.pump();
      await tester.tap(find.byIcon(Icons.stop_rounded));
      await tester.pump();
      await tester.pump();
      expect(find.byIcon(Icons.close_rounded), findsNothing);
    });

    testWidgets('a quiet mic is told', (tester) async {
      await open(tester);
      speech.loud(0.1);
      await tester.pump();
      expect(find.textContaining('almost nothing'), findsNothing);
      // The session measures real time.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 3100)),
      );
      speech.loud(0.1);
      await tester.pump();
      expect(find.textContaining('almost nothing'), findsOneWidget);
      speech.loud(0.8);
      await tester.pump();
      expect(find.textContaining('almost nothing'), findsNothing);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
    });
  });

  group('DictationSession', () {
    late _FakeSpeech speech;
    late TextEditingController field;
    late List<String> changes;
    late List<DictationProblem> problems;

    DictationSession session({
      VoiceLanguage? language,
      int? maxLength,
      String text = '',
      Duration deafLimit = const Duration(seconds: 4),
    }) {
      speech = _FakeSpeech();
      field = TextEditingController(text: text);
      changes = [];
      problems = [];
      final s = DictationSession(
        service: speech,
        controller: field,
        language: language,
        maxLength: maxLength,
        onChanged: changes.add,
        onProblem: problems.add,
        restartDelay: Duration.zero,
        deafLimit: deafLimit,
      );
      addTearDown(s.dispose);
      addTearDown(field.dispose);
      return s;
    }

    test('words appear live in the field as they are said', () async {
      final s = session();
      await s.start();
      expect(s.listening, isTrue);
      expect(speech.locales, ['km-KH']);

      speech.say('ពូ');
      expect(field.text, 'ពូ');
      speech.say('ពូ បុល យក ២ កេស');
      expect(field.text, 'ពូ បុល យក 2 កេស', reason: 'Khmer digits as 0-9');
      expect(changes.last, field.text);
    });

    test('a pause locks the phrase and listens again, adding on', () async {
      final s = session();
      await s.start();
      speech
        ..say('rice')
        ..pause();
      await Future<void>.delayed(Duration.zero);
      expect(s.listening, isTrue, reason: 'keeps listening through a pause');
      expect(speech.locales, hasLength(2), reason: 'started again');
      speech.say('5kg');
      expect(field.text, 'rice 5kg');
      // The engine correcting the new phrase never touches the locked one.
      speech.say('5 kilos');
      expect(field.text, 'rice 5 kilos');
    });

    group('talking on after a pause (device test, 10 Dec)', () {
      Future<void> settle() async {
        for (var i = 0; i < 10; i++) {
          await Future<void>.delayed(Duration.zero);
        }
      }

      test('a refused restart is tried again, and words keep coming', () async {
        final s = session();
        await s.start();
        speech
          ..say('rice')
          ..answers.addAll([false, false])
          ..pause();
        await settle();
        expect(s.listening, isTrue, reason: 'no "no voice" message');
        expect(problems, isEmpty);
        expect(speech.locales, hasLength(4), reason: 'first + 2 refused + ok');
        speech.say('5kg');
        expect(field.text, 'rice 5kg');
      });

      test('an engine that stops before any sound is started again', () async {
        final s = session();
        await s.start();
        speech
          ..say('rice')
          ..pause();
        await settle();
        // The new listen dies at once (Android "busy"): not a pause.
        speech.pause();
        await settle();
        expect(s.listening, isTrue);
        expect(speech.locales, hasLength(3));
        speech.say('sugar');
        expect(field.text, 'rice sugar');
      });

      testWidgets('a started engine that hears nothing is started again', (
        tester,
      ) async {
        final s = session(deafLimit: const Duration(seconds: 2));
        await s.start();
        speech
          ..say('rice')
          ..pause();
        await tester.pump(const Duration(milliseconds: 1));
        expect(speech.locales, hasLength(2));
        // No sound, no words from the second listen.
        await tester.pump(const Duration(seconds: 3));
        expect(speech.locales, hasLength(3), reason: 'started again');
        expect(s.listening, isTrue);
        speech.loud(0.5);
        await tester.pump(const Duration(seconds: 3));
        expect(speech.locales, hasLength(3), reason: 'it hears: leave it');
        await s.stop();
      });

      test('gives up after a few refusals, keeping the words', () async {
        final s = session();
        await s.start();
        speech
          ..say('rice')
          ..answers.addAll(List.filled(10, false))
          ..pause();
        await settle();
        await Future<void>.delayed(const Duration(milliseconds: 10));
        await settle();
        expect(s.listening, isFalse);
        expect(field.text, 'rice');
        expect(problems, isEmpty, reason: 'quietly: the words are safe');
      });

      test('the first start failing still says no voice', () async {
        final s = session();
        speech.answers.add(false);
        await s.start();
        expect(s.listening, isFalse);
        expect(problems, [DictationProblem.unavailable]);
      });
    });

    group('a phrase ends but the engine goes on (device test, 10 Dec)', () {
      test('the next phrase is added, not put in place of the last', () async {
        final s = session();
        await s.start();
        speech
          ..say('មួយរៀល')
          ..phraseDone()
          // Android starts the next phrase from empty.
          ..say('ពីរ')
          ..say('ពីររៀល');
        expect(field.text, '1 រៀល 2 រៀល');
        expect(speech.locales, hasLength(1), reason: 'same listen');
      });

      test('an engine that repeats the last phrase: kept once', () async {
        final s = session();
        await s.start();
        speech
          ..say('rice')
          ..phraseDone()
          ..say('rice');
        expect(field.text, 'rice');
        speech.say('rice sugar');
        expect(field.text, 'rice sugar');
      });

      test('the same words said again as a new phrase stay', () async {
        final s = session();
        await s.start();
        speech
          ..say('ពីររៀល')
          ..phraseDone()
          ..say('ពីរ')
          ..say('ពីររៀល');
        expect(field.text, '2 រៀល 2 រៀល');
      });

      test('cancel still takes back every phrase of the round', () async {
        final s = session(text: 'note:');
        await s.start();
        speech
          ..say('one')
          ..phraseDone()
          ..say('two');
        await s.cancel();
        expect(field.text, 'note:');
      });
    });

    test('a number said across a pause still joins up', () async {
      final s = session();
      await s.start();
      speech
        ..say('ទឹក ពីរម៉ឺន')
        ..pause();
      await Future<void>.delayed(Duration.zero);
      expect(field.text, 'ទឹក 20000');
      speech.say('ប្រាំពាន់ រៀល');
      expect(field.text, 'ទឹក 25000 រៀល');
      expect(s.listening, isTrue);
    });

    test('the loudness is passed on, and drops to 0 at stop', () async {
      final s = session();
      await s.start();
      speech.loud(0.8);
      expect(s.level.value, 0.8);
      await s.stop();
      expect(s.level.value, 0);
    });

    test('stop keeps the words; cancel puts the field back', () async {
      final s = session(text: 'Bol:');
      await s.start();
      speech.say('2 cases');
      await s.stop();
      expect(s.listening, isFalse);
      expect(field.text, 'Bol: 2 cases');

      await s.start();
      speech.say('oops');
      expect(field.text, 'Bol: 2 cases oops');
      await s.cancel();
      expect(field.text, 'Bol: 2 cases', reason: 'only this round goes');
      expect(changes.last, 'Bol: 2 cases');
    });

    group('the last words after stop', () {
      test('still go in, and the time they took is told', () async {
        final s = session();
        await s.start();
        speech
          ..say('rice')
          ..lastWords = () async {
            expect(s.listening, isFalse);
            expect(s.finishing, isTrue);
            speech.say('rice bag');
          };
        await s.stop();
        expect(s.finishing, isFalse);
        expect(field.text, 'rice bag');
        speech.say('late');
        expect(field.text, 'rice bag');
      });

      test('typing meanwhile wins over them', () async {
        final s = session();
        await s.start();
        speech
          ..say('rice')
          ..lastWords = () async {
            field.text = 'typed';
            speech.say('rice bag');
          };
        await s.stop();
        expect(s.finishing, isFalse);
        expect(field.text, 'typed');
      });

      test('lost on the way: says so and keeps the field', () async {
        final s = session(text: 'note');
        await s.start();
        speech.lastWords = () async => throw Exception('off');
        await s.stop();
        expect(problems, [DictationProblem.notSent]);
        expect(field.text, 'note');
        expect(s.finishing, isFalse);
      });

      test('cancel does not wait for any', () async {
        final s = session();
        await s.start();
        await s.cancel();
        expect(speech.discards, [true]);
      });
    });

    test('words go in at the cursor', () async {
      final s = session();
      field.value = const TextEditingValue(
        text: 'Coca 1.5L',
        selection: TextSelection.collapsed(offset: 4),
      );
      await s.start();
      speech.say('cola');
      expect(field.text, 'Coca cola 1.5L');
    });

    test('typing while listening ends it and keeps both', () async {
      final s = session();
      await s.start();
      speech.say('rice');
      field.text = 'rice!';
      await Future<void>.delayed(Duration.zero);
      expect(s.listening, isFalse);
      speech.say('ignored');
      expect(field.text, 'rice!');
    });

    test('the language tag switches, keeps the words, is remembered', () async {
      final language = VoiceLanguage();
      final s = session(language: language);
      await s.start();
      speech.say('កាហ្វេ');
      await s.switchLanguage(VoiceLanguage.english);
      expect(s.listening, isTrue);
      expect(speech.locales, ['km-KH', 'en-US']);
      expect(language.value, 'en-US');
      speech.say('large');
      expect(field.text, 'កាហ្វេ large');
    });

    test('opens in the last language picked', () async {
      final s = session(language: VoiceLanguage('en-US'));
      await s.start();
      expect(speech.locales, ['en-US']);
    });

    test('stops at the field limit, keeping what fits', () async {
      final s = session(maxLength: 10);
      await s.start();
      speech.say('rice sugar salt');
      expect(field.text, 'rice sugar');
      expect(s.listening, isFalse);
    });

    test('never cuts an emoji in half at the limit', () async {
      final s = session(maxLength: 3);
      await s.start();
      speech.say('ab😀');
      expect(field.text, 'ab');
    });

    test('no engine: a problem, and nothing is listening', () async {
      final s = session();
      speech = _FakeSpeech(ok: false);
      final s2 = DictationSession(
        service: speech,
        controller: field,
        onProblem: problems.add,
      );
      addTearDown(s2.dispose);
      await s2.start();
      expect(s2.listening, isFalse);
      expect(problems, [DictationProblem.unavailable]);
      expect(s.listening, isFalse);
    });

    test('language missing: stops, keeps words, says so', () async {
      final s = session();
      await s.start();
      speech
        ..say('rice')
        ..languageMissing();
      await Future<void>.delayed(Duration.zero);
      expect(s.listening, isFalse);
      expect(field.text, 'rice');
      expect(problems, [DictationProblem.languageMissing]);
    });

    test('a new way to write numbers: the last words again, unless the field '
        'was changed since', () async {
      String asHeard(String words) => words;
      final s = session(text: 'ទឹក');
      await s.start();
      speech.say('ពីរម៉ឺន');
      // While listening it waits for the next words.
      s.numbers = asHeard;
      expect(field.text, 'ទឹក 20000');
      await s.stop();
      s.numbers = normalizeSpokenNumbers;
      expect(field.text, 'ទឹក 20000');
      s.numbers = asHeard;
      expect(field.text, 'ទឹក ពីរម៉ឺន', reason: 'only this round changes');
      expect(changes.last, field.text);

      field.text = 'ទឹក ពីរម៉ឺន រៀល';
      s.numbers = normalizeSpokenNumbers;
      expect(field.text, 'ទឹក ពីរម៉ឺន រៀល');

      // ✕: the words are gone for good.
      await s.start();
      speech.say('ប្រាំពាន់');
      await s.cancel();
      s.numbers = asHeard;
      expect(field.text, 'ទឹក ពីរម៉ឺន រៀល');
    });
  });

  group('MicButton', () {
    Future<_FakeSpeech> pump(
      WidgetTester tester, {
      required TextEditingController field,
      bool big = false,
      bool compact = false,
      bool scoped = true,
      bool still = false,
      double textScale = 1,
      Size? size,
    }) async {
      if (size != null) {
        tester.view.physicalSize = size * 3;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
      }
      final speech = _FakeSpeech();
      final mic = MicButton(
        fieldLabel: 'Name',
        controller: field,
        big: big,
        compact: compact,
      );
      final input = TextField(
        controller: field,
        decoration: InputDecoration(suffixIcon: big ? null : mic),
      );
      Widget body = Column(children: [input, if (big) mic]);
      if (scoped) {
        body = VoiceScope(
          service: speech,
          language: VoiceLanguage(),
          child: body,
        );
      }
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: still,
          ),
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            locale: const Locale('km'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: body),
          ),
        ),
      );
      return speech;
    }

    for (final big in [false, true]) {
      testWidgets('held long, it starts once (big: $big)', (tester) async {
        final field = TextEditingController();
        addTearDown(field.dispose);
        final speech = await pump(tester, field: field, big: big);
        final mic = big ? Icons.mic_rounded : Icons.mic_none_rounded;
        final finger = await tester.startGesture(
          tester.getCenter(find.byIcon(mic)),
        );
        await tester.pump(const Duration(seconds: 1));
        await finger.up();
        await tester.pump();
        expect(speech.locales, hasLength(1));
        expect(speech.stops, 0);
      });
    }

    testWidgets('the microphone question does not end it; leaving does', (
      tester,
    ) async {
      final field = TextEditingController();
      addTearDown(field.dispose);
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      void app(AppLifecycleState state) =>
          tester.binding.handleAppLifecycleStateChanged(state);
      final speech = await pump(tester, field: field);
      speech.asking = Completer();
      await tester.tap(find.byIcon(Icons.mic_none_rounded));
      await tester.pump();
      app(AppLifecycleState.inactive);
      await tester.pump();
      speech.asking!.complete();
      app(AppLifecycleState.resumed);
      await tester.pump();
      expect(speech.stops, 0);
      speech.say('អង្ករ');
      await tester.pump();
      expect(field.text, 'អង្ករ');

      app(AppLifecycleState.inactive);
      await tester.pump();
      expect(speech.stops, 1);
    });

    testWidgets('hidden without a VoiceScope', (tester) async {
      final field = TextEditingController();
      addTearDown(field.dispose);
      await pump(tester, field: field, scoped: false);
      expect(find.byIcon(Icons.mic_none_rounded), findsNothing);
    });

    testWidgets('tap: red stop, ខ្មែរ tag and ✕; words live; stop keeps', (
      tester,
    ) async {
      final field = TextEditingController(text: 'កាហ្វេ');
      addTearDown(field.dispose);
      final speech = await pump(tester, field: field);

      await tester.tap(find.byIcon(Icons.mic_none_rounded));
      await tester.pump();
      expect(find.byIcon(Icons.stop_rounded), findsOneWidget);
      expect(find.text('ខ្មែរ'), findsOneWidget);
      expect(find.byIcon(Icons.close_rounded), findsOneWidget);

      speech.say('ទឹកក្រូច');
      await tester.pump();
      expect(
        field.text,
        'កាហ្វេ ទឹកក្រូច',
        reason: 'live, after what was typed',
      );

      await tester.tap(find.byIcon(Icons.stop_rounded));
      await tester.pump();
      expect(find.byIcon(Icons.mic_none_rounded), findsOneWidget);
      expect(field.text, 'កាហ្វេ ទឹកក្រូច');
    });

    testWidgets('listening: rings ripple out from the stop, with the voice', (
      tester,
    ) async {
      final field = TextEditingController();
      addTearDown(field.dispose);
      final speech = await pump(tester, field: field);
      await tester.tap(find.byIcon(Icons.mic_none_rounded));
      await tester.pump();
      final wave = find.ancestor(
        of: find.byIcon(Icons.stop_rounded),
        matching: find.byWidgetPredicate(
          (w) =>
              w is CustomPaint && '${w.painter.runtimeType}' == '_WavePainter',
        ),
      );
      expect(wave, findsOneWidget);
      speech.loud(1);
      // It keeps moving: frames are still scheduled.
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.binding.hasScheduledFrame, isTrue);
      await tester.tap(find.byIcon(Icons.stop_rounded));
      await tester.pumpAndSettle();
      expect(wave, findsNothing);
    });

    testWidgets('"Remove animations" on: one still ring, nothing moves', (
      tester,
    ) async {
      final field = TextEditingController();
      addTearDown(field.dispose);
      await pump(tester, field: field, still: true);
      await tester.tap(find.byIcon(Icons.mic_none_rounded));
      // Settles: no endless animation.
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.stop_rounded), findsOneWidget);
    });

    testWidgets('✕ takes back this round', (tester) async {
      final field = TextEditingController(text: 'rice');
      addTearDown(field.dispose);
      final speech = await pump(tester, field: field);
      await tester.tap(find.byIcon(Icons.mic_none_rounded));
      await tester.pump();
      speech.say('oops');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      expect(field.text, 'rice');
    });

    testWidgets('the tag switches to EN', (tester) async {
      final field = TextEditingController();
      addTearDown(field.dispose);
      final speech = await pump(tester, field: field);
      await tester.tap(find.byIcon(Icons.mic_none_rounded));
      await tester.pump();
      await tester.tap(find.text('ខ្មែរ'));
      await tester.pump();
      expect(find.text('EN'), findsOneWidget);
      expect(speech.locales, ['km-KH', 'en-US']);
    });

    testWidgets('a search box shows only the stop', (tester) async {
      final field = TextEditingController();
      addTearDown(field.dispose);
      await pump(tester, field: field, compact: true);
      await tester.tap(find.byIcon(Icons.mic_none_rounded));
      await tester.pump();
      expect(find.byIcon(Icons.stop_rounded), findsOneWidget);
      expect(find.text('ខ្មែរ'), findsNothing);
      expect(find.byIcon(Icons.close_rounded), findsNothing);
    });

    testWidgets('big: a 56 px mic, then a 56 px stop', (tester) async {
      final field = TextEditingController();
      addTearDown(field.dispose);
      await pump(tester, field: field, big: true);
      Size sizeOf(IconData icon) => tester.getSize(
        find.ancestor(of: find.byIcon(icon), matching: find.byType(IconButton)),
      );
      expect(sizeOf(Icons.mic_rounded).width, greaterThanOrEqualTo(56));
      await tester.tap(find.byIcon(Icons.mic_rounded));
      await tester.pump();
      expect(sizeOf(Icons.stop_rounded).width, greaterThanOrEqualTo(56));
    });

    for (final scale in [1.3, 2.0]) {
      testWidgets('320x568, Khmer, text $scale: listening fits a field', (
        tester,
      ) async {
        final field = TextEditingController(text: 'ពូ បុល យកទឹក');
        addTearDown(field.dispose);
        await pump(
          tester,
          field: field,
          textScale: scale,
          size: const Size(320, 568),
        );
        await tester.tap(find.byIcon(Icons.mic_none_rounded));
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('VoiceLanguage', () {
    test('a saved value that is not EN falls back to Khmer', () {
      expect(VoiceLanguage().value, 'km-KH');
      expect(VoiceLanguage('en-US').value, 'en-US');
      expect(VoiceLanguage('fr-FR').value, 'km-KH');
    });
  });

  group('insertDictation', () {
    TextEditingValue at(String text, int start, [int? end]) => TextEditingValue(
      text: text,
      selection: TextSelection(baseOffset: start, extentOffset: end ?? start),
    );

    test('appends to an unfocused field with a space', () {
      final v = insertDictation(const TextEditingValue(text: 'Coca'), 'cola');
      expect(v.text, 'Coca cola');
      expect(v.selection.baseOffset, 9);
    });

    test('empty field gets the words alone', () {
      expect(insertDictation(TextEditingValue.empty, 'cola').text, 'cola');
    });

    test('inserts at the cursor, spaced from the words around it', () {
      final v = insertDictation(at('Coca 1.5L', 4), 'cola');
      expect(v.text, 'Coca cola 1.5L');
      expect(v.selection.baseOffset, 9);
    });

    test('replaces a selection; no space needed before a space', () {
      expect(
        insertDictation(at('Coca pepsi', 5, 10), 'cola').text,
        'Coca cola',
      );
      expect(insertDictation(at('ab', 1), 'X').text, 'a X b');
    });
  });
}
