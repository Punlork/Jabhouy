import 'dart:async';
import 'dart:developer' as developer;

import 'package:collection/collection.dart';

import 'package:drift/drift.dart';
import 'package:jabhouy/notebook/models/notebook_entry.dart';
import 'package:jabhouy_core/jabhouy_core.dart';

/// Drift queries for the Notebook. Every read is scoped to one Shop and
/// skips deleted rows; every update names the Shop in its WHERE, so an id
/// from another Shop changes nothing.
class NotebookDao {
  NotebookDao(this._db, {void Function(String message)? log})
    : _log = log ?? _developerLog;

  final AppDatabase _db;

  /// Where a skipped server row is reported. Never given the row's body.
  final void Function(String message) _log;

  static void _developerLog(String message) =>
      developer.log(message, name: 'notebook');

  /// Live entries oldest first, with the writer's name when the phone
  /// knows the Member, and `failed` set for the ones whose last change the
  /// server has not taken.
  ///
  /// The entries and the failed ids are two queries: joined, the outbox
  /// would re-run the whole read, and rebuild the pages, every time any sync
  /// job changes (each attempt, backoff and clear). The failed ids emit only
  /// when that set changes, and equal lists in a row are dropped.
  Stream<List<NotebookEntry>> watchEntries(String shopId) {
    final entries = _db.notebookEntryTable;
    final members = _db.memberTable;
    final editors = _db.alias(_db.memberTable, 'editor');
    final customers = _db.customerTable;
    final query =
        _db.select(entries).join([
            leftOuterJoin(
              members,
              members.shopId.equalsExp(entries.shopId) &
                  members.userId.equalsExp(entries.createdBy),
            ),
            leftOuterJoin(
              editors,
              editors.shopId.equalsExp(entries.shopId) &
                  editors.userId.equalsExp(entries.updatedBy),
            ),
            leftOuterJoin(
              customers,
              customers.id.equalsExp(entries.customerId) &
                  customers.shopId.equalsExp(entries.shopId),
            ),
          ])
          ..where(entries.shopId.equals(shopId) & entries.deletedAt.isNull())
          ..orderBy([
            OrderingTerm.asc(entries.writtenAt),
            OrderingTerm.asc(entries.id),
          ]);
    final rows = query.watch().map(
      (rows) => [
        for (final row in rows)
          _entry(
            row.readTable(entries),
            row.readTableOrNull(members)?.displayName,
            editorName: row.readTableOrNull(editors)?.displayName,
            customerName: row.readTableOrNull(customers)?.name,
          ),
      ],
    );
    return _combineLatest(
      rows,
      watchFailedIds(),
      (entries, failed) => [
        for (final entry in entries)
          if (failed.contains(entry.id))
            entry.copyWith(failed: true)
          else
            entry,
      ],
    ).distinct(const ListEquality<NotebookEntry>().equals);
  }

  /// Ids of notebook entries with a queued job that has an error: the
  /// server has not taken it. Emits only when the set changes.
  Stream<Set<String>> watchFailedIds() {
    final outbox = _db.outboxEntries;
    final query = _db.selectOnly(outbox, distinct: true)
      ..addColumns([outbox.localId])
      ..where(
        outbox.entityType.equalsValue(SyncEntityType.notebookEntry) &
            outbox.lastError.isNotNull(),
      );
    return query
        .map((r) => r.read(outbox.localId)!)
        .watch()
        .map((ids) => ids.toSet())
        .distinct(const SetEquality<String>().equals);
  }

