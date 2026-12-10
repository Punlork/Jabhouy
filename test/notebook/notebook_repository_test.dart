import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy/notebook/notebook.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_net/jabhouy_net.dart';
import 'package:jabhouy_sync/jabhouy_sync.dart';
import 'package:mocktail/mocktail.dart';

class _Connectivity extends Mock implements ConnectivityService {}

class _Scope implements ShopScope {
  _Scope(this.role, {this.shopId = 's1', this.syncs = false});

  @override
  final MemberRole role;
  @override
  final String shopId;
  @override
  final bool syncs;
  @override
  String get userId => 'u1';
}

NotebookEntry _value(Result<NotebookEntry> result) =>
    (result as Ok<NotebookEntry>).value;

void main() {
  late AppDatabase db;
  late NotebookRepository repo;
  late DateTime now;

  NotebookRepository build(
    MemberRole role, {
    String shopId = 's1',
    bool syncs = false,
  }) {
    final connectivity = _Connectivity();
    when(() => connectivity.isOnline).thenAnswer((_) async => false);
    return NotebookRepository(
      NotebookDao(db),
      _Scope(role, shopId: shopId, syncs: syncs),
      SyncEngine(database: db, transport: AdapterSyncTransport([])),
      connectivity,
      clock: () => now,
    );
  }

  Future<List<OutboxEntry>> jobs() => db.select(db.outboxEntries).get();

  setUp(() {
    now = DateTime(2026, 12, 8, 9);
    db = AppDatabase(NativeDatabase.memory());
    repo = build(MemberRole.owner);
  });

  tearDown(() => db.close());

  test('writes the trimmed words, the kind, the time and the writer', () async {
    final entry = _value(
      await repo.write(body: '  ពូ បុល យកទឹក ២ កេស  ', kind: NotebookKind.debt),
    );
    expect(entry.body, 'ពូ បុល យកទឹក ២ កេស');
    expect(entry.kind, NotebookKind.debt);
    expect(entry.writtenAt, now);
    expect(entry.createdBy, 'u1');

    final saved = (await repo.watchEntries().first).single;
    expect(saved.id, entry.id);
    expect(saved.body, entry.body);
    expect(saved.writtenAt, now);
  });

  test('a note longer than the API takes is refused', () async {
    expect(
      await repo.write(body: 'a' * 4001, kind: NotebookKind.note),
      isA<Err<NotebookEntry>>(),
    );
    expect(
      await repo.write(body: 'a' * 4000, kind: NotebookKind.note),
      isA<Ok<NotebookEntry>>(),
    );
  });

  test('nothing written is refused', () async {
    expect(
      await repo.write(body: '', kind: NotebookKind.note),
      isA<Err<NotebookEntry>>(),
    );
    expect(
      await repo.write(body: '  ', kind: NotebookKind.note),
      isA<Err<NotebookEntry>>(),
    );
    expect(await repo.watchEntries().first, isEmpty);
  });

  test('a viewer reads but cannot write or delete', () async {
    final viewer = build(MemberRole.viewer);
    expect(viewer.canWrite, isFalse);
    expect(
      await viewer.write(body: 'x', kind: NotebookKind.note),
      isA<Err<NotebookEntry>>(),
    );
    expect(await viewer.delete('any'), isA<Err<void>>());
    expect(build(MemberRole.editor).canWrite, isTrue);
  });

  test('a time chosen in the sheet is kept', () async {
    final at = DateTime(2026, 12, 7, 16, 20);
    final entry = _value(
      await repo.write(body: 'x', kind: NotebookKind.note, writtenAt: at),
    );
    expect(entry.writtenAt, at);
    expect((await repo.watchEntries().first).single.writtenAt, at);
  });

  test('oldest first', () async {
    now = DateTime(2026, 12, 9, 10);
    await repo.write(body: 'second', kind: NotebookKind.note);
    now = DateTime(2026, 12, 8, 9);
    await repo.write(body: 'first', kind: NotebookKind.note);
    final bodies = [for (final e in await repo.watchEntries().first) e.body];
    expect(bodies, ['first', 'second']);
  });

  test('the kind chip narrows to one kind', () async {
    await repo.write(body: 'debt', kind: NotebookKind.debt);
    await repo.write(body: 'note', kind: NotebookKind.note);
    final debts = await repo.watchEntries(kind: NotebookKind.debt).first;
    expect([for (final e in debts) e.body], ['debt']);
  });

  test('search finds words in the body, any case', () async {
    await repo.write(body: 'rice 5kg', kind: NotebookKind.note);
    await repo.write(body: 'sugar 2kg', kind: NotebookKind.note);
    final found = await repo.watchEntries(search: 'RICE').first;
    expect([for (final e in found) e.body], ['rice 5kg']);
  });

  test('a note keeps its customer; search finds it by their name', () async {
    await db
        .into(db.customerTable)
        .insert(
          CustomerTableCompanion.insert(id: 'c1', shopId: 's1', name: 'Bol'),
        );
    await repo.write(
      body: '2 cases',
      kind: NotebookKind.note,
      customerId: 'c1',
    );
    await repo.write(body: 'buy ice', kind: NotebookKind.note);

    final found = await repo.watchEntries(search: 'bol').first;
    expect([for (final e in found) e.body], ['2 cases']);
    expect(found.single.customerId, 'c1');
    expect(found.single.customerName, 'Bol');
  });

  test('a deleted entry is gone', () async {
    final entry = _value(await repo.write(body: 'x', kind: NotebookKind.note));
    expect(await repo.delete(entry.id), isA<Ok<void>>());
    expect(await repo.watchEntries().first, isEmpty);
  });

  test("another Shop's entries stay out", () async {
    await build(
      MemberRole.owner,
      shopId: 's2',
    ).write(body: 'two', kind: NotebookKind.note);
    await repo.write(body: 'one', kind: NotebookKind.note);
    expect([for (final e in await repo.watchEntries().first) e.body], ['one']);
  });

  test("the writer's name comes from the Member", () async {
    await db
        .into(db.memberTable)
        .insert(
          MemberTableCompanion.insert(
            shopId: 's1',
            userId: 'u1',
            role: 'owner',
            displayName: const Value('ម៉ាក់'),
          ),
        );
    await repo.write(body: 'x', kind: NotebookKind.note);
    expect((await repo.watchEntries().first).single.authorName, 'ម៉ាក់');
  });

  group('edit', () {
    test('new words, stamped with who and when, and one job queued', () async {
      final synced = build(MemberRole.editor, syncs: true);
      final id = _value(
        await synced.write(body: 'rice 5kg', kind: NotebookKind.note),
      ).id;
      now = now.add(const Duration(minutes: 5));
      expect(await synced.edit(id, '  rice 10kg  '), isA<Ok<void>>());

      final note = (await synced.watchEntries().first).single;
      expect(note.body, 'rice 10kg');
      expect(note.updatedAt, now);
      expect(note.updatedBy, 'u1');
      expect((await jobs()).single.localId, id, reason: 'folded into one');
    });

    test(
      'a customer change is saved; without changeCustomer it stays',
      () async {
        final synced = build(MemberRole.owner, syncs: true);
        final id = _value(
          await synced.write(
            body: 'ice',
            kind: NotebookKind.note,
            customerId: 'c1',
          ),
        ).id;
        Future<String?> customer() async =>
            (await db.select(db.notebookEntryTable).getSingle()).customerId;

        expect(await synced.edit(id, 'ice 2'), isA<Ok<void>>());
        expect(await customer(), 'c1', reason: 'kept when not asked');

        await db.delete(db.outboxEntries).go();
        expect(
          await synced.edit(
            id,
            'ice 2',
            changeCustomer: true,
            customerId: 'c2',
          ),
          isA<Ok<void>>(),
        );
        expect(await customer(), 'c2');
        expect(await jobs(), hasLength(1), reason: 'only the customer changed');

        expect(
          await synced.edit(id, 'ice 2', changeCustomer: true),
          isA<Ok<void>>(),
        );
        expect(await customer(), isNull, reason: 'null clears it');
      },
    );

    test('unchanged words queue nothing', () async {
      final synced = build(MemberRole.owner, syncs: true);
      final id = _value(
        await synced.write(body: 'same', kind: NotebookKind.note),
      ).id;
      await db.delete(db.outboxEntries).go();
      expect(await synced.edit(id, 'same'), isA<Ok<void>>());
      expect(await jobs(), isEmpty);
    });

    test('the same rules as writing', () async {
      final id = _value(await repo.write(body: 'x', kind: NotebookKind.note))
          .id;
      expect(await repo.edit(id, '   '), isA<Err<void>>());
      expect(await repo.edit(id, 'a' * 4001), isA<Err<void>>());
      expect(await repo.edit(id, 'a' * 4000), isA<Ok<void>>());
      expect(await repo.edit('unknown', 'y'), isA<Err<void>>());
    });

    test('a viewer cannot edit', () async {
      final id = _value(await repo.write(body: 'x', kind: NotebookKind.note))
          .id;
      expect(await build(MemberRole.viewer).edit(id, 'y'), isA<Err<void>>());
      expect((await repo.watchEntries().first).single.body, 'x');
    });

    test('a deleted note cannot be edited', () async {
      final id = _value(await repo.write(body: 'x', kind: NotebookKind.note))
          .id;
      await repo.delete(id);
      expect(await repo.edit(id, 'y'), isA<Err<void>>());
    });

    test("another shop's note cannot be edited", () async {
      final id = _value(await repo.write(body: 'x', kind: NotebookKind.note))
          .id;
      final other = build(MemberRole.owner, shopId: 's2');
      expect(await other.edit(id, 'y'), isA<Err<void>>());
    });
  });

  group('who changed it last', () {
    Future<void> member(String id, String name) => db
        .into(db.memberTable)
        .insert(
          MemberTableCompanion.insert(
            shopId: 's1',
            userId: id,
            role: 'editor',
            displayName: Value(name),
          ),
        );

    Map<String, Object?> row({required String updatedBy}) => {
      'id': 'n1',
      'kind': 'note',
      'body': 'rice 5kg',
      'writtenAt': '2026-12-08T02:00:00.000Z',
      'pinned': false,
      'creditId': null,
      'userId': 'u1',
      'updatedBy': updatedBy,
      'updatedAt': '2026-12-08T05:30:00.000Z',
      'deletedAt': null,
      'seq': 1,
    };

    test('another member changed it: their name and when', () async {
      await member('u1', 'ម៉ាក់');
      await member('u2', 'Dara');
      await NotebookDao(db).applyEntries('s1', [row(updatedBy: 'u2')], {});
      final note = (await repo.watchEntries().first).single;
      expect(note.authorName, 'ម៉ាក់');
      expect(note.changedByOther, isTrue);
      expect(note.editorName, 'Dara');
      expect(note.updatedAt, DateTime.utc(2026, 12, 8, 5, 30).toLocal());
    });

    test('the writer changed it: nothing extra to show', () async {
      await member('u1', 'ម៉ាក់');
      await NotebookDao(db).applyEntries('s1', [row(updatedBy: 'u1')], {});
      final note = (await repo.watchEntries().first).single;
      expect(note.changedByOther, isFalse);
    });

    test('a member the phone does not know: no name, still marked', () async {
      await NotebookDao(db).applyEntries('s1', [row(updatedBy: 'u9')], {});
      final note = (await repo.watchEntries().first).single;
      expect(note.changedByOther, isTrue);
      expect(note.editorName, isNull);
    });
  });

  test('a write and a delete each queue one job for a synced Shop', () async {
    final synced = build(MemberRole.owner, syncs: true);
    final entry = _value(
      await synced.write(body: 'x', kind: NotebookKind.note),
    );
    var queued = await jobs();
    expect(queued.single.entityType, SyncEntityType.notebookEntry);
    expect(queued.single.localId, entry.id);

    now = now.add(const Duration(minutes: 1));
    await synced.delete(entry.id);
    queued = await jobs();
    expect(queued.map((j) => j.localId), everyElement(entry.id));
    expect(queued.map((j) => j.operation), contains(SyncOperation.delete));
  });

  test('the stand-in Shop queues nothing', () async {
    await repo.write(body: 'x', kind: NotebookKind.note);
    expect(await jobs(), isEmpty);
  });

  test('restore brings a deleted entry back and queues a put', () async {
    final synced = build(MemberRole.owner, syncs: true);
    final entry = _value(
      await synced.write(body: 'x', kind: NotebookKind.note),
    );
    now = now.add(const Duration(minutes: 1));
    await synced.delete(entry.id);
    expect(await synced.watchEntries().first, isEmpty);

    now = now.add(const Duration(minutes: 1));
    expect(await synced.restore(entry.id), isA<Ok<void>>());
    expect(
      [for (final e in await synced.watchEntries().first) e.id],
      [entry.id],
    );
    // The delete job folds into the put.
    expect((await jobs()).single.operation, SyncOperation.update);
  });

  test('restore refuses a live, unknown or other-Shop entry', () async {
    final entry = _value(await repo.write(body: 'x', kind: NotebookKind.note));
    expect(await repo.restore(entry.id), isA<Err<void>>());
    expect(await repo.restore('nope'), isA<Err<void>>());
    await repo.delete(entry.id);
    final other = build(MemberRole.owner, shopId: 's2', syncs: true);
    expect(await other.restore(entry.id), isA<Err<void>>());
    expect(await repo.watchEntries().first, isEmpty);
    expect(await jobs(), isEmpty);
  });

  test(
    'delete refuses an unknown or other-Shop id and queues nothing',
    () async {
      final entry = _value(
        await repo.write(body: 'x', kind: NotebookKind.note),
      );
      final other = build(MemberRole.owner, shopId: 's2', syncs: true);
      expect(await other.delete(entry.id), isA<Err<void>>());
      expect(await other.delete('nope'), isA<Err<void>>());
      expect(await repo.watchEntries().first, hasLength(1));
      expect(await jobs(), isEmpty);
    },
  );

  test('bidi overrides and control characters are stripped', () async {
    final entry = _value(
      await repo.write(
        body: 'a\u202Eb\u2066c\u0007d\te\r\nf\u0085g',
        kind: NotebookKind.note,
      ),
    );
    expect(entry.body, 'abcd\te\nfg');
  });

  test('U+200B between Khmer words is kept', () async {
    final entry = _value(
      await repo.write(body: 'ទឹក\u200Bត្រជាក់', kind: NotebookKind.note),
    );
    expect(entry.body, 'ទឹក\u200Bត្រជាក់');
  });

  test('a note of only invisible characters is refused', () async {
    for (final body in [
      '\u200B\u200C\u200D\uFEFF',
      ' \u202E\u200B\n',
      '\u0007',
    ]) {
      expect(
        await repo.write(body: body, kind: NotebookKind.note),
        isA<Err<NotebookEntry>>(),
        reason: body.codeUnits.toString(),
      );
    }
    expect(await repo.watchEntries().first, isEmpty);
  });
}
