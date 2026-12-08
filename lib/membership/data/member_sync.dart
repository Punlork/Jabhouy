import 'package:drift/drift.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_sync/jabhouy_sync.dart';

/// The phone's copy of each Shop's Members: what names the writer of an
/// Item edit or a Notebook line.
class MemberDao {
  MemberDao(this._db);

  final AppDatabase _db;

  /// [rows] is the Shop's whole Member list, as /changes sends it: anyone
  /// missing has left. An empty list changes nothing (a Shop always has
  /// its owner, so empty means a bad page, not an empty Shop).
  Future<void> replaceMembers(String shopId, List<Map<String, Object?>> rows) {
    final valid = [
      for (final row in rows)
        if (row['userId'] case final String userId) (userId, row),
    ];
    if (valid.isEmpty) return Future.value();
    return _db.transaction(() async {
      final members = _db.memberTable;
      await (_db.delete(members)..where(
            (m) =>
                m.shopId.equals(shopId) &
                m.userId.isNotIn([for (final (id, _) in valid) id]),
          ))
          .go();
      for (final (userId, row) in valid) {
        await _db
            .into(members)
            .insertOnConflictUpdate(
              MemberTableCompanion.insert(
                shopId: shopId,
                userId: userId,
                role: row['role'] as String? ?? 'viewer',
                displayName: Value(row['displayName'] as String?),
              ),
            );
      }
    });
  }
}

class MemberChangeApplier implements ChangeApplier {
  const MemberChangeApplier(this._dao);

  final MemberDao _dao;

  @override
  SyncEntityType get entityType => SyncEntityType.shopMember;

  /// Members are never written on the phone, so no queued job can be
  /// overwritten here: [skipIds] does not apply.
  @override
  Future<void> apply(
    String shopId,
    List<Map<String, Object?>> rows, {
    required Set<String> skipIds,
  }) => _dao.replaceMembers(shopId, rows);
}
