import 'package:jabhouy/notebook/data/notebook_dao.dart';
import 'package:jabhouy/notebook/models/notebook_entry.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_sync/jabhouy_sync.dart';

/// Push and pull for Notebook entries through a [ShopSyncApi], like
/// Credit's: the adapter re-reads the row on every attempt, the applier
/// writes what `/changes` returns under `notebook`.

String _iso(DateTime t) => t.toUtc().toIso8601String();

Map<String, Object?> _entryBody(NotebookEntry e) => {
  'id': e.id,
  'kind': e.kind.name,
  'body': e.body,
  'writtenAt': _iso(e.writtenAt),
  'pinned': e.pinned,
  'creditId': e.creditId,
  'customerId': e.customerId,
};

/// As other Shop writes, except a role refusal: other features drop it and
/// show the server's copy, but a new note has no server copy, so dropping
/// it would leave a note only this phone has. It stays queued and parked
/// instead, the row shows "Not saved", and Retry sends it again.
Future<SyncPushOutcome> _send(
  String shopId,
  Future<Result<void>> Function() call,
) async => switch (await call()) {
  Ok() => const SyncPushSucceeded(),
  Err(:final error) => switch (outcomeForShopWrite(error, shopId)) {
    SyncPushDropped(reason: SyncDropReason.forbiddenRole) => SyncPushRejected(
      error.message,
    ),
    final other => other,
  },
};

/// `PUT` or `DELETE /shops/:id/notebook/:entryId`.
class NotebookEntrySyncAdapter implements FeatureSyncAdapter {
  const NotebookEntrySyncAdapter(this._dao, this._api, this._shopId);

  final NotebookDao _dao;
  final ShopSyncApi _api;
  final String Function() _shopId;

  @override
  SyncEntityType get entityType => SyncEntityType.notebookEntry;

  @override
  Future<SyncPushOutcome> push(OutboxEntry entry) async {
    // The row's own Shop: the user may have switched Shops since the job was queued.
    final shopId = await _dao.shopOfEntry(entry.localId) ?? _shopId();
    final notebookEntry = entry.operation == SyncOperation.delete
        ? null
        : await _dao.entryById(entry.localId);
    return _send(
      shopId,
      () => notebookEntry == null
          ? _api.delete(shopId, entityType, entry.localId)
          : _api.put(
              shopId,
              entityType,
              notebookEntry.id,
              _entryBody(notebookEntry),
            ),
    );
  }
}

class NotebookEntryChangeApplier implements ChangeApplier {
  const NotebookEntryChangeApplier(this._dao);

  final NotebookDao _dao;

  @override
  SyncEntityType get entityType => SyncEntityType.notebookEntry;

  @override
  Future<void> apply(
    String shopId,
    List<Map<String, Object?>> rows, {
    required Set<String> skipIds,
  }) => _dao.applyEntries(shopId, rows, skipIds);
}
