import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:jabhouy_ui/src/voice/speech_service.dart';
import 'package:jabhouy_ui/src/voice/spoken_numbers.dart';
import 'package:jabhouy_ui/src/voice/text_insert.dart';

/// Why a dictation ended early, for the one-line message under the field.
enum DictationProblem {
  /// No speech engine, or the microphone was refused.
  unavailable,

  /// The engine cannot listen in the picked language (Khmer not installed).
  languageMissing,

  /// The recording could not be turned into words.
  notSent,
}

/// How loud it was, sound by sound, for the wave: 0 to 1 each.
class VoiceLevels extends ChangeNotifier {
  final all = <double>[];

  /// The time between two of them; true for recordings, a guess for an
  /// engine of the phone.
  static const every = Duration(milliseconds: 50);

  void _add(double level) {
    all.add(level);
    notifyListeners();
  }

  void _clear() {
    all.clear();
    notifyListeners();
  }
}

/// One round of talking into a field (voice plan, 10 Dec): tap to start,
/// words appear live in [controller] at the cursor, tap to stop. The phone's
/// engine stops on its own after a pause; this starts it again quietly and
/// keeps adding, so a long note can be said in pieces. Words already heard
/// are locked: only the phrase being said can still change (except that a
/// number said across a pause joins up into one).
///
/// Ends on [stop], on [cancel] (puts the field back as it was), after
/// [silenceLimit] with no new words, at [maxLength], when the person types,
/// or on a [DictationProblem]. What was said is kept in every case but
/// [cancel].
class DictationSession extends ChangeNotifier {
  DictationSession({
    required this.service,
    required this.controller,
    this.language,
    this.maxLength,
    this._numbers = normalizeSpokenNumbers,
    this.onChanged,
    this.onProblem,
    this.onWritten,
    this.hold = false,
    this.keepEmpty = true,
    this.silenceLimit = const Duration(seconds: 30),
    this.restartDelay = const Duration(milliseconds: 200),
    this.deafLimit = const Duration(seconds: 4),
    this.maxRetries = 5,
  });

  final SpeechService service;
  final TextEditingController controller;

  /// The app-wide language memory; without one it listens in Khmer.
  final VoiceLanguage? language;

  /// The field's limit in UTF-16 units, as the field counts.
  final int? maxLength;

  /// Writes the numbers in the words heard. A new one after a round is over
  /// also writes that round's words again, unless the field was changed
  /// since: the same words both ways, said once.
  String Function(String words) get numbers => _numbers;
  String Function(String words) _numbers;
  set numbers(String Function(String words) value) {
    if (value == _numbers) return;
    _numbers = value;
    if (_listening || _finishing || _words.isEmpty) return;
    if (controller.text == _written?.text) _write();
  }

  /// The field's new text after each change, as typing would report it.
  final ValueChanged<String>? onChanged;

  final ValueChanged<DictationProblem>? onProblem;

  /// How long the last words took to arrive after [stop].
  final ValueChanged<Duration>? onWritten;

  /// The words wait in [said] while listening, and go into the field when
  /// the round is over.
  final bool hold;

  /// With [hold]: a round without words is not over at [stop], but
  /// [reviewing], so the seller can find out why.
  final bool keepEmpty;

  /// The words of this round so far, as they would be written.
  String get said => _base == null ? '' : _words;

  /// Stops when nothing new is heard for this long, keeping the words.
  final Duration silenceLimit;

  /// The pause before the engine is started again after it stopped itself.
  final Duration restartDelay;

  /// A started engine that sends no sound and no words for this long has
  /// not really started (Android can refuse quietly): start it again.
  final Duration deafLimit;

  /// Failed starts in a row before giving up; the words stay.
  final int maxRetries;

  int _failures = 0;
  Timer? _deaf;

  bool _listening = false;
  bool get listening => _listening;

  /// The microphone really hears: from here on no word is lost.
  bool _hearing = false;
  bool get hearing => _hearing;

  /// The engine has not answered yet: the phone may be asking the seller
  /// whether the app can use the microphone.
  bool _starting = false;
  bool get starting => _starting;

