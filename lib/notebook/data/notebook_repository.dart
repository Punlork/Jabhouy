import 'package:jabhouy/notebook/data/notebook_dao.dart';
import 'package:jabhouy/notebook/models/notebook_entry.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_net/jabhouy_net.dart';
import 'package:jabhouy_shop/jabhouy_shop.dart' show normalizeSearch;
import 'package:jabhouy_sync/jabhouy_sync.dart';

const _viewerCannotWrite = AppException('Viewers cannot write in the Notebook');
const _notFound = AppException('That note is not in this shop');

/// The longest note, in UTF-16 code units (Dart and JavaScript `.length`),
/// after trimming. The write field counts the same way. There is no
/// notebook API route yet; the future one is to count with JS `.length`.
const notebookMaxLength = 4000;

/// Bidi overrides and isolates (they can reorder what others read) and
/// control characters other than newline and tab.
final _unsafe = RegExp(
  r'[\u0000-\u0008\u000B-\u001F\u007F-\u009F'
  r'\u202A-\u202E\u2066-\u2069]',
);

/// What a note may not consist of alone. U+200B stays in saved text:
/// Khmer typists put it between words.
final _invisible = RegExp(r'[\u200B-\u200D\uFEFF\s]');

/// [body] without [_unsafe] characters, trimmed; what [NotebookRepository]
/// saves.
String cleanNotebookText(String body) => body.replaceAll(_unsafe, '').trim();

/// True when [body] would save as a line nobody can see.
bool isBlankNotebookText(String body) =>
    cleanNotebookText(body).replaceAll(_invisible, '').isEmpty;

/// The Current Shop's Notebook. Writes go to Drift first, then the outbox,
/// then a sync is requested when online, as for Credits. The stand-in Shop
/// (`ShopScope.syncs` false) queues nothing.
///
/// Owner and editor write; a viewer reads.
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

  /// The Current Shop, null before sign-in.
  String? get shopId => _scope.shopId;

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
                      normalizeSearch(entry.body).contains(query) ||
                      normalizeSearch(entry.customerName ?? '')
                          .contains(query)))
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
    String? customerId,
  }) async {
    if (!canWrite) return const Err(_viewerCannotWrite);
    final text = cleanNotebookText(body);
    if (isBlankNotebookText(text)) {
      return const Err(AppException('Write something first'));
    }
    // UTF-16 units, as the field counts and the future API will.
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
      customerId: customerId,
    );
    await _dao.saveEntry(_shopId, entry, now: now, userId: _scope.userId);
    await _queue(entry.id, SyncOperation.update, now);
    return Ok(entry);
  }

  /// New words for a live entry of the Current Shop, by its writer or any
  /// owner or editor; the change is stamped with who made it. The same
  /// rules as [write]. With [changeCustomer], [customerId] replaces the
  /// customer (null clears it). Nothing changed queues nothing.
  Future<Result<void>> edit(
    String id,
    String body, {
    bool changeCustomer = false,
    String? customerId,
  }) async {
    if (!canWrite) return const Err(_viewerCannotWrite);
    final text = cleanNotebookText(body);
    if (isBlankNotebookText(text)) {
      return const Err(AppException('Write something first'));
    }
    if (text.length > notebookMaxLength) {
      return const Err(
        AppException('Too long: keep a note under 4000 letters'),
      );
    }
    final before = await _dao.entryById(id);
    if (before == null) return const Err(_notFound);
    final customerChanged = changeCustomer && before.customerId != customerId;
    if (before.body == text && !customerChanged) return const Ok(null);
    final now = _clock();
    final changed = await _dao.updateBody(
      _shopId,
      id,
      text,
      now,
      _scope.userId,
      customerId: customerChanged ? Value(customerId) : const Value.absent(),
    );
    if (changed == 0) return const Err(_notFound);
    await _queue(id, SyncOperation.update, now);
    return const Ok(null);
  }

  /// Deletes a live entry of the Current Shop; Err for any other id.
  Future<Result<void>> delete(String id) async {
    if (!canWrite) return const Err(_viewerCannotWrite);
    final now = _clock();
    final changed = await _dao.markEntryDeleted(
      _shopId,
      id,
      now,
      _scope.userId,
    );
    if (changed == 0) return const Err(_notFound);
    await _queue(id, SyncOperation.delete, now);
    return const Ok(null);
  }

  /// Undo of [delete]: the entry comes back and a put is queued, which
  /// folds into the delete job when that has not gone yet.
  Future<Result<void>> restore(String id) async {
    if (!canWrite) return const Err(_viewerCannotWrite);
    final now = _clock();
    final changed = await _dao.restoreEntry(_shopId, id, now, _scope.userId);
    if (changed == 0) return const Err(_notFound);
    await _queue(id, SyncOperation.update, now);
    return const Ok(null);
  }

  /// Sends a "Not saved yet" entry again now. Err for a viewer, or when
  /// nothing is waiting for it.
  Future<Result<void>> retry(String id) async {
    if (!canWrite) return const Err(_viewerCannotWrite);
    if (!_scope.syncs) return const Ok(null);
    final queued = await _engine.retryJob(SyncEntityType.notebookEntry, id);
    return queued ? const Ok(null) : const Err(_notFound);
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
