# Shorebird code push

Shorebird lets a Dart-only fix reach installed copies of Jabhouy without a new
Google Play release. The app checks for a patch when it starts, downloads it in
the background, and runs it from the next start.

## What a patch can and cannot change

A patch replaces Dart code only. These still need a normal release:

- Kotlin, including the `NotificationListenerService` behind income tracking and
  its `MethodChannel`/`EventChannel` bridge
- `AndroidManifest.xml`, permissions and Gradle changes
- adding or upgrading a plugin with native code
- a Flutter upgrade (`.fvmrc`)
- a feature flag change. Flags are `--dart-define-from-file` values compiled
  into the release, and the patch must use the same ones. `FEATURE_INCOME` also
  decides which manifest overlay Gradle applies, so it is native in any case
- a new version or build number in `pubspec.yaml`: each one is a new release,
  and patches only apply to the release they were made for

Builds made with plain `flutter build` never receive patches. Only the AAB and
APK that `shorebird release` produced do.

## One-time setup

These need the owner's own Shorebird account, so they are not automated.

1. Create a Shorebird account at https://console.shorebird.dev. The free Hobby
   plan is enough for this app.
2. Install the CLI and sign in: `shorebird login`.
3. On this branch, run `shorebird init`. With the `development` and
   `production` flavors it creates one Shorebird app per flavor, writes
   `shorebird.yaml`, and adds it to the `assets` in `pubspec.yaml`. Check the
   diff and commit both files. The app IDs are not secrets.
4. In the Shorebird Console, open Settings › Service accounts, create one with
   the Developer role, and create an API key. Tokens from `shorebird login:ci`
   stopped working on October 1, 2026.
5. In GitHub, add the key as the repository secret `SHOREBIRD_TOKEN`.
6. Bump `version` in `pubspec.yaml` (1.0.37+45 is already on Play).
7. In GitHub, set the repository variable `SHOREBIRD_ENABLED` to `true`
   (Settings › Secrets and variables › Actions › Variables).

Until step 7, `prod-release.yaml` builds exactly as before.

## Releasing

With `SHOREBIRD_ENABLED=true`, a merge to `main` runs `shorebird release
android` with the production flavor, `lib/main_production.dart` and
`config/features/production.json`, on the Flutter version in `.fvmrc`. It then
checks that `.env` is inside the AAB and the APK, uploads the AAB to Play
internal testing with `fastlane upload_internal`, and attaches the APK to the
GitHub release.

The `.env` check is there because `.env` is a dotfile asset, and Shorebird's
release notes record Android builds that left dotfile assets out (fixed in
their Flutter 3.50.1 engine). Without it the app cannot load its config.

## Patching

1. Put the Dart fix on a branch.
2. Actions › Shorebird patch › Run workflow, on that branch. Enter the release
   it fixes (for example `1.0.38+46`) and a track.
3. `staging` reaches only devices you preview on. `stable` reaches everyone on
   that release.

A patch keeps the release's version and build number. To tell patches apart:

- Settings shows the patch next to the version, for example
  `v1.0.38+46 · patch 2`. A build without a patch shows the version alone.
- The workflow tags the commit it patched from as `v1.0.38-patch2`, so
  `git show v1.0.38-patch2` is the code that patch shipped. Patch numbers
  count up per release across tracks, so a staging patch and the stable one
  after it have different numbers.

From a computer instead:

```bash
shorebird patch android --flavor production --target lib/main_production.dart \
  --release-version 1.0.38+46 --track staging \
  --dart-define-from-file=config/features/production.json
```

If the CLI reports native or asset differences, the change needs a release.

## Checking and rolling back

```bash
shorebird preview --flavor production --release-version 1.0.38+46 --track staging
shorebird patches list       # patch numbers and their tracks
shorebird patches rollback   # or Roll back on the patch in the Console
```

`shorebird patches <command> --help` lists the flags for choosing the app and
release.

A patch that crashes while it loads at launch is rolled back on the device by
the Shorebird engine.

## Test plan for the first run

1. Finish the one-time setup and merge, so CI makes the first Shorebird release.
2. Install that build from Play internal testing on a real phone. Note the
   version shown in the app.
3. Make a visible Dart-only change, such as a label on the settings screen.
4. Run the Shorebird patch workflow with track `staging`, then
   `shorebird preview ... --track staging` with the phone on USB. Confirm the
   change shows after one restart.
5. Run it again with track `stable`, or promote the patch in the Console. Open
   the Play-installed app, close it, open it again, and confirm the change.
6. Roll the patch back. Restart the app twice and confirm the old label is
   back.
7. Try a change Shorebird must refuse, such as a line of Kotlin, and confirm
   the patch workflow fails with a native difference instead of shipping.
