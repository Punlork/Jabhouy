import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:jabhouy/assistant/data/voice_input.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

/// What a line of the mic test is about; the score is split by it.
enum MicTestKind {
  credit('Who owes'),
  price('Item prices'),
  talk('Questions and notes');

  const MicTestKind(this.label);

  final String label;
}

/// Something to say, as in the shop, and the amounts that must come out.
class MicTestLine {
  const MicTestLine(this.kind, this.say, this.amounts);

  final MicTestKind kind;

  /// Word for word, numbers too: this is what the recording says.
  final String say;

  /// Without any, the words are what counts.
  final List<int> amounts;

  /// Whether [text] has all the amounts, or most of the words of a line
  /// without one. Other numbers may be in it (`មួយគីឡូ`).
  bool isRight(String text) => amounts.isEmpty
      ? letters(text) >= 0.8
      : amounts.every(_numbersIn(text).contains);

  /// How much of [say] is in [text], letter by letter: 1 is all.
  double letters(String text) {
    final want = _plain(writeHeardNumbers(say));
    final got = _plain(text);
    // Edit distance, one row at a time.
    var row = [for (var i = 0; i <= got.length; i++) i];
    for (var i = 1; i <= want.length; i++) {
      final next = [i];
      for (var j = 1; j <= got.length; j++) {
        next.add(
          math.min(
            math.min(row[j], next[j - 1]) + 1,
            row[j - 1] + (want[i - 1] == got[j - 1] ? 0 : 1),
          ),
        );
      }
      row = next;
    }
    return 1 - row.last / math.max(1, math.max(want.length, got.length));
  }

  static String _plain(String text) =>
      _latin(text).replaceAll(RegExp(r'[\s\u200b,.។]'), '');

  static String _latin(String text) => text.replaceAllMapped(
    RegExp('[០-៩]'),
    (m) => '${m[0]!.codeUnitAt(0) - '០'.codeUnitAt(0)}',
  );

  static List<num> _numbersIn(String text) => [
    for (final m in RegExp(
      r'\d{1,3}(?:,\d{3})+(?!\d)|\d+(?:\.\d+)?',
    ).allMatches(_latin(text)))
      num.parse(m[0]!.replaceAll(',', '')),
  ];

