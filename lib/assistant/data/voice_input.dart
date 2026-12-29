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

/// Records, then has something else write it down (the seller's computer, or
/// a model on the phone): the words come all at once after stop.
final class RecordedSpeechService extends _NativeMic {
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
