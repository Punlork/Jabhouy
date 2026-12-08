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

  /// The Shop an entry belongs to, deleted or not; null once its row is gone.
  Future<String?> shopOfEntry(String id) =>
      (_db.selectOnly(_db.notebookEntryTable)
            ..addColumns([_db.notebookEntryTable.shopId])
            ..where(_db.notebookEntryTable.id.equals(id)))
          .map((r) => r.read(_db.notebookEntryTable.shopId))
          .getSingleOrNull();

  /// Writes what `/changes` returned; rows in [skip] still have a local
  /// change queued, which is newer than the server's copy.
  Future<void> applyEntries(
    String shopId,
    List<Map<String, Object?>> rows,
    Set<String> skip,
  ) => _db.transaction(() async {
    for (final row in rows) {
      final id = row['id']! as String;
      if (skip.contains(id)) continue;
      final at = _time(row['updatedAt']);
      final by = row['updatedBy'] as String?;
      final seq = (row['seq'] as int?) ?? 0;
      if (row['deletedAt'] != null) {
        await (_db.update(
          _db.notebookEntryTable,
        )..where((e) => e.id.equals(id))).write(
          NotebookEntryTableCompanion(
            deletedAt: Value(_time(row['deletedAt'])),
            updatedAt: Value(at),
            updatedBy: Value(by),
            seq: Value(seq),
          ),
        );
        continue;
      }
      await _db
          .into(_db.notebookEntryTable)
          .insertOnConflictUpdate(
            NotebookEntryTableCompanion.insert(
              id: id,
              shopId: shopId,
              kind: row['kind']! as String,
              body: row['body']! as String,
              writtenAt: _time(row['writtenAt'])!,
              createdBy: Value(row['userId'] as String?),
              pinned: Value((row['pinned'] as bool?) ?? false),
              creditId: Value(row['creditId'] as String?),
              updatedAt: Value(at),
              updatedBy: Value(by),
              deletedAt: const Value(null),
              seq: Value(seq),
            ),
          );
    }
  });

  static DateTime? _time(Object? v) =>
      v == null ? null : DateTime.parse(v as String);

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