  /// [a] and [b]'s latest values through [f], once both have one.
  static Stream<R> _combineLatest<A, B, R>(
    Stream<A> a,
    Stream<B> b,
    R Function(A, B) f,
  ) {
    late StreamController<R> controller;
    StreamSubscription<A>? subA;
    StreamSubscription<B>? subB;
    A? lastA;
    B? lastB;
    var hasA = false;
    var hasB = false;
    var done = 0;
    void emit() {
      if (hasA && hasB) controller.add(f(lastA as A, lastB as B));
    }

    void onDone() {
      if (++done == 2) unawaited(controller.close());
    }

    controller = StreamController<R>(
      onListen: () {
        subA = a.listen(
          (v) {
            lastA = v;
            hasA = true;
            emit();
          },
          onError: controller.addError,
          onDone: onDone,
        );
        subB = b.listen(
          (v) {
            lastB = v;
            hasB = true;
            emit();
          },
          onError: controller.addError,
          onDone: onDone,
        );
      },
      onPause: () {
        subA?.pause();
        subB?.pause();
      },
      onResume: () {
        subA?.resume();
        subB?.resume();
      },
      onCancel: () async {
        await subA?.cancel();
        await subB?.cancel();
      },
    );
    return controller.stream;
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
  }) {
    final row = NotebookEntryTableCompanion.insert(
      id: entry.id,
      shopId: shopId,
      kind: entry.kind.name,
      body: entry.body,
      writtenAt: entry.writtenAt.toUtc(),
      createdBy: Value(entry.createdBy ?? userId),
      pinned: Value(entry.pinned),
      creditId: Value(entry.creditId),
      customerId: Value(entry.customerId),
      updatedAt: Value(now),
      updatedBy: Value(userId),
      deletedAt: const Value(null),
    );
    return _upsert(shopId, row);
  }

  /// New words (and, when [customerId] is present, the customer) for the
  /// Shop's live entry, stamped with who and when; the number of rows
  /// changed, 0 when [id] is unknown, deleted or another Shop's.
  Future<int> updateBody(
    String shopId,
    String id,
    String body,
    DateTime now,
    String? userId, {
    Value<String?> customerId = const Value.absent(),
  }) =>
      (_db.update(_db.notebookEntryTable)..where(
            (e) =>
                e.id.equals(id) &
                e.shopId.equals(shopId) &
                e.deletedAt.isNull(),
          ))
          .write(
            NotebookEntryTableCompanion(
              body: Value(body),
              customerId: customerId,
              updatedAt: Value(now),
              updatedBy: Value(userId),
            ),
          );

  /// Marks the Shop's live entry deleted; the number of rows changed, 0
  /// when [id] is unknown, already deleted, or another Shop's.
  Future<int> markEntryDeleted(
    String shopId,
    String id,
    DateTime now,
    String? userId,
  ) =>
      (_db.update(_db.notebookEntryTable)..where(
            (e) =>
                e.id.equals(id) &
                e.shopId.equals(shopId) &
                e.deletedAt.isNull(),
          ))
          .write(
            NotebookEntryTableCompanion(
              deletedAt: Value(now),
              updatedAt: Value(now),
              updatedBy: Value(userId),
            ),
          );

  /// Undo of [markEntryDeleted]; 0 when [id] is not a deleted entry of
  /// [shopId].
  Future<int> restoreEntry(
    String shopId,
    String id,
    DateTime now,
    String? userId,
  ) =>
      (_db.update(_db.notebookEntryTable)..where(
            (e) =>
                e.id.equals(id) &
                e.shopId.equals(shopId) &
                e.deletedAt.isNotNull(),
          ))
          .write(
            NotebookEntryTableCompanion(
              deletedAt: const Value(null),
              updatedAt: Value(now),
              updatedBy: Value(userId),
            ),
          );

  /// Insert, or update only when the existing row is the same Shop's.
  Future<void> _upsert(String shopId, NotebookEntryTableCompanion row) => _db
      .into(_db.notebookEntryTable)
      .insert(
        row,
        onConflict: DoUpdate(
          (_) => row,
          where: (old) => old.shopId.equals(shopId),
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
  /// change queued, which is newer than the server's copy. A row that does
  /// not parse is skipped and logged (id and reason only), so one bad row
  /// cannot block every later pull.
  Future<void> applyEntries(
    String shopId,
    List<Map<String, Object?>> rows,
    Set<String> skip,
  ) => _db.transaction(() async {
    for (final row in rows) {
      final id = row['id'];
      final parsed = _parse(shopId, row);
      if (parsed.reason case final reason?) {
        _log('skipped notebook row ${id is String ? id : '?'}: $reason');
        continue;
      }
      if (skip.contains(id)) continue;
      if (parsed.tombstone case final tombstone?) {
        await (_db.update(_db.notebookEntryTable)..where(
              (e) => e.id.equals(id! as String) & e.shopId.equals(shopId),
            ))
            .write(tombstone);
      } else if (parsed.live case final live?) {
        await _upsert(shopId, live);
      }
    }
  });

  /// A server row as a tombstone update or a live upsert, or the reason it
  /// cannot be read. Checks types instead of casting, so nothing throws.
  static ({
    NotebookEntryTableCompanion? tombstone,
    NotebookEntryTableCompanion? live,
    String? reason,
  })
  _parse(String shopId, Map<String, Object?> row) {
    ({
      NotebookEntryTableCompanion? tombstone,
      NotebookEntryTableCompanion? live,
      String? reason,
    })
    bad(String reason) => (tombstone: null, live: null, reason: reason);

    final id = row['id'];
    if (id is! String || id.isEmpty) return bad('no id');
    final updatedBy = row['updatedBy'];
    if (updatedBy != null && updatedBy is! String) return bad('bad updatedBy');
    final seq = row['seq'];
    if (seq != null && seq is! int) return bad('bad seq');
    final (at, atOk) = _optionalTime(row['updatedAt']);
    if (!atOk) return bad('bad updatedAt');

    if (row['deletedAt'] != null) {
      final (deletedAt, ok) = _optionalTime(row['deletedAt']);
      if (!ok) return bad('bad deletedAt');
      return (
        tombstone: NotebookEntryTableCompanion(
          deletedAt: Value(deletedAt),
          updatedAt: Value(at),
          updatedBy: Value(updatedBy as String?),
          seq: Value((seq as int?) ?? 0),
        ),
        live: null,
        reason: null,
      );
    }

    final kind = row['kind'];
    if (kind is! String) return bad('no kind');
    final body = row['body'];
    if (body is! String) return bad('no body');
    final (writtenAt, writtenOk) = _optionalTime(row['writtenAt']);
    if (!writtenOk || writtenAt == null) return bad('bad writtenAt');
    final userId = row['userId'];
    if (userId != null && userId is! String) return bad('bad userId');
    final pinned = row['pinned'];
    if (pinned != null && pinned is! bool) return bad('bad pinned');
    final creditId = row['creditId'];
    if (creditId != null && creditId is! String) return bad('bad creditId');
    // A server without the field (before jabhouy-api stores it) leaves the
    // phone's customer alone instead of clearing it.
    final hasCustomer = row.containsKey('customerId');
    final customerId = row['customerId'];
    if (customerId != null && customerId is! String) {
      return bad('bad customerId');
    }

    return (
      tombstone: null,
      live: NotebookEntryTableCompanion.insert(
        id: id,
        shopId: shopId,
        kind: kind,
        body: body,
        writtenAt: writtenAt,
        createdBy: Value(userId as String?),
        pinned: Value((pinned as bool?) ?? false),
        creditId: Value(creditId as String?),
        customerId: hasCustomer
            ? Value(customerId as String?)
            : const Value.absent(),
        updatedAt: Value(at),
        updatedBy: Value(updatedBy as String?),
        deletedAt: const Value(null),
        seq: Value((seq as int?) ?? 0),
      ),
      reason: null,
    );
  }

  /// A null or ISO time, and whether it read; false for anything else.
  static (DateTime?, bool) _optionalTime(Object? v) => switch (v) {
    null => (null, true),
    final String s => switch (DateTime.tryParse(s)) {
      final t? => (t, true),
      null => (null, false),
    },
    _ => (null, false),
  };

  static NotebookEntry _entry(
    NotebookEntryRow r,
    String? authorName, {
    String? editorName,
    String? customerName,
  }) => NotebookEntry(
    id: r.id,
    kind: NotebookKind.fromName(r.kind),
    body: r.body,
    writtenAt: r.writtenAt.toLocal(),
    createdBy: r.createdBy,
    authorName: authorName,
    pinned: r.pinned,
    creditId: r.creditId,
    customerId: r.customerId,
    customerName: customerName,
    updatedBy: r.updatedBy,
    updatedAt: r.updatedAt?.toLocal(),
    editorName: editorName,
  );
}
