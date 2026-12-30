import 'dart:convert';
import 'dart:typed_data';

import 'package:jabhouy/assistant/data/voice_input.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

/// What a line of the mic test is about; the score is split by it.
enum MicTestKind {
  number('Numbers alone'),
  price('Prices'),
  sentence('Sentences');

  const MicTestKind(this.label);

  final String label;
}

/// Something to say, and the amount that must come out of it.
class MicTestLine {
  const MicTestLine(this.kind, this.say, this.amount);

  final MicTestKind kind;
  final String say;
  final int amount;

  /// Whether [text] has the amount. Alone or as a price nothing else may be
  /// in it; a sentence may have other numbers (`មួយគីឡូ`).
  bool isRight(String text) {
    if (_plain(text) == _plain(say)) return true;
    final found = _numbersIn(text);
    return kind == MicTestKind.sentence
        ? found.contains(amount)
        : found.length == 1 && found.single == amount;
  }

  static String _plain(String text) =>
      text.replaceAll(RegExp(r'[\s\u200b]'), '');

  static List<num> _numbersIn(String text) {
    final latin = text.replaceAllMapped(
      RegExp('[០-៩]'),
      (m) => '${m[0]!.codeUnitAt(0) - '០'.codeUnitAt(0)}',
    );
    return [
      for (final m in RegExp(
        r'\d{1,3}(?:,\d{3})+(?!\d)|\d+(?:\.\d+)?',
      ).allMatches(latin))
        num.parse(m[0]!.replaceAll(',', '')),
    ];
  }

  // Khmer drafted by Claude, still to be checked by the owner; the sentences
  // are from the voice test list.
  static const all = [
    MicTestLine(MicTestKind.number, 'មួយ', 1),
    MicTestLine(MicTestKind.number, 'បី', 3),
    MicTestLine(MicTestKind.number, 'បួន', 4),
    MicTestLine(MicTestKind.number, 'ដប់', 10),
    MicTestLine(MicTestKind.number, 'ម្ភៃ', 20),
    MicTestLine(MicTestKind.number, 'ម្ភៃពីរ', 22),
    MicTestLine(MicTestKind.number, 'ម្ភៃប្រាំពីរ', 27),
    MicTestLine(MicTestKind.number, 'សែសិបប្រាំបី', 48),
    MicTestLine(MicTestKind.number, 'ចិតសិបប្រាំ', 75),
    MicTestLine(MicTestKind.number, 'កៅសិបប្រាំ', 95),
    MicTestLine(MicTestKind.price, 'ប្រាំរយរៀល', 500),
    MicTestLine(MicTestKind.price, 'មួយពាន់ប្រាំរយរៀល', 1500),
    MicTestLine(MicTestKind.price, 'ប្រាំបីពាន់រៀល', 8000),
    MicTestLine(MicTestKind.price, 'មួយម៉ឺនរៀល', 10000),
    MicTestLine(MicTestKind.price, 'មួយម៉ឺនប្រាំពាន់រៀល', 15000),
    MicTestLine(MicTestKind.price, 'ពីរម៉ឺនប្រាំពាន់រៀល', 25000),
    MicTestLine(MicTestKind.price, 'ដប់ម៉ឺនរៀល', 100000),
    MicTestLine(MicTestKind.price, 'មួយសែនរៀល', 100000),
    MicTestLine(MicTestKind.price, 'ដប់មួយម៉ឺនរៀល', 110000),
    MicTestLine(MicTestKind.price, 'ម្ភៃម៉ឺនរៀល', 200000),
    MicTestLine(MicTestKind.price, 'ពីរសែនប្រាំម៉ឺនរៀល', 250000),
    MicTestLine(MicTestKind.price, 'បីដុល្លារ', 3),
    MicTestLine(MicTestKind.sentence, 'កត់ពូសំជំពាក់ 15000 រៀល', 15000),
    MicTestLine(MicTestKind.sentence, 'មីងហេងសង 12000 ហើយ', 12000),
    MicTestLine(MicTestKind.sentence, 'ដូរតម្លៃទឹកសុទ្ធមួយដបទៅ 1200', 1200),
    MicTestLine(MicTestKind.sentence, 'មីងហេងជំពាក់ 8000 រៀលថែមទៀត', 8000),
    MicTestLine(
      MicTestKind.sentence,
      'ដូរតម្លៃអង្ករផ្កាម្លិះមួយគីឡូទៅ 4200 រៀល',
      4200,
    ),
    MicTestLine(
      MicTestKind.sentence,
      'ដាក់តម្លៃលក់ដុំទឹកសុទ្ធមួយកេស 17500 រៀល',
      17500,
    ),
    MicTestLine(MicTestKind.sentence, 'ដូរតម្លៃពងមាន់មួយគ្រាប់ទៅ 650 រៀល', 650),
    MicTestLine(
      MicTestKind.sentence,
      'ប្ដូរតម្លៃប្រេងឆាមួយកេសទៅ 76000 រៀល',
      76000,
    ),
  ];
}

