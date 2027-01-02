import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:jabhouy/app/injection/dependency_injection.dart';
import 'package:jabhouy/app/voice/field_speech_service.dart';
import 'package:jabhouy/app/voice/voice_model_sheet.dart';
import 'package:jabhouy/assistant/assistant.dart';
import 'package:jabhouy/credit/credit.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_shop/jabhouy_shop.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// TinyASR for the mic fields, or null where it is off.
OfflineVoice? get fieldVoice =>
    defaultTargetPlatform == TargetPlatform.android &&
        getIt<FeatureFlags>().isEnabled(Feature.tinyMic) &&
        getIt<FeatureFlags>().isEnabled(Feature.voiceInput)
    ? OfflineVoice.instance
    : null;

/// The mic of every text field below: one engine and one voice bar.
class AppVoiceScope extends StatefulWidget {
  const AppVoiceScope({required this.child, super.key});

  final Widget child;

  @override
  State<AppVoiceScope> createState() => _AppVoiceScopeState();
}

class _AppVoiceScopeState extends State<AppVoiceScope> {
  static const _askedKey = 'voiceModelAsked';

  final _offline = fieldVoice;
  final _language = getIt<VoiceLanguage>();
  Timer? _load;

  bool get _ready => _offline?.state(OfflineModel.tiny) is ModelReady;

  late final _service = FieldSpeechService(
    phone: DeviceSpeechService(),
    tiny: switch (_offline) {
      final offline? => LiveSpeechService(
        hear: (sound, {required first}) =>
            offline.hear(OfflineModel.tiny, sound, first: first),
        finish: () => offline.finish(OfflineModel.tiny),
        forget: () => offline.forget(OfflineModel.tiny),
      ),
      null => null,
    },
    language: _language,
    tinyReady: () => _ready,
    learnNames: _learnNames,
  );

  @override
  void initState() {
    super.initState();
    if (_offline case final offline?) {
      unawaited(_getReady(offline));
    }
  }

  /// Loads the model, where it is on the phone, before the first tap: else
  /// the first words of the day wait for it. Not while the app itself starts.
  Future<void> _getReady(OfflineVoice offline) async {
    await offline.look(const [OfflineModel.tiny]);
    if (!mounted || !_ready) return;
    _load = Timer(
      const Duration(seconds: 2),
      () => unawaited(offline.pick(OfflineModel.tiny)),
    );
  }

  @override
  void dispose() {
    _load?.cancel();
    super.dispose();
  }

  Future<void> _learnNames() async {
    try {
      _offline?.names = await shopNames(
        getIt<CreditRepository>(),
        getIt<ItemRepository>(),
      );
    } on Exception {
      // It writes without them too.
    }
  }

  /// Offers the model once, at the first tap. Later it is in the settings.
  Future<bool> _beforeStart(BuildContext context) async {
    final offline = _offline;
    final prefs = getIt<SharedPreferences>();
    if (offline == null ||
        _language.value != VoiceLanguage.khmer ||
        offline.state(OfflineModel.tiny) is! ModelMissing ||
        (prefs.getBool(_askedKey) ?? false)) {
      return true;
    }
    await showVoiceModelSheet(context, offline);
    await prefs.setBool(_askedKey, true);
    // "Later": the phone's own engine, as the tap asked for.
    return offline.state(OfflineModel.tiny) is ModelMissing;
  }

  @override
  Widget build(BuildContext context) => VoiceScope(
    service: _service,
    language: _language,
    panel: true,
    numbers: writeFieldNumbers,
    beforeStart: _beforeStart,
    child: widget.child,
  );
}