  // Khmer drafted by Claude, still to be checked by the owner; the names
  // are made up.
  static const all = [
    MicTestLine(MicTestKind.credit, 'ពូសំជំពាក់មួយម៉ឺនប្រាំពាន់រៀល', [15000]),
    MicTestLine(MicTestKind.credit, 'មីងហេងសងលុយមួយម៉ឺនពីរពាន់រៀលហើយ', [12000]),
    MicTestLine(MicTestKind.credit, 'កត់យាយម៉ៅជំពាក់ប្រាំបីពាន់រៀលថែមទៀត', [
      8000,
    ]),
    MicTestLine(
      MicTestKind.credit,
      'ពូវុធទិញជឿអង្ករដប់គីឡូ ថ្លៃបួនម៉ឺនពីរពាន់រៀល',
      [10, 42000],
    ),
    MicTestLine(MicTestKind.credit, 'តាឆាយយកស្រាបៀរបួនកេស ជំពាក់សិន', [4]),
    MicTestLine(MicTestKind.credit, 'បងដារ៉ាជំពាក់ម្ភៃពីរដុល្លារ', [22]),
    MicTestLine(MicTestKind.credit, 'អ៊ំសុខសងមួយសែនរៀល នៅខ្វះពីរម៉ឺនរៀលទៀត', [
      100000,
      20000,
    ]),
    MicTestLine(MicTestKind.credit, 'កែជំពាក់យាយម៉ៅទៅបីម៉ឺនប្រាំពាន់រៀល', [
      35000,
    ]),
    MicTestLine(MicTestKind.price, 'ដូរតម្លៃទឹកសុទ្ធមួយដបទៅមួយពាន់ពីររយរៀល', [
      1200,
    ]),
    MicTestLine(
      MicTestKind.price,
      'ដូរតម្លៃពងមាន់មួយគ្រាប់ទៅប្រាំមួយរយហាសិបរៀល',
      [650],
    ),
    MicTestLine(
      MicTestKind.price,
      'ប្ដូរតម្លៃប្រេងឆាមួយកេសទៅប្រាំពីរម៉ឺនប្រាំមួយពាន់រៀល',
      [76000],
    ),
    MicTestLine(
      MicTestKind.price,
      'ដាក់តម្លៃលក់ដុំទឹកសុទ្ធមួយកេសមួយម៉ឺនប្រាំពីរពាន់ប្រាំរយរៀល',
      [17500],
    ),
    MicTestLine(
      MicTestKind.price,
      'ដូរតម្លៃអង្ករផ្កាម្លិះមួយគីឡូទៅបួនពាន់ពីររយរៀល',
      [4200],
    ),
    MicTestLine(MicTestKind.price, 'ឡើងថ្លៃសាប៊ូដុំដល់ពីរពាន់ប្រាំរយរៀល', [
      2500,
    ]),
    MicTestLine(
      MicTestKind.price,
      'បន្ថែមទំនិញថ្មី មីកញ្ចប់មួយកេសលក់ពីរម៉ឺនប្រាំពីរពាន់រៀល',
      [27000],
    ),
    MicTestLine(MicTestKind.price, 'បង្កើតទំនិញសាប៊ូម្សៅ មួយកញ្ចប់បីពាន់រៀល', [
      3000,
    ]),
    MicTestLine(
      MicTestKind.price,
      'ថ្លៃដើមកាហ្វេមួយកំប៉ុងមួយពាន់ប្រាំបីរយរៀល',
      [1800],
    ),
    MicTestLine(MicTestKind.price, 'ស្រាបៀរមួយកេសលក់ដប់មួយម៉ឺនរៀល', [110000]),
    MicTestLine(MicTestKind.talk, 'ថ្ងៃនេះលក់ទឹកកកបានសែសិបប្រាំបីដុំ', [48]),
    MicTestLine(MicTestKind.talk, 'កត់ទុក ស្អែកទិញស្ករសម្ភៃគីឡូ', [20]),
    MicTestLine(MicTestKind.talk, 'តើពូសំជំពាក់ប៉ុន្មាន', []),
    MicTestLine(MicTestKind.talk, 'អ្នកណាខ្លះមិនទាន់សងលុយ', []),
    MicTestLine(MicTestKind.talk, 'ទឹកដោះគោមួយយួរលក់ដុំថ្លៃប៉ុន្មាន', []),
    MicTestLine(MicTestKind.talk, 'កត់ទុក ល្ងាចនេះតាឆាយមកយកឥវ៉ាន់', []),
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

  /// [sound] as a file any player opens.
  Uint8List get wav {
    final pcm = sound;
    final head = ByteData(44);
    void name(int at, String four) {
      for (var i = 0; i < 4; i++) {
        head.setUint8(at + i, four.codeUnitAt(i));
      }
    }

    name(0, 'RIFF');
    name(8, 'WAVE');
    name(12, 'fmt ');
    name(36, 'data');
    head
      ..setUint32(4, 36 + pcm.length, Endian.little)
      ..setUint32(16, 16, Endian.little)
      ..setUint16(20, 1, Endian.little)
      ..setUint16(22, 1, Endian.little)
      ..setUint32(24, 16000, Endian.little)
      ..setUint32(28, 32000, Endian.little)
      ..setUint16(32, 2, Endian.little)
      ..setUint16(34, 16, Endian.little)
      ..setUint32(40, pcm.length, Endian.little);
    return (BytesBuilder()
          ..add(head.buffer.asUint8List())
          ..add(pcm))
        .toBytes();
  }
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

  /// How much of the line was written, 0 to 1.
  late final double letters = asked.letters(text);

  Map<String, Object?> toJson({String? file}) => {
    'line': line,
    'say': asked.say,
    'amounts': asked.amounts,
    'right': right,
    'letters': (letters * 100).round(),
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
    'file': ?file,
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

  /// How much of the lines was written, by the last time each was said.
  double? get letters {
    final last = [
      for (var i = 0; i < MicTestLine.all.length; i++) ?latest(i)?.letters,
    ];
    return last.isEmpty ? null : last.reduce((a, b) => a + b) / last.length;
  }

  /// Everything as JSON, one try on a line.
  String report({required String model, bool files = false}) => [
    'Jabhouy mic test: $model',
    for (final kind in MicTestKind.values)
      if (score(kind) case (final right, final said))
        '${kind.label}: $right of $said',
    if (letters case final part?) 'Letters right: ${(part * 100).round()}%',
    'Mic hears after: ${hears ?? '-'} ms',
    for (final (i, r) in results.indexed)
      jsonEncode(r.toJson(file: files ? _file(i) : null)),
  ].join('\n');

  /// `03.wav` is the third line; said again, `03-2.wav`.
  String _file(int i) {
    final line = results[i].line;
    final time = results.take(i + 1).where((r) => r.line == line).length;
    final name = '${line + 1}'.padLeft(2, '0');
    return time == 1 ? '$name.wav' : '$name-$time.wav';
  }

  /// [report] and the recordings, just as the microphone gave them.
  Uint8List zip({required String model}) {
    final all = Archive()
      ..add(
        ArchiveFile.string('results.txt', report(model: model, files: true)),
      );
    for (final (i, r) in results.indexed) {
      all.add(ArchiveFile.bytes(_file(i), r.tried.wav));
    }
    return ZipEncoder().encodeBytes(all);
  }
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
  bool get hasSound => _mic.hasSound;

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
