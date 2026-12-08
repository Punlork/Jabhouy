import 'package:jabhouy/notebook/data/notebook_dao.dart';
import 'package:jabhouy/notebook/models/notebook_entry.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_net/jabhouy_net.dart';
import 'package:jabhouy_shop/jabhouy_shop.dart' show normalizeSearch;
import 'package:jabhouy_sync/jabhouy_sync.dart';

const _viewerCannotWrite = AppException('Viewers cannot write in the Notebook');

/// The Current Shop's Notebook. Writes go to Drift first, then the outbox,
/// then a sync is requested when online, as for Credits. The stand-in Shop
/// (`ShopScope.syncs` false) queues nothing.
///
/// Owner and editor write; a viewer reads.
/// The longest note the API takes, after trimming.
const notebookMaxLength = 4000;

class NotebookRepository {
  NotebookRepository(
    this._dao,
    this._scope,
    this._engine,
    this._connectivity, {
    this._clock = DateTime.now,
  });

  final NotebookDao _dao;
  final ShopScope _scope;
  final SyncEngine _engine;
  final ConnectivityService _connectivity;
  final DateTime Function() _clock;

  /// False until the Current Shop is known (after sign-in).
  bool get ready => _scope.shopId != null;

  /// Viewers read the Notebook but do not write in it.
  bool get canWrite => _scope.role != MemberRole.viewer;

  String get _shopId => _scope.shopId!;

  /// Oldest first; [kind] and [search] narrow it.
  Stream<List<NotebookEntry>> watchEntries({
    NotebookKind? kind,
    String search = '',
  }) {
    final query = normalizeSearch(search);
    return _dao
        .watchEntries(_shopId)
        .map(
          (entries) => [
            for (final entry in entries)
              if ((kind == null || entry.kind == kind) &&
                  (query.isEmpty ||
                      normalizeSearch(entry.body).contains(query)))
                entry,
          ],
        );
  }

  /// A new entry, written now unless [writtenAt] says otherwise.
  Future<Result<NotebookEntry>> write({
    required String body,
    required NotebookKind kind,
    bool pinned = false,
    DateTime? writtenAt,
  }) async {
    if (!canWrite) return const Err(_viewerCannotWrite);
    final text = body.trim();
    if (text.isEmpty) return const Err(AppException('Write something first'));
    // The API refuses longer; refusing here keeps a job from failing forever.
    if (text.length > notebookMaxLength) {
      return const Err(
        AppException('Too long: keep a note under 4000 letters'),
      );
    }
    final now = _clock();
    final entry = NotebookEntry(
      id: newId(),
      kind: kind,
      body: text,
      writtenAt: writtenAt ?? now,
      createdBy: _scope.userId,
      pinned: pinned,
    );
    await _dao.saveEntry(_shopId, entry, now: now, userId: _scope.userId);
    await _queue(entry.id, SyncOperation.update, now);
    return Ok(entry);
  }

  Future<Result<void>> delete(String id) async {
    if (!canWrite) return const Err(_viewerCannotWrite);
    final now = _clock();
    await _dao.markEntryDeleted(id, now, _scope.userId);
    await _queue(id, SyncOperation.delete, now);
    return const Ok(null);
  }

  /// Pull to refresh: sends queued changes, then reads the Shop's
  /// `/changes` from where this phone left off.
  Future<void> pullLatest() async {
    if (!_scope.syncs || !await _connectivity.isOnline) return;
    await _engine.pullShop(_shopId);
  }

  Future<void> _queue(String id, SyncOperation operation, DateTime now) async {
    if (!_scope.syncs) return;
    const type = SyncEntityType.notebookEntry;
    await _engine.enqueue(
      entityType: type,
      localId: id,
      operation: operation,
      idempotencyKey: '${type.name}:$id:${now.microsecondsSinceEpoch}',
    );
    if (await _connectivity.isOnline) _engine.requestSync();
  }
}
