import 'package:package_info_plus/package_info_plus.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';

/// The installed version, as `1.0.38+46`, followed by ` · patch 2` when this
/// install runs a Shorebird patch.
///
/// A patch keeps its release's version and build number, so the patch number
/// is what tells two installs of 1.0.38+46 apart. Builds without the
/// Shorebird engine (`flutter run`, tests, dev APKs) show the version alone.
Future<String> readAppVersion({ShorebirdUpdater? updater}) async {
  final info = await PackageInfo.fromPlatform();
  final version = '${info.version}+${info.buildNumber}';
  final shorebird = updater ?? ShorebirdUpdater();
  if (!shorebird.isAvailable) return version;
  try {
    final patch = await shorebird.readCurrentPatch();
    return patch == null ? version : '$version · patch ${patch.number}';
  } on ReadPatchException {
    return version;
  }
}
