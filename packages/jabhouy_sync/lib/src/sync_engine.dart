import 'dart:async';

import 'package:drift/drift.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_sync/src/backoff.dart';
import 'package:jabhouy_sync/src/feature_pull_adapter.dart';
import 'package:jabhouy_sync/src/shop_api.dart';
import 'package:jabhouy_sync/src/transport.dart';

/// Something the seller should be told about, from a server rule.
enum SyncNotice {
  /// A queued write was refused: the role no longer allows it
  /// (`syncNoPermission`). The phone now shows the server's copy.
  noPermission,

  /// The Member was removed from the Shop; its data left the phone.
  shopRemoved,
}

/// What the engine is doing, for the sync indicator.
///
/// Whether the device is offline is the app's to know, not the engine's;
/// the indicator combines the two.
class SyncActivity {
  const SyncActivity({
    this.pushing = false,
    this.waiting = 0,
    this.failing = 0,
  });

  /// A drain is running.
  final bool pushing;

  /// Jobs still in the outbox, failing ones included.
  final int waiting;

  /// Jobs whose last attempt failed: retrying, or rejected until relaunch.
  final int failing;

  bool _sameAs(SyncActivity other) =>
      other.pushing == pushing &&
      other.waiting == waiting &&
      other.failing == failing;

  @override
  String toString() =>
      'SyncActivity(pushing: $pushing, waiting: $waiting, failing: $failing)';
}

/// Which lists a pull covers: some forced, some only if stale.
///
/// Requests that arrive while a pull waits fold into it, so they are kept
/// as sets that union cleanly, rather than one `force` flag that would
/// turn a stale check of every list into a forced download of every list.
class _PullRequest {
  _PullRequest({required this.forced, required this.ifStale});

  final Set<SyncEntityType> forced;
  final Set<SyncEntityType> ifStale;

  _PullRequest merge(_PullRequest other) => _PullRequest(
        forced: {...forced, ...other.forced},
        ifStale: {...ifStale, ...other.ifStale},
      );
}

/// When a rejected job is next due: never, until [SyncEngine.releaseRejected].
///
/// The server refused these bytes, so sending them again on every drain
/// only repeats the refusal; a new build may fix what built them.
final _parked = DateTime(9999);

/// Drains the outbox.
///
/// Generalises `firebase_income_sync_service.dart`, the one sync path in the
/// app that does not lose writes, and adds the three things it lacked:
/// backoff, dependency ordering, and a checked delete result.
class SyncEngine {
  SyncEngine({
    required AppDatabase database,
    required SyncTransport transport,
    this.backoff = const BackoffPolicy(),
    SyncDiagnostics diagnostics = const NoopSyncDiagnostics(),
    DateTime Function() clock = DateTime.now,
    int recentKeyLimit = 200,
    List<FeaturePullAdapter> pullAdapters = const [],
    this.pullInterval = const Duration(minutes: 15),
    this.forcedPullFloor = const Duration(seconds: 10),
    ChangesSource? changesSource,
    List<ChangeApplier> changeAppliers = const [],
    this.changesPageSize = 200,
  })  : _db = database,
        _transport = transport,
        _pullAdapters = {
          for (final adapter in pullAdapters) adapter.entityType: adapter,
        },
        _changes = changesSource,
        _appliers = changeAppliers,
        _diagnostics = diagnostics,
        _clock = clock,
        _recentLimit = recentKeyLimit;

  final AppDatabase _db;
  final SyncTransport _transport;
  final SyncDiagnostics _diagnostics;
  final DateTime Function() _clock;
  final int _recentLimit;

  final BackoffPolicy backoff;

  final Map<SyncEntityType, FeaturePullAdapter> _pullAdapters;

  final ChangesSource? _changes;

  /// Applied in this order, so a parent (category) lands before its
  /// children (items).
  final List<ChangeApplier> _appliers;

  /// Rows asked of `/changes` per request.
  final int changesPageSize;

  final _notices = StreamController<SyncNotice>.broadcast();

  /// Server rules the seller should hear about.
  Stream<SyncNotice> get notices => _notices.stream;

  /// How long a pull stays fresh. One seller on usually one phone makes
  /// almost every change on this device, so this only bounds how old
  /// another device's edits can look.
  final Duration pullInterval;

  /// A forced pull of a list pulled this recently is skipped, so a seller
  /// swiping pull-to-refresh again and again downloads it once. Chosen,
  /// not measured.
  final Duration forcedPullFloor;