/// One time a line was said: what the model wrote, and when what happened,
/// in milliseconds from the finger's touch.
class MicTry {
  MicTry();

  /// The sound of an earlier try, for another model to write down.
  MicTry.again(Uint8List sound) {
    _sound.add(sound);
  }

  final _watch = Stopwatch()..start();
  final _sound = BytesBuilder();

  /// The model's own words, before numbers are made into digits.
  String raw = '';

  /// How often the mic was started: more than once is a retry.
  int starts = 0;
  int? tapped;
  int? hears;
  int? firstWords;
  int? stopped;
  int? done;

  int get _now => _watch.elapsedMilliseconds;

  /// 16 kHz mono in 16 bits, as the mic gave it.
  Uint8List get sound => _sound.toBytes();
  int get soundMs => _sound.length ~/ 32;
}

/// What came of a line, as shown and shared.
class MicTestResult {
  MicTestResult(this.line, this.tried, this.text, {required this.fast});

  final int line;
  final MicTry tried;

  /// What the app would have put into the field.
  final String text;
  final bool fast;

  MicTestLine get asked => MicTestLine.all[line];
  late final bool right = asked.isRight(text);

  Map<String, Object?> toJson({required bool sound}) => {
    'line': line,
    'say': asked.say,
    'amount': asked.amount,
    'right': right,
    'fast': fast,
    'text': text,
    'raw': tried.raw,
    'starts': tried.starts,
    'tapped': tried.tapped,
    'hears': tried.hears,
    'firstWords': tried.firstWords,
    'stopped': tried.stopped,
    'done': tried.done,
    'soundMs': tried.soundMs,
    if (sound) 'sound': base64Encode(tried.sound),
  };
}

/// All that was said in one round. Only in memory: gone with the app.
class MicTestRound {
  final results = <MicTestResult>[];

  /// The line to say; past the last one when the round is done.
  int at = 0;

  MicTestResult? latest(int line) =>
      results.where((r) => r.line == line).lastOrNull;

  /// Right and said, by the last time each line was said.
  (int right, int said) score(MicTestKind kind) {
    var right = 0;
    var said = 0;
    for (final (i, line) in MicTestLine.all.indexed) {
      if (line.kind != kind) continue;
      final result = latest(i);
      if (result == null) continue;
      said++;
      if (result.right) right++;
    }
    return (right, said);
  }

  /// The middle one of the times from touch until the mic heard.
  int? get hears {
    final all = [for (final r in results) ?r.tried.hears]..sort();
    return all.isEmpty ? null : all[all.length ~/ 2];
  }

  /// Everything as JSON, one try on a line.
  String report({required String model, required bool sound}) => [
    'Jabhouy mic test: $model',
    for (final kind in MicTestKind.values)
      if (score(kind) case (final right, final said))
        '${kind.label}: $right of $said',
    'Mic hears after: ${hears ?? '-'} ms',
    for (final r in results) jsonEncode(r.toJson(sound: sound)),
  ].join('\n');
}

/// The real mic, watched: the same calls go through, and are noted.
final class WatchedSpeechService
    implements EarlySpeechService, ReplaySpeechService {
  WatchedSpeechService({
    required Future<String> Function(Uint8List sound, {required bool first})
    hear,
    required Future<String> Function() finish,
    required Future<void> Function() forget,
  }) {
    _mic = LiveSpeechService(
      hear: (sound, {required first}) async {
        final tried = _try;
        tried?._sound.add(sound);
        final text = await hear(sound, first: first);
        if (text.isNotEmpty) tried?.raw = text;
        return text;
      },
      finish: () async {
        final tried = _try;
        final text = await finish();
        if (text.isNotEmpty) tried?.raw = text;
        return text;
      },
      forget: forget,
    );
  }

  late final LiveSpeechService _mic;
  MicTry? _try;

  /// The try that just ended, once.
  MicTry? take() {
    final tried = _try;
    _try = null;
    return tried;
  }

  @override
  void touch() {
    _try = MicTry();
    _mic.touch();
  }

  @override
  void untouch() {
    _try = null;
    _mic.untouch();
  }

  @override
  Future<void> play() => _mic.play();

  @override
  Future<void> quiet() => _mic.quiet();

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text) onText,
    required void Function(double level) onLevel,
    required void Function() onStopped,
    void Function()? onLanguageMissing,
    void Function()? onPhraseDone,
  }) {
    final tried = _try ??= MicTry();
    tried.starts++;
    tried.tapped ??= tried._now;
    return _mic.start(
      localeId: localeId,
      onText: (text) {
        tried.firstWords ??= tried._now;
        onText(text);
      },
      onLevel: (level) {
        tried.hears ??= tried._now;
        onLevel(level);
      },
      onStopped: onStopped,
      onLanguageMissing: onLanguageMissing,
      onPhraseDone: onPhraseDone,
    );
  }

  @override
  Future<void> stop({bool discard = false}) async {
    final tried = _try;
    tried?.stopped = tried._now;
    await _mic.stop(discard: discard);
    tried?.done = tried._now;
  }
}
