import 'dart:async';

import 'package:flutter/services.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

/// Android's side of the assistant's mic (VoiceInput.kt): Google's
/// recognizer, or a plain recording. One microphone, so one at a time.
abstract base class _NativeMic implements SpeechService {
  static const _channel = MethodChannel('jabhouy/voice');
  static int _id = 0;
  static void Function(String event, Object? value)? _onEvent;

  static Future<void> _event(MethodCall call) async {
    final args = call.arguments as Map<Object?, Object?>;
    // Late events of an earlier listen are dropped.
    if (args['id'] == _id) _onEvent?.call(call.method, args['value']);
  }

  bool get _records;

  /// The recording comes in pieces, to [_heard], while it goes on.
  bool get _live => false;
  void _heard(Uint8List sound) {}

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text) onText,
    required void Function(double level) onLevel,
    required void Function() onStopped,
    void Function()? onLanguageMissing,
    void Function()? onPhraseDone,
  }) async {
    _channel.setMethodCallHandler(_event);
    _onEvent = (event, value) => switch (event) {
      'text' => onText(value! as String),
      'sound' => _heard(value! as Uint8List),
      'phrase' => onPhraseDone?.call(),
      'level' => onLevel(value! as double),
      'languageMissing' => onLanguageMissing?.call(),
      'stopped' => onStopped(),
      _ => null,
    };
    final started = await _channel.invokeMethod<bool>('start', {
      'id': ++_id,
      'locale': localeId,
      'record': _records,
      'live': _live,
    });
    return started ?? false;
  }
}

/// Google's own recognizer on the phone, kept open through pauses.
final class GoogleSpeechService extends _NativeMic {
  @override
  bool get _records => false;

  @override
  Future<void> stop({bool discard = false}) =>
      _NativeMic._channel.invokeMethod<void>(discard ? 'cancel' : 'stop');
}

/// The recorded ones keep the last sound in memory, on Android's side.
base mixin _Replay on _NativeMic implements ReplaySpeechService {
  @override
  bool get hasSound => true;

  @override
  Future<void> play() => _NativeMic._channel.invokeMethod<void>('play');

  @override
  Future<void> quiet() => _NativeMic._channel.invokeMethod<void>('quiet');
}

/// Records, then has the seller's computer write it down: the words come all
/// at once after stop.
final class RecordedSpeechService extends _NativeMic with _Replay {
  RecordedSpeechService(this._transcribe);

  /// 16 kHz mono WAV in, words out.
  final Future<String> Function(Uint8List wav) _transcribe;
  void Function(String text)? _onText;

  @override
  bool get _records => true;

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text) onText,
    required void Function(double level) onLevel,
    required void Function() onStopped,
    void Function()? onLanguageMissing,
    void Function()? onPhraseDone,
  }) {
    _onText = onText;
    return super.start(
      localeId: localeId,
      onText: onText,
      onLevel: onLevel,
      onStopped: onStopped,
    );
  }

  @override
  Future<void> stop({bool discard = false}) async {
    final onText = _onText;
    _onText = null;
    if (discard) {
      return _NativeMic._channel.invokeMethod<void>('cancel');
    }
    final wav = await _NativeMic._channel.invokeMethod<Uint8List>('stop');
    // Nothing but a header: stopped before a sound.
    if (wav == null || wav.length <= 44 || onText == null) return;
    final text = await _transcribe(wav);
    if (text.isNotEmpty) onText(text);
  }
}

/// A model on the phone (Kiri, TinyASR) that writes while the seller talks: the words
/// appear as they are said.
final class LiveSpeechService extends _NativeMic
    with _Replay
    implements EarlySpeechService {
  LiveSpeechService({
    required this.hear,
    required this.finish,
    required this.forget,
  });

  /// The next piece of sound, 16 kHz mono; gives all words so far. `first`
  /// starts anew.
  final Future<String> Function(Uint8List sound, {required bool first}) hear;

  /// Gives all words, after the last piece.
  final Future<String> Function() finish;

  /// Nothing more is wanted.
  final Future<void> Function() forget;

  _LiveListen? _listen;

  @override
  void touch() => unawaited(_NativeMic._channel.invokeMethod<void>('touch'));

  @override
  void untouch() =>
      unawaited(_NativeMic._channel.invokeMethod<void>('untouch'));

  @override
  bool get _records => true;

  @override
  bool get _live => true;

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text) onText,
    required void Function(double level) onLevel,
    required void Function() onStopped,
    void Function()? onLanguageMissing,
    void Function()? onPhraseDone,
  }) {
    _listen = _LiveListen(onText);
    return super.start(
      localeId: localeId,
      onText: onText,
      onLevel: onLevel,
      onStopped: onStopped,
    );
  }

  @override
  void _heard(Uint8List sound) {
    final listen = _listen;
    if (listen == null || listen.error != null) return;
    final first = !listen.heard;
    listen.heard = true;
    unawaited(_write(listen, sound, first: first));
  }

  Future<void> _write(
    _LiveListen listen,
    Uint8List sound, {
    required bool first,
  }) async {
    try {
      final text = await hear(sound, first: first);
      if (identical(_listen, listen) && text.isNotEmpty) listen.onText(text);
    } on Exception catch (e) {
      // Told at the end: what was said is lost.
      listen.error ??= e;
    }
  }

  @override
  Future<void> stop({bool discard = false}) async {
    final listen = _listen;
    if (discard) {
      _listen = null;
      await _NativeMic._channel.invokeMethod<void>('cancel');
      if (listen != null && listen.heard) await forget();
      return;
    }
    // The last piece comes in before this is over.
    await _NativeMic._channel.invokeMethod<void>('stop');
    if (listen == null || !listen.heard) return;
    try {
      final text = await finish();
      if (listen.error case final error?) throw error;
      if (identical(_listen, listen) && text.isNotEmpty) listen.onText(text);
    } finally {
      if (identical(_listen, listen)) _listen = null;
    }
  }
}

class _LiveListen {
  _LiveListen(this.onText);

  final void Function(String text) onText;
  bool heard = false;
  Exception? error;
}
