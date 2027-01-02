/// A feature that can be switched off without deleting its code.
///
/// Adding one is three edits: a value here, a case in
/// [BuildTimeFeatureFlags.isEnabled] (the compiler refuses to build until
/// it exists), and a key in every `config/features/<flavor>.json`.
enum Feature {
  /// Bank-notification capture: the Income tab, the main/sub device role,
  /// notification diagnostics, and the Android notification listener.
  income,

  /// Saves return after the local write, and lists read only from Drift
  /// while the sync engine pushes and pulls in the background.
  /// docs/OFFLINE_SYNC.md.
  backgroundSync,

  /// The App diagnostics page and the income diagnostics behind it.
  diagnostics,

  /// "Continue with Google" on the sign-in page.
  googleSignIn,

  /// The signed-in user's Shops come from the API's `GET /me` instead of a
  /// fake one-shop answer. Off until jabhouy-api's shop setup is live.
  /// Rows written under the fake shop id do not sync after switching; the
  /// release clean start wipes them anyway.
  serverShops,

  /// Barcode scanning: Home's scan button, the scan result, and the price
  /// row's barcode button (decision 44). Off until proven on a real phone.
  barcodeScan,

  /// Mic buttons on free-text fields and the voice sheet (decision 44).
  /// Off until Khmer dictation is proven on a real Android phone.
  voiceInput,

  /// Shop-scoped writes go to the API's user-scoped `/items`, `/credits`
  /// routes instead of the in-memory stand-in, and nothing is pulled. For
  /// running the app against a local API before `/shops/:id/…` exists.
  userScopedApi,

  /// The Notebook tab: paper pages, quick capture, kinds (layout ច,
  /// capture ឃ). Local only until jabhouy-api has a notebook route.
  notebook,

  /// Note kinds in the Notebook: the kind chips, the save sheet and the
  /// kind under each note. Off: one tap saves a plain note now, and every
  /// note shows as a note. The data keeps its kind either way.
  notebookKinds,

  /// A customer on a note: the picker on the write page, the name on the
  /// page, search by it. Off in production until jabhouy-api stores
  /// `customerId` on notes; before that it stays on the phone it was
  /// written on.
  notebookCustomer,

  /// Ask Jabhouy: the centre mic button and its chat with the assistant
  /// server (`ASSISTANT_URL`; without it the button stays hidden). Off in
  /// production until the server is ready for every shop.
  assistant,

  /// TinyASR for every mic field: Khmer speech written down on the phone,
  /// without internet, once its model is downloaded. Until then, and where
  /// it cannot run, the phone's own engine listens. Needs [voiceInput].
  tinyMic,

  /// Kiri next to TinyASR in Ask Jabhouy, and the mic test, to compare. Brings a large native library, so
  /// build.gradle leaves it out when it is off.
  offlineVoice,
}

/// Answers whether a [Feature] is on.
///
/// Everything asks this interface, never `bool.fromEnvironment` directly,
/// so moving a flag to a runtime source such as Remote Config is a new
/// implementation registered in DI, not a hunt through call sites.
// ignore: one_member_abstracts — the seam is the point, not the member count.
abstract interface class FeatureFlags {
  bool isEnabled(Feature feature);
}

/// Flags fixed when the app is built, from `--dart-define-from-file`.
///
/// A missing define reads as `false`: a build that forgot its config file
/// hides unfinished work instead of shipping it.
final class BuildTimeFeatureFlags implements FeatureFlags {
  const BuildTimeFeatureFlags();

  @override
  bool isEnabled(Feature feature) => switch (feature) {
    // `bool.fromEnvironment` only works as a `const` with a literal
    // key, which is why each feature needs its own case.
    Feature.income => const bool.fromEnvironment('FEATURE_INCOME'),
    Feature.backgroundSync => const bool.fromEnvironment(
      'FEATURE_BACKGROUND_SYNC',
    ),
    Feature.diagnostics => const bool.fromEnvironment('FEATURE_DIAGNOSTICS'),
    Feature.googleSignIn => const bool.fromEnvironment(
      'FEATURE_GOOGLE_SIGN_IN',
    ),
    Feature.serverShops => const bool.fromEnvironment('FEATURE_SERVER_SHOPS'),
    Feature.barcodeScan => const bool.fromEnvironment('FEATURE_BARCODE_SCAN'),
    Feature.voiceInput => const bool.fromEnvironment('FEATURE_VOICE_INPUT'),
    Feature.userScopedApi => const bool.fromEnvironment(
      'FEATURE_USER_SCOPED_API',
    ),
    Feature.notebook => const bool.fromEnvironment('FEATURE_NOTEBOOK'),
    Feature.notebookKinds => const bool.fromEnvironment(
      'FEATURE_NOTEBOOK_KINDS',
    ),
    Feature.notebookCustomer => const bool.fromEnvironment(
      'FEATURE_NOTEBOOK_CUSTOMER',
    ),
    Feature.assistant => const bool.fromEnvironment('FEATURE_ASSISTANT'),
    Feature.tinyMic => const bool.fromEnvironment('FEATURE_TINY_MIC'),
    Feature.offlineVoice => const bool.fromEnvironment('FEATURE_OFFLINE_VOICE'),
  };
}

/// Flags given as a set, for tests and for previewing a combination.
final class FixedFeatureFlags implements FeatureFlags {
  const FixedFeatureFlags(this.enabled);

  /// Every feature on, which is what development builds ship.
  FixedFeatureFlags.all() : enabled = Feature.values.toSet();

  final Set<Feature> enabled;

  @override
  bool isEnabled(Feature feature) => enabled.contains(feature);
}
