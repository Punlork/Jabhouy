# Jabhouy architecture

**Status:** Implemented
**Author:** Punlork
**Updated:** 2026-09-28

## Summary

Jabhouy is a pub workspace: a Flutter app shell in `lib/` and six packages under `packages/`.
Every write lands in the local Drift database first and reaches the server through one queue, the outbox, which a pure-Dart engine drains.
A row describes what the seller sees and a queued job describes what the server has not heard yet, and the two are separate tables.
That separation is the decision everything else here serves: it is what lets a failed write retry, keep its reason, and wait for the row it depends on.

This file describes the system as built.
Why it took this shape, and what it cost to get here, is in [the restructure record](docs/ARCHITECTURE_RESTRUCTURE.md).

## Packages and what may import what

```mermaid
graph TD
  app["jabhouy (app shell, lib/)"]
  shop[jabhouy_shop]
  assistant[jabhouy_assistant]
  sync[jabhouy_sync]
  net[jabhouy_net]
  ui[jabhouy_ui]
  l10n[jabhouy_l10n]
  core[jabhouy_core]

  app --> shop & sync & net & ui & l10n & core & assistant
  assistant --> core
  shop --> sync & net & ui & l10n & core
  sync --> core
  net --> ui & core
  ui --> l10n
```

| Package | Holds | Flutter |
| --- | --- | --- |
| `jabhouy_core` | Drift schema (`AppDatabase`, schema 8), `Result`/`AppException`, `SyncStatus`, the outbox table, route names, `FeatureFlags`, `toIsoDate` | No |
| `jabhouy_sync` | `SyncEngine`, `BackoffPolicy`, the `FeatureSyncAdapter` port and `AdapterSyncTransport` | No |
| `jabhouy_net` | `ApiService`, `BaseService`, connectivity, request inspection | Yes |
| `jabhouy_ui` | Theme, assets, shared widgets, `TabScrollManager`, `UploadBloc` | Yes |
| `jabhouy_l10n` | The ARB catalog (English, Khmer) and `context.l10n` | Yes |
| `jabhouy_shop` | The shop and category feature, the one feature extracted as a package | Yes |
| `jabhouy_assistant` | Ask Jabhouy's tools, prompt, model interface and the 50-command test-set grader; the app's `lib/assistant/` adds the screens, the on-phone model and the wiring to its repositories | No |

Edges come from each package's `pubspec.yaml`.
No package imports `package:jabhouy/`; workspace members share one package config, so the pubspec cannot enforce that, and `test/architecture/package_independence_test.dart` does.
`jabhouy_core` and `jabhouy_sync` have no Flutter dependency and run their tests under `dart test`.

The other features — auth, credit, home, income, profile, settings — stay folders in `lib/`.
Shop is a package as an experiment; the three shared packages beside it exist because each was the only way out of an import cycle, as the restructure record explains.

## Layers inside a feature

```text
<feature>/
├── ui/      bloc, pages, widgets
├── data/    repository interface and implementation, db/ (Drift DAO), api/ (HTTP), the sync adapter
└── logic/   use cases, only where a feature earns them
```

A bloc depends on a repository, or on a use case where one exists, and never on a Drift table or `ApiService`.
`logic/` imports no Flutter and no Drift, and `test/architecture/logic_layer_test.dart` walks the import closure of every `logic/` file to hold it to that.

Two features have a `logic/` folder:

| Feature | Use case | Why it earned one |
| --- | --- | --- |
| credit | `credit_money.dart` (pure rules, not a use case) | The rate snapshot, per-line rounding and the summary, which the server must repeat |
| income | `PullRemoteNotificationsUseCase` | Fingerprint deduplication and main-device gating |

Everywhere else the repository is the seam.

## How an edit reaches the server

The seller edits a Credit while offline, then walks back into coverage.

| Step | What happens | Where |
| --- | --- | --- |
| 1 | The form's `save` calls `CreditRepository.saveCredit` | `credit_form_cubit.dart` |
| 2 | The repository writes the row and its items to Drift in one transaction and enqueues an `update` job, folded into any job already waiting for that row | `credit_repository.dart` |
| 3 | Offline, nothing drains; the list already shows the edit, read from Drift | — |
| 4 | Connectivity returns; `SyncCoordinator` asks the engine to drain | `SyncCoordinator` |
| 5 | The engine picks due jobs whose dependency has cleared, oldest first: the Customer before its Credit | `SyncEngine.dueEntries` |
| 6 | `CreditSyncAdapter` re-reads the row, builds the body and calls `ShopSyncApi.put` | `credit_sync.dart` |
| 7 | The server accepts; the job is deleted. The row's `seq` arrives with the next `/changes` pull | `SyncEngine.pullShop` |

Online, step 4 happens at once: each write requests a drain straight after enqueueing when `isOnline` is true.

Step 6 re-reads the row on every attempt, so a job carries no stale body: fix the code that builds it, and the queued job goes through on the next drain.
The same fact makes pulls dangerous, so a pull skips any row with a job still queued (`AppDatabase.queuedLocalIds`): writing the server's older copy there would make the job send it.

Each push ends in one of these outcomes (a Shop-scoped write can also be dropped by a 403 or 409, below):

| Outcome | Engine does | Example |
| --- | --- | --- |
| Succeeded | Deletes the job | `200` |
| Retryable | Keeps it, records `lastError`, pushes `nextAttemptAt` back 10s, 20s, 40s … up to 30 minutes | `5xx`, `408`, `429`, no status |
| Rejected | Keeps it with `lastError` and parks it until the next launch, which calls `releaseRejected()` | `400` validation error |

