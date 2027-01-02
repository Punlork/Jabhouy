import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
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
  /// [onPhraseDone] fires when the engine has finished a phrase but keeps
  /// listening: its next [onText] starts a new phrase, without the words
  /// before (Android's "intermediate" result).
  Future<bool> start({
    required String localeId,
    required void Function(String text) onText,
    required void Function(double level) onLevel,
    required void Function() onStopped,
    void Function()? onLanguageMissing,
    void Function()? onPhraseDone,
  });

  /// Completes once the last words, if any are still to come, went to
  /// `onText`. Throws an [Exception] when they were lost on the way. With
  /// [discard] nothing more is wanted.
  Future<void> stop({bool discard = false});
}

/// One that can already listen from the finger's touch, before the tap: people
/// start to talk at once.
abstract interface class EarlySpeechService implements SpeechService {
  /// A finger is on the button. Nothing is heard of it until [start].
  void touch();

  /// It was no tap.
  void untouch();
}

/// One that kept the sound, so the seller can hear what the mic heard.
abstract interface class ReplaySpeechService implements SpeechService {
  /// Whether the last listen kept its sound.
  bool get hasSound;

  /// Plays the last recording; completes when it is over, or [quiet].
  Future<void> play();

  Future<void> quiet();
}

/// The phone's own speech engine.
///
/// Android needs care to listen again after a pause (device test, 10 Dec:
/// talking on after a pause needed Stop and the mic again). The engine
/// reports `notListening` first and `done` only once its last words are
/// in; starting again before that is refused as busy, often silently. So a
/// listen counts as over at `done` (or shortly after `notListening` if
/// `done` never comes), each listen reports its stop once, and a new
/// listen waits for the old one to be over.
final class DeviceSpeechService implements SpeechService {
  final _speech = SpeechToText();
  bool? _ready;

  /// The listen the plugin's events belong to; initialize() keeps its
  /// first listeners only, so they go through this.
  _Listen? _current;

  Future<bool> _init() async => _ready ??= await _speech.initialize(
    onStatus: (status) => _current?.status(status),
    onError: (error) => _current?.error(error.errorMsg),
  );

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text) onText,
    required void Function(double level) onLevel,
    required void Function() onStopped,
    void Function()? onLanguageMissing,
    void Function()? onPhraseDone,
  }) async {
    if (!await _init()) return false;
    final previous = _current;
    if (previous != null && !previous.over) {
      // Give the last listen a moment to finish, then make it.
      await previous.ended.future.timeout(
        const Duration(milliseconds: 1500),
        onTimeout: () async {
          await _speech.cancel();
          previous.end();
        },
      );
    }
    final listen = _current = _Listen(
      onStopped: onStopped,
      onLanguageMissing: onLanguageMissing,
    );
    try {
      await _speech.listen(
        onResult: (result) {
          if (!identical(_current, listen)) return;
          onText(result.recognizedWords);
          // Device test, 10 Dec: "មួយរៀល" then "ពីររៀល" replaced the first
          // phrase. Android ends a phrase with this and starts the next
          // from empty.
          if (result.resultTypeValue == ResultType.intermediate) {
            onPhraseDone?.call();
          }
        },
        // Android reports about -2 to 10, iOS other ranges; the wave only
        // needs a rough 0 to 1.
        onSoundLevelChange: (level) {
          if (identical(_current, listen)) {
            onLevel(((level + 2) / 12).clamp(0, 1));
          }
        },
        listenOptions: SpeechListenOptions(
          localeId: localeId,
          listenMode: ListenMode.dictation,
          // Shop talk has pauses between words and numbers; the default
          // cuts in after a few seconds of quiet.
          pauseFor: const Duration(seconds: 5),
          listenFor: const Duration(minutes: 1),
        ),
      );
    } on Exception {
      // Busy or refused: the session tries again.
      listen.end(notify: false);
      return false;
    }
    return true;
  }

  @override
  Future<void> stop({bool discard = false}) async {
    // The caller is done with this listen: no stop report for it.
    _current?.end(notify: false);
    await _speech.stop();
  }
}

/// One listen of the plugin: reports its stop once.
class _Listen {
  _Listen({required this.onStopped, required this.onLanguageMissing});

  final void Function() onStopped;
  final void Function()? onLanguageMissing;
  final ended = Completer<void>();
  Timer? _late;

  bool get over => ended.isCompleted;

  void status(String status) {
    if (status == SpeechToText.doneStatus) {
      end();
    } else if (status == SpeechToText.notListeningStatus) {
      // `done` follows once the last words are in; if it never does, this
      // listen is over anyway.
      _late ??= Timer(const Duration(milliseconds: 1200), end);
    }
  }

  void error(String message) {
    // Android's codes for a language the engine has not got.
    if (!over &&
        (message == 'error_language_not_supported' ||
            message == 'error_language_unavailable')) {
      onLanguageMissing?.call();
    }
    end();
  }

  void end({bool notify = true}) {
    _late?.cancel();
    if (over) return;
    ended.complete();
    if (notify) onStopped();
  }
}
