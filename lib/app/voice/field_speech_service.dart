import 'dart:async';

import 'package:jabhouy/assistant/data/voice_input.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

/// The mic of every text field: TinyASR on the phone for Khmer, once its
/// model is there. Otherwise, and for English, the phone's own engine.
final class FieldSpeechService
    implements EarlySpeechService, ReplaySpeechService {
  FieldSpeechService({
    required this.phone,
    required this.tiny,
    required this.language,
    required this.tinyReady,
    required this.learnNames,
  });

  final SpeechService phone;

  /// Null where the build or the platform has no TinyASR.
  final LiveSpeechService? tiny;
  final VoiceLanguage language;
  final bool Function() tinyReady;

  /// Tells TinyASR the names of this shop.
  final Future<void> Function() learnNames;

  late SpeechService _now = phone;

  LiveSpeechService? _tinyFor(String locale) =>
      locale == VoiceLanguage.khmer && tinyReady() ? tiny : null;

  @override
  void touch() => _tinyFor(language.value)?.touch();

  @override
  void untouch() => tiny?.untouch();

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text) onText,
    required void Function(double level) onLevel,
    required void Function() onStopped,
    void Function()? onLanguageMissing,
    void Function()? onPhraseDone,
  }) {
    final tiny = _tinyFor(localeId);
    // Not waited for: the microphone comes first, and the names of last time
    // are there.
    if (tiny != null) unawaited(learnNames());
    return (_now = tiny ?? phone).start(
      localeId: localeId,
      onText: onText,
      onLevel: onLevel,
      onStopped: onStopped,
      onLanguageMissing: onLanguageMissing,
      onPhraseDone: onPhraseDone,
    );
  }

  @override
  Future<void> stop({bool discard = false}) => _now.stop(discard: discard);

  @override
  bool get hasSound => identical(_now, tiny) && (tiny?.hasSound ?? false);

  @override
  Future<void> play() async => tiny?.play();

  @override
  Future<void> quiet() async => tiny?.quiet();
}

/// Writes the numbers of either engine: TinyASR's for Khmer words, and the
/// plain way for a text without any.
String writeFieldNumbers(String words) =>
    RegExp('[A-Za-z]').hasMatch(words) &&
        !RegExp('[\u1780-\u17FF]').hasMatch(words)
    ? normalizeSpokenNumbers(words)
    : writeHeardNumbers(words);