The backoff numbers are `BackoffPolicy`'s defaults (base 5s, cap 30 min) doubled from the first retry, because `_reschedule` passes `attemptCount + 1`.
A job whose `dependsOnLocalId` is still queued waits, which is what stops a shop item reaching the server before the offline-created category it is filed under.

Adding a synced entity means a `SyncEntityType` value, a DAO, a `FeatureSyncAdapter`, and a line in the `AdapterSyncTransport` list in `lib/app/injection/dependency_injection.dart`.

## With background sync on

`Feature.backgroundSync` is on in every flavor as of 1.0.21; [the plan](docs/OFFLINE_SYNC.md) has the rollout and the one-line rollback.
With it on, the table above changes in three places:

- **A save returns at step 2.** `_settle` calls `SyncEngine.requestSync()` and returns the local row; the list redraws from Drift when the push lands. No overlay shows.
- **Screens never fetch.** Search, filter and scroll re-point the Drift watch. `SyncCoordinator` pulls after sign-in, on app resume and on reconnect, and pull-to-refresh forces one list, its spinner lasting as long as the pull; the engine's 15-minute window caps each list at one download per window, and pull requests that arrive while one waits fold into it, with a 10-second floor on forced pulls.
- **The seller sees sync state** in a pill above home's bottom bar (`SyncIndicator`) and an icon on each pending or failed row (`SyncStateIcon`), in place of the per-list banners.

A pull downloads a whole list (`fetchEveryPage`) and deletes local rows the server no longer has, but only when the list is provably complete, the row has a positive id, and it has no queued job.
Drains and pulls run behind one lock in the engine, because a create landing mid-pull would be missing from the downloaded list and deleted.

## Shop data: `/changes`

Items, categories, settings, Customers and Credits (the redesign tables) sync through a `ShopSyncApi`, one seam registered in `lib/app/injection/dependency_injection.dart`: `changes`, `put`, `delete`. Until jabhouy-api's shop routes are live it is `InMemoryShopSyncApi`; going live is registering an HTTP implementation there.
`SyncEngine.pullShop` pages from the Shop's own cursor (`shop_sync_cursors`) until `hasMore` ends, applies each page through the feature's `ChangeApplier` and moves the cursor in the same transaction. Rows with a queued job are skipped, and a tombstone hides the row.
A 403 `forbidden_role` or a 409 drops the job (never retried), shows `syncNoPermission` for the first, and re-reads the whole Shop from seq 0, because the pull had skipped the queued row. A 403 `not_member` wipes that Shop's rows (`AppDatabase.wipeShop`).
`ShopScope.syncs` is false for the stand-in Shop, so nothing is queued or pulled until `/me` is live.

## Switching a feature off for a release

`FeatureFlags` in `jabhouy_core` answers `isEnabled(Feature)`.
The build-time implementation reads `--dart-define-from-file=config/features/<flavor>.json`, and a missing define reads as off.
Every call site asks the interface, so a runtime source such as Remote Config is one new class registered in DI.

Gradle decodes the same defines, so one JSON file drives both Dart and the Android manifest.

Income is off in production.
With it off, home shows two tabs, `IncomeBloc` is never created (and it is the only caller of `IncomeService.initialize`, which starts capture), settings hides the device-role card, the income diagnostics route redirects home, and `BankNotificationListenerService` is not in the manifest at all: Gradle merges `src/noIncome/AndroidManifest.xml`, which removes it. Disabling it was not enough, because Google Play reviews the declared manifest and blocked 1.0.21 for the listener.
The income sync adapter stays registered, because the engine rejects a job with no adapter for good.

Adding a flag is a `Feature` value, a case in `BuildTimeFeatureFlags.isEnabled` that the compiler demands, and a key in each flavor file.

## Generated code

Two generators run through `build_runner`: Drift for the schema in `jabhouy_core`, and `copy_with_extension` for `copyWith` on 13 models and bloc states.
`dart run melos run gen` runs both wherever they are dependencies, and the output is committed because the CI check job does not generate.

Generated `copyWith` sets a nullable field when handed `null` and keeps it only when the argument is left out.
The analyzer reads the generated interface and calls `syncMessage: null` redundant; it is not, and removing it leaves the old banner on screen.

## What holds the rules

| Rule | Held by |
| --- | --- |
| No package imports the app | `test/architecture/package_independence_test.dart` |
| `logic/` has no Flutter or Drift, however indirectly | `test/architecture/logic_layer_test.dart` |
| Core and sync stay pure Dart | Their tests run under `dart test`, which has no Flutter binding |
| Analyze and every suite pass before a release | The `check` job in `.github/workflows/prod-release.yaml`, which the release job `needs` |

## Known gaps

- **Local ids can collide.** Four repositories mint offline ids as `-(millis % 1000000)`, which repeats every 16.7 minutes; the UUID `localId` column the plan called for is not built.
- **Clock skew decides conflicts.** Server-timestamp last-write-wins needs a server-side ordering decision nobody has made.
- **No routing tests.** `app_routes.dart` and its `redirect` are verified by running the app.
- **Migration tests are hand-built.** `packages/jabhouy_core/test/migration_test.dart` covers 7 → 8 by building a schema-7 file; there are no committed snapshots, so earlier steps are untested.
- **`ApiResponse` survives** in auth, profile and one file in `lib/app`; the layered features speak `Result`.
- **Patrol commands do not pass a flag file,** so a Patrol run builds with every feature off.

## Further reading

- [The restructure record](docs/ARCHITECTURE_RESTRUCTURE.md): the defects that motivated this shape, the alternatives, and what each phase cost
- [Income sync and device roles](docs/FIREBASE_INCOME_SYNC.md)
- [CI/CD setup](docs/CI_CD_SETUP.md)
