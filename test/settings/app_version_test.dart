import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy/settings/settings.dart';
import 'package:mocktail/mocktail.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shorebird_code_push/shorebird_code_push.dart';

class _Updater extends Mock implements ShorebirdUpdater {}

void main() {
  late _Updater updater;

  setUp(() {
    PackageInfo.setMockInitialValues(
      appName: 'Jabhouy',
      packageName: 'com.pl.shop.management',
      version: '1.0.38',
      buildNumber: '46',
      buildSignature: '',
    );
    updater = _Updater();
    when(() => updater.isAvailable).thenReturn(true);
  });

  test('adds the patch number when the install runs a patch', () async {
    when(updater.readCurrentPatch)
        .thenAnswer((_) async => const Patch(number: 2));
    expect(await readAppVersion(updater: updater), '1.0.38+46 · patch 2');
  });

  test('shows the version alone on the release with no patch', () async {
    when(updater.readCurrentPatch).thenAnswer((_) async => null);
    expect(await readAppVersion(updater: updater), '1.0.38+46');
  });

  test('shows the version alone without the Shorebird engine', () async {
    when(() => updater.isAvailable).thenReturn(false);
    expect(await readAppVersion(updater: updater), '1.0.38+46');
    verifyNever(updater.readCurrentPatch);
  });

  test('shows the version alone when the patch cannot be read', () async {
    when(updater.readCurrentPatch)
        .thenThrow(const ReadPatchException(message: 'locked'));
    expect(await readAppVersion(updater: updater), '1.0.38+46');
  });

  test('works with the real updater in a build without Shorebird', () async {
    expect(await readAppVersion(), '1.0.38+46');
  });
}
