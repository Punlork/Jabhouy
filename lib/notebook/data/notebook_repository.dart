import 'package:jabhouy/notebook/data/notebook_dao.dart';
import 'package:jabhouy/notebook/models/notebook_entry.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_shop/jabhouy_shop.dart' show normalizeSearch;

const _viewerCannotWrite = AppException('Viewers cannot write in the Notebook');

/// The Current Shop's Notebook. Local only for now: jabhouy-api has no
/// notebook route yet, and the sync adapter comes with it.
///
/// Owner and editor write; a viewer reads.
class NotebookRepository {
  NotebookRepository(this._dao, this._scope, {this._clock = DateTime.now});

  final NotebookDao _dao;
  final ShopScope _scope;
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
    return Ok(entry);
  }

  Future<Result<void>> delete(String id) async {
    if (!canWrite) return const Err(_viewerCannotWrite);
    await _dao.markEntryDeleted(id, _clock(), _scope.userId);
    return const Ok(null);
  }
}