  /// The pull waiting its turn behind the lock, if any, and its future.
  /// A new request folds into it: at most one pull runs and one waits,
  /// however many are asked for.
  _PullRequest? _waitingPull;
  Future<void>? _waitingPullDone;

  /// Parents first, so a shop item's category and a loan's customer are
  /// already on the phone when the child arrives.
  static const _pullOrder = [
    SyncEntityType.category,
    SyncEntityType.customer,
    SyncEntityType.shopItem,
    SyncEntityType.loaner,
  ];

  /// The end of the queue of drains and pulls. Each waits for the one
  /// before it, so a pull never sees a half-finished push: a create that
  /// landed mid-pull would be missing from the list the pull downloaded,
  /// and the pull's delete step would remove it.
  Future<void> _tail = Future.value();

  Future<T> _exclusively<T>(Future<T> Function() body) {
    final next = _tail.then((_) => body());
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }

  /// Pushes in flight, keyed by idempotency key.
  ///
  /// Two drains racing on the same job join the same future instead of
  /// sending it twice, as `_inFlightNotificationSyncs` does for income.
  final Map<String, Future<SyncPushOutcome>> _inFlight = {};

  /// Keys that recently succeeded, oldest first.
  ///
  /// Bounded, like income's `_rememberSyncedFingerprint` at 200 entries: an
  /// unbounded set would grow for the life of the process.
  final _recentlySynced = <String>[];

  /// The drain in progress, if any. Only one runs at a time.
  Future<int>? _running;

  /// Set when a drain is asked for while one runs; the running one loops
  /// once more instead of a second starting beside it.
  var _again = false;

  final _activity = StreamController<SyncActivity>.broadcast();
  var _lastActivity = const SyncActivity();

  /// The current activity, then every change.
  Stream<SyncActivity> get activity async* {
    yield _lastActivity;
    yield* _activity.stream;
  }

  Future<void> _publish() async {
    final jobs = await _db.select(_db.outboxEntries).get();
    final next = SyncActivity(
      pushing: _running != null,
      waiting: jobs.length,
      failing: jobs.where((job) => job.lastError != null).length,
    );
    if (next._sameAs(_lastActivity)) return;
    _lastActivity = next;
    _activity.add(next);
  }

  /// Queues a write, or folds it into the job already waiting for that row.
  ///
  /// A second edit before the first reaches the server is still one push.
  Future<void> enqueue({
    required SyncEntityType entityType,
    required String localId,
    required SyncOperation operation,
    required String idempotencyKey,
    String? dependsOnLocalId,
  }) async {
    await _db.into(_db.outboxEntries).insert(
          OutboxEntriesCompanion.insert(
            entityType: entityType,
            localId: localId,
            operation: operation,
            idempotencyKey: idempotencyKey,
            dependsOnLocalId: Value(dependsOnLocalId),
            nextAttemptAt: Value(_clock()),
          ),
          // Fold into the job already waiting for this row. The default
          // conflict target is the primary key, which is not the constraint
          // that expresses "one live job per row".
          onConflict: DoUpdate<$OutboxEntriesTable, OutboxEntry>(
            (_) => OutboxEntriesCompanion(
              operation: Value(operation),
              idempotencyKey: Value(idempotencyKey),
              dependsOnLocalId: Value(dependsOnLocalId),
              // A fresh edit supersedes the old bytes, so the previous
              // failure and its schedule no longer apply.
              attemptCount: const Value(0),
              lastError: const Value(null),
              nextAttemptAt: Value(_clock()),
            ),
            target: [
              _db.outboxEntries.entityType,
              _db.outboxEntries.localId,
            ],
          ),
        );
    unawaited(_publish());
    _diagnostics.log(
      'enqueued',
      data: {
        'entityType': entityType.name,
        'localId': localId,
        'operation': operation.name,
      },
    );
  }