  /// Stopped, but the last words are still on their way.
  bool _finishing = false;
  bool get finishing => _finishing;

  /// The round is said and written, but not yet in the field: the seller
  /// can hear it first. [use] or [cancel] ends it.
  bool _reviewing = false;
  bool get reviewing => _reviewing;

  /// Go to [reviewing] and play, once the words are there.
  bool _listenBack = false;

  bool _playing = false;
  bool get playing => _playing;

  /// Any of these: the round is not over.
  bool get busy => _listening || _finishing || _reviewing;

  ReplaySpeechService? get _replay => switch (service) {
    final ReplaySpeechService replay => replay,
    _ => null,
  };

  /// Whether the seller can hear this round.
  bool get canReplay => hold && (_replay?.hasSound ?? false);

  /// The microphone is on but has heard nothing loud for a while.
  bool _tooQuiet = false;
  bool get tooQuiet => _tooQuiet;
  int _quietFrom = 0;
  final _clock = Stopwatch();

  /// About -54 dB: a voice at arm's length is above, a room below.
  static const _loud = 0.2;
  static const _quietLimit = Duration(seconds: 3);

  /// All of [level] in this round.
  final levels = VoiceLevels();

  Duration _took = Duration.zero;

  /// How loud the microphone hears it now, 0 to 1, for the listening wave.
  final ValueNotifier<double> level = ValueNotifier(0);

  late String _locale = language?.value ?? VoiceLanguage.khmer;

  /// `km-KH` or `en-US`, shown on the language tag while listening.
  String get locale => _locale;

  /// The field before this round: [cancel] goes back to it, and the words
  /// go in at its cursor.
  TextEditingValue? _base;

  /// Phrases the engine has finished, as heard: they no longer change.
  String _locked = '';

  /// The phrase being said now, as heard: the engine may still correct it.
  String _current = '';

  /// The engine's text at its last phrase end in this listen; dropped if
  /// the engine repeats it before the next phrase.
  String _echo = '';

  /// The engine's last text as it sent it, before [_echo] is dropped.
  String _rawCurrent = '';

  /// What this session last wrote, to tell it apart from typing.
  TextEditingValue? _written;

  Timer? _silence;

  /// Bumped on every start, so an old engine's late callbacks are ignored.
  int _round = 0;

  /// Numbers are made into digits over all the words at once, so one said
  /// across a pause still joins up (`ពីរម៉ឺន` … `ប្រាំពាន់` is 25000).
  String get _words =>
      _numbers([_locked, _current].where((w) => w.isNotEmpty).join(' '));

  Future<void> start() async {
    if (busy) return;
    _listening = true;
    _hearing = false;
    _listenBack = false;
    _tooQuiet = false;
    _quietFrom = 0;
    _clock
      ..reset()
      ..start();
    levels._clear();
    _base = controller.value;
    _written = controller.value;
    _locked = '';
    _current = '';
    _echo = '';
    if (!hold) controller.addListener(_onFieldChanged);
    _resetSilence();
    unawaited(HapticFeedback.mediumImpact());
    notifyListeners();
    _failures = 0;
    await _listen(first: true);
  }

