import 'dart:io';

import 'package:drift/native.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:test/test.dart';

void main() {
  test('11 -> 12 keeps old data and adds an empty notebook table', () async {
    final dir = await Directory.systemTemp.createTemp('jabhouy_nb_mig');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/db.sqlite');

    final old = AppDatabase(NativeDatabase(file));
    await old.into(old.customers).insert(
          CustomersCompanion.insert(id: const Value(1), name: 'សុខា'),
        );
    await old.into(old.itemTable).insert(
          ItemTableCompanion.insert(id: 'i1', shopId: 's1', name: 'ទឹក'),
        );
    await old.into(old.outboxEntries).insert(
          OutboxEntriesCompanion.insert(
            entityType: SyncEntityType.item,
            localId: 'i1',
            operation: SyncOperation.update,
            idempotencyKey: 'k',
          ),
        );
    await old.customStatement('DROP TABLE notebook_entry');
    await old.customStatement('PRAGMA user_version = 11');
    await old.close();

    final db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);
    expect(await db.select(db.notebookEntryTable).get(), isEmpty);
    expect((await db.select(db.customers).get()).single.name, 'សុខា');
    expect((await db.select(db.itemTable).get()).single.id, 'i1');
    expect(await db.select(db.outboxEntries).get(), hasLength(1));

    await db.into(db.notebookEntryTable).insert(
          NotebookEntryTableCompanion.insert(
            id: 'n1',
            shopId: 's1',
            kind: 'note',
            body: 'ok',
            writtenAt: DateTime.utc(2026),
          ),
        );
    expect(await db.select(db.notebookEntryTable).get(), hasLength(1));
  });

  test('migrating from 8 also creates the notebook table', () async {
    final dir = await Directory.systemTemp.createTemp('jabhouy_nb_mig');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/db.sqlite');
    final old = AppDatabase(NativeDatabase(file));
    await old.customStatement('DROP TABLE notebook_entry');
    await old.customStatement('PRAGMA user_version = 8');
    await old.close();
    final db = AppDatabase(NativeDatabase(file));
    addTearDown(db.close);
    expect(await db.select(db.notebookEntryTable).get(), isEmpty);
  });

  test('wipeShop removes only that shop notebook rows and their jobs',
      () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    for (final (id, shop) in [('a', 's1'), ('b', 's2')]) {
      await db.into(db.notebookEntryTable).insert(
            NotebookEntryTableCompanion.insert(
              id: id,
              shopId: shop,
              kind: 'note',
              body: id,
              writtenAt: DateTime.utc(2026),
            ),
          );
      await db.into(db.outboxEntries).insert(
            OutboxEntriesCompanion.insert(
              entityType: SyncEntityType.notebookEntry,
              localId: id,
              operation: SyncOperation.update,
              idempotencyKey: 'k$id',
            ),
          );
    }
    await db.wipeShop('s1');
    expect((await db.select(db.notebookEntryTable).get()).single.id, 'b');
    expect((await db.select(db.outboxEntries).get()).single.localId, 'b');
  });

  test('clearUserData (sign-out) also drops queued notebook jobs', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.into(db.notebookEntryTable).insert(
          NotebookEntryTableCompanion.insert(
            id: 'a',
            shopId: 's1',
            kind: 'note',
            body: 'a',
            writtenAt: DateTime.utc(2026),
          ),
        );
    await db.into(db.outboxEntries).insert(
          OutboxEntriesCompanion.insert(
            entityType: SyncEntityType.notebookEntry,
            localId: 'a',
            operation: SyncOperation.update,
            idempotencyKey: 'ka',
          ),
        );
    await db.clearUserData();
    expect(await db.select(db.notebookEntryTable).get(), isEmpty);
    expect(await db.select(db.outboxEntries).get(), isEmpty,
        reason: 'orphan jobs would push a DELETE into the next account shop');
  });
}
