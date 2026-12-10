import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy/notebook/notebook.dart';
import 'package:jabhouy_core/jabhouy_core.dart';

Map<String, Object?> _row(String id, {String body = 'ok'}) => {
  'id': id,
  'kind': 'note',
  'body': body,
  'writtenAt': '2026-12-08T02:00:00.000Z',
  'updatedAt': '2026-12-08T02:00:00.000Z',
  'seq': 1,
};

void main() {
  late AppDatabase db;
  late List<String> logs;
  late NotebookDao dao;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    logs = [];
    dao = NotebookDao(db, log: logs.add);
  });
  tearDown(() => db.close());

  Future<List<String>> ids(String shopId) async => [
    for (final e in await dao.watchEntries(shopId).first) e.id,
  ];

  test('a row that does not parse is skipped and logged without its body; '
      'the rest apply', () async {
    await dao.applyEntries('s1', [
      _row('a'),
      {..._row('bad', body: 'SECRET words'), 'writtenAt': 'not a date'},
      {..._row('b'), 'kind': null},
      {..._row('c'), 'seq': 'one'},
      {'body': 'no id SECRET'},
      {'id': 7, 'body': 'SECRET'},
      {..._row('d'), 'deletedAt': 12},
      _row('e'),
    ], const {});

    expect(await ids('s1'), ['a', 'e']);
    expect(logs, hasLength(6));
    expect(logs.first, contains('bad'));
    expect(logs.first, contains('writtenAt'));
    expect(logs.join(), isNot(contains('SECRET')));
  });

  test(
    "a server row cannot overwrite or delete another Shop's entry",
    () async {
      await dao.applyEntries('s2', [_row('x', body: 'two')], const {});

      await dao.applyEntries('s1', [_row('x', body: 'one')], const {});
      await dao.applyEntries('s1', [
        {..._row('x'), 'deletedAt': '2026-12-08T03:00:00.000Z'},
      ], const {});

      final kept = await dao.watchEntries('s2').first;
      expect(kept.single.body, 'two');
    },
  );

  test("markEntryDeleted and restoreEntry need the entry's Shop", () async {
    await dao.applyEntries('s1', [_row('x')], const {});
    final now = DateTime.utc(2026, 12, 8);

    expect(await dao.markEntryDeleted('s2', 'x', now, 'u1'), 0);
    expect(await ids('s1'), ['x']);
    expect(await dao.markEntryDeleted('s1', 'x', now, 'u1'), 1);
    expect(await ids('s1'), isEmpty);
    expect(await dao.restoreEntry('s2', 'x', now, 'u1'), 0);
    expect(await dao.restoreEntry('s1', 'x', now, 'u1'), 1);
    expect(await ids('s1'), ['x']);
  });

  group('customer on a note', () {
    final now = DateTime.utc(2026, 12, 10, 9);

    Future<void> customer(String shopId, String id, String name) => db
        .into(db.customerTable)
        .insert(
          CustomerTableCompanion.insert(id: id, shopId: shopId, name: name),
        );

    Future<NotebookEntry> only(String shopId) async =>
        (await dao.watchEntries(shopId).first).single;

    test('a saved note keeps its customer and reads back the name', () async {
      await customer('s1', 'c1', 'Bol');
      await dao.saveEntry(
        's1',
        NotebookEntry(
          id: 'n1',
          kind: NotebookKind.note,
          body: '2 cases',
          writtenAt: now,
          customerId: 'c1',
        ),
        now: now,
      );
      final entry = await only('s1');
      expect(entry.customerId, 'c1');
      expect(entry.customerName, 'Bol');
    });

    test("another Shop's customer with the same id gives no name", () async {
      await customer('s2', 'c1', 'Not ours');
      await dao.applyEntries('s1', [
        {..._row('n1'), 'customerId': 'c1'},
      ], const {});
      final entry = await only('s1');
      expect(entry.customerId, 'c1');
      expect(entry.customerName, isNull);
    });

    test(
      "a server row without customerId keeps the phone's customer",
      () async {
        // Before jabhouy-api stores the field, /changes has no customerId.
        await customer('s1', 'c1', 'Bol');
        await dao.applyEntries('s1', [
          {..._row('n1'), 'customerId': 'c1'},
        ], const {});
        await dao.applyEntries('s1', [_row('n1', body: 'edited')], const {});
        final entry = await only('s1');
        expect(entry.body, 'edited');
        expect(entry.customerId, 'c1');
      },
    );

    test('a server row with customerId null clears it', () async {
      await dao.applyEntries('s1', [
        {..._row('n1'), 'customerId': 'c1'},
      ], const {});
      await dao.applyEntries('s1', [
        {..._row('n1'), 'customerId': null},
      ], const {});
      expect((await only('s1')).customerId, isNull);
    });

    test('a customerId that is not text is a bad row, skipped', () async {
      await dao.applyEntries('s1', [
        {..._row('n1'), 'customerId': 42},
      ], const {});
      expect(await ids('s1'), isEmpty);
      expect(logs.single, contains('customerId'));
    });
  });
}
