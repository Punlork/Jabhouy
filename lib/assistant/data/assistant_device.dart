import 'dart:io';

import 'package:flutter/services.dart';

/// Whether this phone can run the on-phone model, and why not.
enum AssistantSupport {
  supported,

  /// Android 10 or older: LiteRT-LM needs Android 11 (API 30).
  oldAndroid,

  /// Not a 64-bit ARM phone.
  notArm64,

  /// Under about 4 GB of RAM: Gemma 4 E2B needs 0.7 to 1.7 GB of its own.
  lowMemory,

  /// Only Android for now; iOS needs its own setup first.
  otherPlatform,
}

/// Minimum total RAM to offer the model. A guess from Google's figures
/// (1.7 GB peak on CPU) plus the rest of the phone; adjust after the
/// first real cheap-phone test.
const minRamMbForAssistant = 3500;

/// Asks Android once, through `MainActivity`'s `jabhouy/assistant/device`
/// channel, so the app keeps its low minSdk and just hides the button.
class AssistantDevice {
  AssistantDevice({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('jabhouy/assistant/device');

  final MethodChannel _channel;
  AssistantSupport? _support;

  Future<AssistantSupport> support() async {
    if (_support case final known?) return known;
    if (!Platform.isAndroid) return _support = AssistantSupport.otherPlatform;
    try {
      final info =
          await _channel.invokeMapMethod<String, Object?>('deviceInfo') ??
          const {};
      final sdk = (info['sdkInt'] as int?) ?? 0;
      final abis = [
        for (final a in (info['abis'] as List<Object?>?) ?? const []) '$a',
      ];
      final ram = (info['totalRamMb'] as int?) ?? 0;
      // The ABI the app runs as, not just what the device lists: an x86_64
      // emulator or Chromebook also lists arm64-v8a (translation), but an
      // x86_64 install can't load LiteRT-LM, which ships arm64 only.
      final appAbi = info['appAbi'] as String?;
      final runsArm64 = appAbi != null
          ? appAbi == 'arm64'
          : abis.firstOrNull == 'arm64-v8a';
      return _support = switch (true) {
        _ when sdk < 30 => AssistantSupport.oldAndroid,
        _ when !runsArm64 => AssistantSupport.notArm64,
        _ when ram < minRamMbForAssistant => AssistantSupport.lowMemory,
        _ => AssistantSupport.supported,
      };
    } on PlatformException {
      return _support = AssistantSupport.otherPlatform;
    } on MissingPluginException {
      return _support = AssistantSupport.otherPlatform;
    }
  }
}