  /// Starts the engine. The first start failing means no voice on this
  /// phone; a later one (after a pause) is tried again quietly.
  Future<void> _listen({bool first = false}) async {
    final round = ++_round;
    _echo = '';
    _rawCurrent = '';
    _deaf?.cancel();
    // Sound or words from the engine: it really is listening.
    var alive = false;
    void heardSomething() {
      alive = true;
      _failures = 0;
      _deaf?.cancel();
      if (_hearing || !_listening) return;
      _hearing = true;
      notifyListeners();
    }

    bool ok;
    _starting = true;
    try {
      ok = await service.start(
        localeId: _locale,
        onText: (text) {
          if (round != _round) return;
          heardSomething();
          _heard(text);
        },
        onLevel: (value) {
          if (round != _round) return;
          heardSomething();
          level.value = value;
          if (_listening) _loudness(value);
        },
        onStopped: () {
          if (round != _round) return;
          // Stopped before a sound: a refused start, not a pause.
          alive ? _engineStopped() : _retry();
        },
        onLanguageMissing: () {
          if (round == _round) _problem(DictationProblem.languageMissing);
        },
        onPhraseDone: () {
          if (round != _round || !(_listening || _finishing)) return;
          _echo = _rawCurrent;
          _lockCurrent();
        },
      );
    } on Exception {
      ok = false;
    }
    if (round == _round) _starting = false;
    if (round != _round || !_listening) {
      // Stopped while it was still starting (the permission question).
      if (ok && !_listening && !_finishing) {
        unawaited(service.stop(discard: true));
      }
      return;
    }
    if (!ok) {
      first ? _problem(DictationProblem.unavailable) : _retry();
      return;
    }
    if (!alive) {
      _deaf = Timer(deafLimit, () {
        if (round != _round || !_listening || alive) return;
        unawaited(service.stop(discard: true));
        _retry();
      });
    }
  }

  void _loudness(double value) {
    levels._add(value);
    final now = _clock.elapsedMilliseconds;
    if (value >= _loud) _quietFrom = now;
    final quiet =
        _words.isEmpty && now - _quietFrom >= _quietLimit.inMilliseconds;
    if (quiet == _tooQuiet) return;
    _tooQuiet = quiet;
    notifyListeners();
  }

  /// The engine did not start: try again a little later, a few times.
  void _retry() {
    if (!_listening) return;
    _lockCurrent();
    _failures++;
    if (_failures > maxRetries) {
      unawaited(stop());
      return;
    }
    final round = ++_round;
    Future<void>.delayed(restartDelay * (_failures + 1), () {
      if (_listening && round == _round) unawaited(_listen());
    });
  }

  void _heard(String text) {
    if (!_listening && !_finishing) return;
    var spoken = text.trim();
    _rawCurrent = spoken;
    // Some engines repeat the finished phrase at the start of the next:
    // keep it once.
    final echo = _echo;
    // The finished phrase alone, straight after it ended: nothing new yet.
    if (echo.isNotEmpty && _current.isEmpty && spoken == echo) return;
    if (echo.isNotEmpty &&
        spoken.length > echo.length &&
        spoken.startsWith(echo)) {
      spoken = spoken.substring(echo.length).trim();
    }
    if (spoken == _current) return;
    _current = spoken;
    if (_listening) _resetSilence();
    _write();
  }

  void _write({bool now = false}) {
    // Held: the field as it is when the words go in.
    final base = hold ? controller.value : _base!;
    var value = _words.isEmpty ? base : insertDictation(base, _words);
    var full = false;
    final limit = maxLength;
    if (limit != null && value.text.length > limit) {
      var cut = limit;
      // Never split an emoji or other surrogate pair.
      final unit = value.text.codeUnitAt(cut - 1);
      if (unit >= 0xD800 && unit <= 0xDBFF) cut--;
      final text = value.text.substring(0, cut);
      value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
      full = true;
    }
    if (hold && !now) {
      notifyListeners();
      if (full) unawaited(stop());
      return;
    }
    _written = value;
    controller.value = value;
    onChanged?.call(value.text);
    if (full) unawaited(stop());
  }

  /// The engine stopped by itself after a pause: lock the phrase and listen
  /// again, so a note can be said in pieces.
  void _engineStopped() {
    if (!_listening) return;
    _lockCurrent();
    final round = _round;
    Future<void>.delayed(restartDelay, () {
      if (_listening && round == _round) unawaited(_listen());
    });
  }

  void _lockCurrent() {
    _locked = [_locked, _current].where((w) => w.isNotEmpty).join(' ');
    _current = '';
  }

  /// Typing (or anything else changing the field) ends the round; the
  /// words stay and the typing wins.
  void _onFieldChanged() {
    if (controller.value == _written) return;
    if (_listening) {
      unawaited(_finish());
    } else if (_finishing) {
      _round++;
      _finished();
    }
  }

