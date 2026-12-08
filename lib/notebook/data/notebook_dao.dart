import 'package:drift/drift.dart';
import 'package:jabhouy/notebook/models/notebook_entry.dart';
import 'package:jabhouy_core/jabhouy_core.dart';

/// Drift queries for the Notebook. Every read is scoped to one Shop and
/// skips deleted rows.
class NotebookDao {
  NotebookDao(this._db);

  final AppDatabase _db;

  /// Live entries oldest first, with the writer's name when the phone
  /// knows the Member.
  Stream<List<NotebookEntry>> watchEntries(String shopId) {
    final entries = _db.notebookEntryTable;
    final members = _db.memberTable;
    final query =
        _db.select(entries).join([
            leftOuterJoin(
              members,
              members.shopId.equalsExp(entries.shopId) &
                  members.userId.equalsExp(entries.createdBy),
            ),
          ])
          ..where(entries.shopId.equals(shopId) & entries.deletedAt.isNull())
          ..orderBy([
            OrderingTerm.asc(entries.writtenAt),
            OrderingTerm.asc(entries.id),
          ]);
    return query.watch().map(
      (rows) => [
        for (final row in rows)
          _entry(
            row.readTable(entries),
            row.readTableOrNull(members)?.displayName,
          ),
      ],
    );
  }

  /// Null once deleted.
  Future<NotebookEntry?> entryById(String id) async {
    final row = await (_db.select(
      _db.notebookEntryTable,
    )..where((e) => e.id.equals(id) & e.deletedAt.isNull())).getSingleOrNull();
    return row == null ? null : _entry(row, null);
  }

  Future<void> saveEntry(
    String shopId,
    NotebookEntry entry, {
    required DateTime now,
    String? userId,
  }) => _db
      .into(_db.notebookEntryTable)
      .insertOnConflictUpdate(
        NotebookEntryTableCompanion.insert(
          id: entry.id,
          shopId: shopId,
          kind: entry.kind.name,
          body: entry.body,
          writtenAt: entry.writtenAt.toUtc(),
          createdBy: Value(entry.createdBy ?? userId),
          pinned: Value(entry.pinned),
          creditId: Value(entry.creditId),
          updatedAt: Value(now),
          updatedBy: Value(userId),
          deletedAt: const Value(null),
        ),
      );

  Future<void> markEntryDeleted(String id, DateTime now, String? userId) =>
      (_db.update(_db.notebookEntryTable)..where((e) => e.id.equals(id))).write(
        NotebookEntryTableCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
          updatedBy: Value(userId),
        ),
      );

  static NotebookEntry _entry(NotebookEntryRow r, String? authorName) =>
      NotebookEntry(
        id: r.id,
        kind: NotebookKind.fromName(r.kind),
        body: r.body,
        writtenAt: r.writtenAt.toLocal(),
        createdBy: r.createdBy,
        authorName: authorName,
        pinned: r.pinned,
        creditId: r.creditId,
      );
}