  /// Jobs that are due now and whose dependency has already cleared.
  Future<List<OutboxEntry>> dueEntries() async {
    final now = _clock();
    final due = await (_db.select(_db.outboxEntries)
          ..where((t) => t.nextAttemptAt.isSmallerOrEqualValue(now))
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();

    // A job whose dependency is still queued must not go first. This is the
    // defect where an item reached the server before its offline category.
    final queuedIds = (await _db.select(_db.outboxEntries).get())
        .map((e) => e.localId)
        .toSet();

    return due
        .where(
          (e) =>
              e.dependsOnLocalId == null ||
              !queuedIds.contains(e.dependsOnLocalId),
        )
        .toList();
  }

  /// Starts a drain without waiting for it: what a save calls.
  void requestSync() => unawaited(drain());

  /// Pushes due jobs until no further progress is possible.
  ///
  /// A call while a drain runs joins it and makes it loop once more, so a
  /// job queued mid-drain is not left behind and no job is pushed by two
  /// drains at once.
  Future<int> drain() {
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    return _running = _exclusively(_run);
  }

  Future<int> _run() async {
    var total = 0;
    try {
      unawaited(_publish());
      do {
        _again = false;
        total += await _drainOnce();
      } while (_again);
    } finally {
      // Cleared in the same step as the last `_again` check, so a call
      // cannot slip between them and be dropped.
      _running = null;
    }
    await _publish();
    return total;
  }

  /// Repeats because clearing a job makes anything that depended on it
  /// eligible: a category leaving the queue releases its shop items in the
  /// same drain rather than the next one. Each pass that clears nothing
  /// ends the loop, and jobs only ever leave the queue or are replaced by a
  /// write folded in mid-push, which is finite, so it terminates.
  Future<int> _drainOnce() async {
    var total = 0;
    while (true) {
      var cleared = 0;
      for (final entry in await dueEntries()) {
        if (await _push(entry)) cleared++;
      }
      if (cleared == 0) return total;
      total += cleared;
    }
  }

  /// Downloads every list that is stale, or every list at all with
  /// [force], optionally limited to [only]. Drains first, so the server
  /// has this phone's writes before it is asked for the list.
  Future<void> pull({bool force = false, Set<SyncEntityType>? only}) {
    final types = only ?? _pullAdapters.keys.toSet();
    final request = force
        ? _PullRequest(forced: types, ifStale: const {})
        : _PullRequest(forced: const {}, ifStale: types);

    final waiting = _waitingPull;
    if (waiting != null) {
      _waitingPull = waiting.merge(request);
      return _waitingPullDone!;
    }
    _waitingPull = request;
    return _waitingPullDone = _exclusively(() {
      // From here on, new requests queue a fresh pull behind this one.
      final taken = _waitingPull!;
      _waitingPull = null;
      _waitingPullDone = null;
      return _pull(taken);
    });
  }

  Future<void> _pull(_PullRequest request) async {
    await _drainOnce();
    unawaited(_publish());
    for (final type in _pullOrder) {
      final adapter = _pullAdapters[type];
      if (adapter == null) continue;
      final due = request.forced.contains(type)
          ? await _isOlderThan(type, forcedPullFloor)
          : request.ifStale.contains(type) &&
              await _isOlderThan(type, pullInterval);
      if (!due) continue;

      switch (await adapter.pullAll()) {
        case Ok():
          await _db.into(_db.syncCursors).insertOnConflictUpdate(
                SyncCursorsCompanion.insert(
                  entityType: type,
                  lastPulledAt: _clock(),
                ),
              );
          _diagnostics.log('pulled', data: {'entityType': type.name});
        case Err(:final error):
          // Not recorded as pulled, so the next trigger tries again.
          _diagnostics.log(
            'pull failed',
            data: {'entityType': type.name, 'error': error.message},
          );
      }
    }
  }

  /// Pulls [shopId]'s `/changes` from its saved cursor until the server
  /// says there is no more, applying each page and moving the cursor in
  /// one transaction, so a crash re-reads a page rather than skipping it.
  /// Drains first, so the server has this phone's writes. A no-op without
  /// a [ChangesSource].
  Future<void> pullShop(String shopId) => _exclusively(() async {
        final source = _changes;
        if (source == null) return;
        await _drainOnce();
        unawaited(_publish());
        for (var page = 0; page < _maxChangePages; page++) {
          final since = await _cursorOf(shopId);
          switch (await source.changes(
            shopId,
            since: since,
            limit: changesPageSize,
          )) {
            case Err(:final error):
              if (error is ShopApiException && error.code == 'not_member') {
                await _removeShop(shopId);
              } else {
                _diagnostics.log(
                  'changes failed',
                  data: {'shopId': shopId, 'error': error.message},
                );
              }
              return;
            case Ok(:final value):
              await _db.transaction(() async {
                for (final applier in _appliers) {
                  final rows = value.rows[applier.entityType];
                  if (rows == null || rows.isEmpty) continue;
                  await applier.apply(
                    shopId,
                    rows,
                    skipIds: await _db.queuedLocalIds(applier.entityType),
                  );
                }
                await _setCursor(shopId, value.cursor);
              });
              _diagnostics.log(
                'pulled changes',
                data: {'shopId': shopId, 'cursor': value.cursor},
              );
              // A server that says "more" without moving would loop.
              if (!value.hasMore || value.cursor <= since) return;
          }
        }
      });

  /// A server that never says it is done is cut off after this many pages.
  static const _maxChangePages = 500;

  Future<int> _cursorOf(String shopId) async {
    final row = await (_db.select(_db.shopSyncCursors)
          ..where((t) => t.shopId.equals(shopId)))
        .getSingleOrNull();
    return row?.seq ?? 0;
  }

  Future<void> _setCursor(String shopId, int seq) =>
      _db.into(_db.shopSyncCursors).insertOnConflictUpdate(
            ShopSyncCursorsCompanion.insert(
              shopId: shopId,
              seq: Value(seq),
            ),
          );

  Future<void> _removeShop(String shopId) async {
    await _db.wipeShop(shopId);
    _diagnostics.log('shop removed', data: {'shopId': shopId});
    _notices.add(SyncNotice.shopRemoved);
  }

  Future<bool> _isOlderThan(SyncEntityType type, Duration age) async {
    final cursor = await (_db.select(_db.syncCursors)
          ..where((t) => t.entityType.equalsValue(type)))
        .getSingleOrNull();
    if (cursor == null) return true;
    return _clock().difference(cursor.lastPulledAt) >= age;
  }

  /// Jobs whose last attempt failed, oldest first, for the sync indicator's
  /// "failed" list: rejected ones and ones still retrying alike.
  Future<List<OutboxEntry>> failedJobs() => (_db.select(_db.outboxEntries)
        ..where((t) => t.lastError.isNotNull())
        ..orderBy([(t) => OrderingTerm.asc(t.id)]))
      .get();

  /// Jobs the server has not accepted yet, failing ones included: what
  /// signing out would throw away, since it clears the outbox.
  Future<int> unsentCount() async {
    final count = _db.outboxEntries.id.count();
    final row = await (_db.selectOnly(_db.outboxEntries)..addColumns([count]))
        .getSingle();
    return row.read(count) ?? 0;
  }

  /// Makes every job that is waiting out a backoff due now.
  ///
  /// The app calls this when the connection returns. Wifi without internet
  /// counts as online, so pushes made there fail and back off for up to
  /// 30 minutes; a real reconnect is new evidence, and waiting out that
  /// schedule would leave the seller's changes sitting unsent. Rejected
  /// jobs stay parked: a reconnect does not change what the server refused.
  Future<void> retryNow() async {
    final now = _clock();
    await (_db.update(_db.outboxEntries)
          ..where(
            (t) =>
                t.lastError.isNotNull() &
                t.nextAttemptAt.isBiggerThanValue(now) &
                t.nextAttemptAt.equals(_parked).not(),
          ))
        .write(OutboxEntriesCompanion(nextAttemptAt: Value(now)));
  }

  /// Sends [localId]'s queued [type] job again now, whether it is backing
  /// off or parked as rejected: the Retry a person taps on one row.
  /// False when nothing is queued for it.
  Future<bool> retryJob(SyncEntityType type, String localId) async {
    final released = await (_db.update(_db.outboxEntries)
          ..where(
            (t) => t.entityType.equalsValue(type) & t.localId.equals(localId),
          ))
        .write(OutboxEntriesCompanion(nextAttemptAt: Value(_clock())));
    if (released == 0) return false;
    _diagnostics.log('retry by hand', data: {'localId': localId});
    requestSync();
    return true;
  }

  /// Makes every rejected job due once more. The app calls this at launch,
  /// so a build that fixes how a body is made gets to send it.
  Future<void> releaseRejected() async {
    final released = await (_db.update(_db.outboxEntries)
          ..where((t) => t.nextAttemptAt.equals(_parked)))
        .write(OutboxEntriesCompanion(nextAttemptAt: Value(_clock())));
    if (released > 0) {
      _diagnostics.log('rejected released', data: {'count': released});
    }
  }

  /// Returns true when the job left the queue, or when a newer write folded
  /// into its row while it was on the wire took its place: either way the
  /// drain made progress and should look again.
  Future<bool> _push(OutboxEntry entry) async {
    if (_recentlySynced.contains(entry.idempotencyKey)) {
      // Already delivered under this key; replaying is pointless.
      await _delete(entry);
      _diagnostics.log('skipped duplicate', data: {'id': entry.id});
      return true;
    }

    final outcome = await (_inFlight[entry.idempotencyKey] ??=
        _transport.push(entry).whenComplete(() {
      _inFlight.remove(entry.idempotencyKey);
    }));

    unawaited(_publish());
    switch (outcome) {
      case SyncPushSucceeded():
        _remember(entry.idempotencyKey);
        await _delete(entry);
        _diagnostics.log('pushed', data: {'id': entry.id});
        return true;

      case SyncPushRetryable(:final error):
        // The delete result is checked like any other. The old code
        // hardcoded ApiResponse(success: true) and lost the row.
        // True only when a newer write took the row meanwhile.
        return _reschedule(entry, error);

      case SyncPushDropped(:final reason, :final shopId):
        // Decision 11: drop it, show the server's copy, never retry. The
        // pull skipped this row while it was queued, so start the Shop
        // over from seq 0 to fetch it again.
        await _delete(entry);
        _diagnostics.log(
          'dropped',
          data: {'id': entry.id, 'reason': reason.name},
        );
        if (reason == SyncDropReason.notMember) {
          await _removeShop(shopId);
        } else {
          if (reason == SyncDropReason.forbiddenRole) {
            _notices.add(SyncNotice.noPermission);
          }
          await _setCursor(shopId, 0);
          unawaited(pullShop(shopId));
        }
        return true;

      case SyncPushRejected(:final error):
        // Keep the job and its reason rather than dropping it, and park it:
        // the same bytes would be refused again on every drain.
        return _recordRejection(entry, error);
    }
  }

  /// Matches [entry]'s row only while it still holds the job that was
  /// pushed.
  ///
  /// `enqueue` folds a new write into the waiting row and keeps its id, so
  /// a delete queued while an update is on the wire lands in the same row
  /// under a new idempotency key. Matching on the id alone would let the
  /// update's outcome delete that delete, or hand it the update's backoff
  /// and error; the server would keep the row and the next pull restore it.
  Expression<bool> _sameJob($OutboxEntriesTable t, OutboxEntry entry) =>
      t.id.equals(entry.id) & t.idempotencyKey.equals(entry.idempotencyKey);

  /// Removes [entry]'s job, unless a newer write has been folded into its
  /// row since it was read; that one stays queued for the next pass.
  Future<void> _delete(OutboxEntry entry) async {
    final removed = await (_db.delete(_db.outboxEntries)
          ..where((t) => _sameJob(t, entry)))
        .go();
    if (removed == 0) _logSuperseded(entry);
  }

  /// Returns true when the row held a newer job and was left alone.
  Future<bool> _reschedule(OutboxEntry entry, String error) async {
    final attempts = entry.attemptCount + 1;
    final next = _clock().add(backoff.delayFor(attempts));
    final written = await (_db.update(_db.outboxEntries)
          ..where((t) => _sameJob(t, entry)))
        .write(
      OutboxEntriesCompanion(
        attemptCount: Value(attempts),
        nextAttemptAt: Value(next),
        lastError: Value(error),
      ),
    );
    if (written == 0) {
      _logSuperseded(entry);
      return true;
    }
    _diagnostics.log(
      'retry scheduled',
      data: {'id': entry.id, 'attempt': attempts, 'error': error},
    );
    return false;
  }

  /// Returns true when the row held a newer job and was left alone.
  Future<bool> _recordRejection(OutboxEntry entry, String error) async {
    final written = await (_db.update(_db.outboxEntries)
          ..where((t) => _sameJob(t, entry)))
        .write(
      OutboxEntriesCompanion(
        attemptCount: Value(entry.attemptCount + 1),
        lastError: Value(error),
        nextAttemptAt: Value(_parked),
      ),
    );
    if (written == 0) {
      _logSuperseded(entry);
      return true;
    }
    _diagnostics.log('rejected', data: {'id': entry.id, 'error': error});
    return false;
  }

  void _logSuperseded(OutboxEntry entry) => _diagnostics.log(
        'superseded while in flight',
        data: {'id': entry.id, 'localId': entry.localId},
      );

  void _remember(String key) {
    _recentlySynced
      ..remove(key)
      ..add(key);
    while (_recentlySynced.length > _recentLimit) {
      _recentlySynced.removeAt(0);
    }
  }
}