  void _resetSilence() {
    _silence?.cancel();
    _silence = Timer(silenceLimit, () => unawaited(stop()));
  }

  void _problem(DictationProblem problem) {
    if (!_listening) return;
    unawaited(_finish());
    onProblem?.call(problem);
  }

  /// The ខ្មែរ / EN tag: the next words in the other language, the words so
  /// far kept. Remembered for every field.
  Future<void> switchLanguage(String locale) async {
    _locale = locale;
    language?.value = locale;
    notifyListeners();
    if (!_listening) return;
    _lockCurrent();
    // A new round first, so the old engine's stop is not taken as a pause.
    _round++;
    await service.stop(discard: true);
    if (_listening) await _listen();
  }

  /// 🔴: done, keep what was said.
  Future<void> stop() => _finish();

  /// ✕: throw away this round only; earlier text stays.
  Future<void> cancel() async {
    if (!_reviewing) return _finish(keep: false);
    _reviewing = false;
    notifyListeners();
    await quiet();
  }

  /// Plays what the microphone heard; while listening, that ends first.
  Future<void> listenBack() async {
    if (!canReplay) return;
    if (_listening) {
      _listenBack = true;
      return _finish();
    }
    if (!_reviewing || _playing) return;
    _playing = true;
    notifyListeners();
    try {
      await _replay!.play();
    } on Exception {
      // Nothing to hear; the words are still there.
    }
    if (!_playing) return;
    _playing = false;
    notifyListeners();
  }

  /// Stops [listenBack].
  Future<void> quiet() async {
    if (_playing) await _replay?.quiet();
  }

  /// After [reviewing]: the words go into the field.
  void use() {
    if (!_reviewing) return;
    _reviewing = false;
    unawaited(quiet());
    if (_words.isNotEmpty) _write(now: true);
    notifyListeners();
    onWritten?.call(_took);
  }

  Future<void> _finish({bool keep = true}) async {
    if (!_listening) return;
    _listening = false;
    level.value = 0;
    _silence?.cancel();
    _deaf?.cancel();
    // Typing wins over words still to come.
    if (keep && (hold || controller.value == _written)) {
      return _awaitLastWords();
    }
    _round++;
    controller.removeListener(_onFieldChanged);
    final base = _base;
    if (!hold && !keep && base != null && controller.value != base) {
      controller.value = base;
      onChanged?.call(base.text);
    }
    unawaited(HapticFeedback.mediumImpact());
    notifyListeners();
    await service.stop(discard: true);
  }

  Future<void> _awaitLastWords() async {
    _finishing = true;
    final round = _round;
    final watch = Stopwatch()..start();
    unawaited(HapticFeedback.mediumImpact());
    notifyListeners();
    var lost = false;
    try {
      await service.stop();
    } on Exception {
      lost = true;
    }
    if (round != _round || !_finishing) return;
    _round++;
    _took = watch.elapsed;
    final nothing = keepEmpty && _words.isEmpty && !lost;
    if (canReplay && levels.all.isNotEmpty && (_listenBack || nothing)) {
      _finishing = false;
      _reviewing = true;
      notifyListeners();
      if (lost) onProblem?.call(DictationProblem.notSent);
      if (_listenBack) await listenBack();
      return;
    }
    _finished();
    lost ? onProblem?.call(DictationProblem.notSent) : onWritten?.call(_took);
  }

  void _finished() {
    _finishing = false;
    if (hold && _words.isNotEmpty) _write(now: true);
    controller.removeListener(_onFieldChanged);
    notifyListeners();
  }

  @override
  void dispose() {
    if (_listening) {
      _listening = false;
      _silence?.cancel();
      _deaf?.cancel();
      controller.removeListener(_onFieldChanged);
      unawaited(service.stop(discard: true));
    } else if (_finishing) {
      _finishing = false;
      controller.removeListener(_onFieldChanged);
    }
    if (_playing) {
      _playing = false;
      unawaited(_replay?.quiet());
    }
    level.dispose();
    levels.dispose();
    super.dispose();
  }
}
