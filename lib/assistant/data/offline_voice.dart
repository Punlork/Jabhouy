import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// A speech model that runs on the phone, without internet.
enum OfflineModel {
  kiri('Kiri', 27),
  tiny('TinyASR', 32);

  const OfflineModel(this.label, this.megabytes);

  final String label;

  /// What it takes to download, and on the phone after that.
  final int megabytes;
}

/// Where a model is: still to be downloaded, on its way, or on the phone.
sealed class OfflineModelState {
  const OfflineModelState();
}

final class ModelMissing extends OfflineModelState {
  const ModelMissing({this.failed = false});

  /// The last download stopped halfway; the next one goes on from there.
  final bool failed;
}

final class ModelDownloading extends OfflineModelState {
  const ModelDownloading(this.done);

  /// 0 to 1.
  final double done;
}

/// Not built for this phone's processor, so it is not offered.
final class ModelUnsupported extends OfflineModelState {
  const ModelUnsupported();
}

final class ModelReady extends OfflineModelState {
  const ModelReady();
}

/// Android's side is OfflineVoice.kt. Null in [state]: not known yet.
class OfflineVoice extends ChangeNotifier {
  OfflineVoice._() {
    _channel.setMethodCallHandler(_event);
  }

  @visibleForTesting
  factory OfflineVoice.forTest() = OfflineVoice._;

  /// One for the app: a download goes on when the chat is closed.
  static final instance = OfflineVoice._();

  static const _channel = MethodChannel('jabhouy/offline_voice');

  /// Names of the shop's customers and items, the most likely first: TinyASR
  /// writes them right more often when it knows them.
  List<String> names = const [];

  final _states = <OfflineModel, OfflineModelState>{};

  OfflineModelState? state(OfflineModel model) => _states[model];

  bool get downloading => _states.values.any((s) => s is ModelDownloading);

  void _set(OfflineModel model, OfflineModelState state) {
    _states[model] = state;
    notifyListeners();
  }

  Future<void> _event(MethodCall call) async {
    final args = call.arguments as Map<Object?, Object?>;
    final model = OfflineModel.values.asNameMap()[args['model']];
    if (call.method != 'progress' || model == null) return;
    // A late one, after the download ended.
    if (_states[model] is! ModelDownloading) return;
    _set(model, ModelDownloading(args['value']! as double));
  }

  Future<T?> _call<T>(
    String method,
    OfflineModel model, [
    Map<String, Object> more = const {},
  ]) => _channel.invokeMethod<T>(method, {'model': model.name, ...more});

  Future<bool> _runs(OfflineModel model) async =>
      await _call<bool>('runs', model) ?? true;

  /// The seller picked [model]: looks whether it is here, and gets it ready
  /// so the first words do not wait for it.
  Future<void> pick(OfflineModel model) async {
    if (_states[model] is ModelDownloading) return;
    if (!await _runs(model)) return _set(model, const ModelUnsupported());
    final ready = await _call<bool>('ready', model) ?? false;
    final before = _states[model];
    _set(
      model,
      ready
          ? const ModelReady()
          : before is ModelMissing
          ? before
          : const ModelMissing(),
    );
    if (ready) await _load(model);
  }

  /// Which models are on the phone, without getting any ready.
  Future<void> look([List<OfflineModel> models = OfflineModel.values]) async {
    for (final model in models) {
      if (_states[model] != null) continue;
      if (!await _runs(model)) {
        _set(model, const ModelUnsupported());
        continue;
      }
      final ready = await _call<bool>('ready', model) ?? false;
      if (_states[model] == null) {
        _set(model, ready ? const ModelReady() : const ModelMissing());
      }
    }
  }

  Future<void> _load(OfflineModel model) async {
    try {
      await _call<bool>('load', model);
    } on PlatformException {
      // Writing tries again, and tells the seller when it fails.
    }
  }

  Future<void> download(OfflineModel model) async {
    if (downloading) return;
    _set(model, const ModelDownloading(0));
    try {
      final done = await _call<bool>('download', model) ?? false;
      _set(model, done ? const ModelReady() : const ModelMissing());
      if (done) await _load(model);
    } on PlatformException {
      _set(model, const ModelMissing(failed: true));
    }
  }

  Future<void> cancelDownload(OfflineModel model) =>
      _call<void>('cancelDownload', model);

  Future<void> remove(OfflineModel model) async {
    await _call<void>('remove', model);
    _set(model, const ModelMissing());
  }

  /// The next piece of what is said, 16 kHz mono in 16 bits: all words so
  /// far. [first] starts anew.
  Future<String> hear(
    OfflineModel model,
    Uint8List sound, {
    required bool first,
  }) async =>
      await _call<String>('hear', model, {
        'sound': sound,
        'first': first,
        if (first) 'names': namesToHear(names),
      }) ??
      '';

  /// All words, after the last piece.
  Future<String> finish(OfflineModel model) async =>
      await _call<String>('finish', model) ?? '';

  Future<void> forget(OfflineModel model) => _call<void>('forget', model);
}

/// The first 64 of [names] in Khmer letters, which is all TinyASR takes; it
/// writes Khmer, so a name in Latin letters is no help.
@visibleForTesting
List<String> namesToHear(List<String> names) => {
  for (final name in names)
    if (name.contains(RegExp('[\u1780-\u17B3]')))
      name.replaceAll('\u200B', '').replaceAll(RegExp(r'\s+'), ' ').trim(),
}.take(64).toList();
