import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// The language the voice sheet listens in. One for the whole app: the sheet
/// opens in the last one picked, and the app saves it across restarts.
class VoiceLanguage extends ValueNotifier<String> {
  VoiceLanguage([String? saved]) : super(saved == english ? english : khmer);

  static const khmer = 'km-KH';
  static const english = 'en-US';
}

/// Turns speech into text. The voice sheet talks to this, never to the
/// plugin, so tests give it a fake.
// ignore: one_member_abstracts — the seam is the point, not the member count.
abstract interface class SpeechService {
  /// Starts listening; [onText] gets the transcript so far and [onLevel] the
  /// volume from 0 to 1. [onStopped] fires when the engine stops on its own
  /// (a pause, or an error). False when the phone has no speech engine or the
  /// microphone was refused. [onLanguageMissing] fires when the engine
  /// cannot listen in [localeId] (Khmer not installed on this phone).
  Future<bool> start({
    required String localeId,
    required void Function(String text) onText,
    required void Function(double level) onLevel,
    required void Function() onStopped,
    void Function()? onLanguageMissing,
  });

  Future<void> stop();
}

/// The phone's own speech engine.
final class DeviceSpeechService implements SpeechService {
  final _speech = SpeechToText();
  // initialize() keeps the first listeners only, so they call this field.
  void Function()? _onStopped;
  void Function()? _onLanguageMissing;
  bool? _ready;

  Future<bool> _init() async => _ready ??= await _speech.initialize(
    onStatus: (status) {
      if (status == SpeechToText.doneStatus ||
          status == SpeechToText.notListeningStatus) {
        _onStopped?.call();
      }
    },
    onError: (error) {
      // Android's codes for a language the engine has not got.
      if (error.errorMsg == 'error_language_not_supported' ||
          error.errorMsg == 'error_language_unavailable') {
        _onLanguageMissing?.call();
      }
      _onStopped?.call();
    },
  );

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text) onText,
    required void Function(double level) onLevel,
    required void Function() onStopped,
    void Function()? onLanguageMissing,
  }) async {
    _onStopped = onStopped;
    _onLanguageMissing = onLanguageMissing;
    if (!await _init()) return false;
    await _speech.listen(
      onResult: (result) => onText(result.recognizedWords),
      // Android reports about -2 to 10, iOS other ranges; the wave only
      // needs a rough 0 to 1.
      onSoundLevelChange: (level) => onLevel(((level + 2) / 12).clamp(0, 1)),
      listenOptions: SpeechListenOptions(
        localeId: localeId,
        listenMode: ListenMode.dictation,
        // Shop talk has pauses between words and numbers; the default
        // cuts in after a few seconds of quiet.
        pauseFor: const Duration(seconds: 5),
        listenFor: const Duration(minutes: 1),
      ),
    );
    return true;
  }

  @override
  Future<void> stop() => _speech.stop();
}
