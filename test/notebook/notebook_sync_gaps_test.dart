// Two phones on one account, one shared in-memory server: what happens when
// they change the same note, and when the server refuses a write.
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy/notebook/notebook.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_net/jabhouy_net.dart';
import 'package:jabhouy_sync/jabhouy_sync.dart';
import 'package:mocktail/mocktail.dart';

class _Connectivity extends Mock implements ConnectivityService {}

class _Scope implements ShopScope {
  @override
  MemberRole get role => MemberRole.owner;
  @override
  String get shopId => 's1';
  @override
  bool get syncs => true;
  @override
  String get userId => 'u1';
}

/// One phone: its own database and outbox, the shared server.
class _Phone {
  _Phone(InMemoryShopSyncApi server, DateTime Function() clock)
    : db = AppDatabase(NativeDatabase.memory()) {
    final dao = NotebookDao(db);
    when(() => connectivity.isOnline).thenAnswer((_) async => online);
    engine = SyncEngine(
      database: db,
      transport: AdapterSyncTransport([
        NotebookEntrySyncAdapter(dao, server, () => 's1'),
      ]),
      changesSource: server,
      changeAppliers: [NotebookEntryChangeApplier(dao)],
      clock: clock,
    );
    repo = NotebookRepository(
      dao,
      _Scope(),
      engine,
      connectivity,
      clock: clock,
    );
  }

  final AppDatabase db;
  final connectivity = _Connectivity();
  bool online = false;
  late final SyncEngine engine;
  late final NotebookRepository repo;

  /// Send the outbox, then read the server, like pull to refresh.
  Future<void> sync() async {
    online = true;
    await engine.drain();
    await engine.pullShop('s1');
  }

  Future<List<NotebookEntry>> notes() => repo.watchEntries().first;
}

String _id(Result<NotebookEntry> r) => (r as Ok<NotebookEntry>).value.id;

void main() {
  late InMemoryShopSyncApi server;
  late _Phone a;
  late _Phone b;
  var now = DateTime(2026, 12, 9, 9);
  DateTime clock() => now;

  setUp(() {
    now = DateTime(2026, 12, 9, 9);
    server = InMemoryShopSyncApi(clock: clock);
    a = _Phone(server, clock);
    b = _Phone(server, clock);
  });

  tearDown(() async {
    await a.db.close();
    await b.db.close();
  });

  group('two phones change the same note', () {
    test('A deletes, then B (offline) restores it: the later change wins on '
        'both phones', () async {
      final id = _id(
        await a.repo.write(body: 'rice 5kg', kind: NotebookKind.note),
      );
      await a.sync();
      await b.sync();

      // B is offline: deletes and then undoes, so it holds a queued put.
      await b.repo.delete(id);
      now = now.add(const Duration(minutes: 1));
      await b.repo.restore(id);

      // Meanwhile A deletes it and that reaches the server first.
      now = now.add(const Duration(minutes: 1));
      await a.repo.delete(id);
      await a.sync();

      // B comes online later: its restore is the last write.
      now = now.add(const Duration(minutes: 1));
      await b.sync();
      await a.sync();

      expect((await b.notes()).map((e) => e.id), [id]);
      expect((await a.notes()).map((e) => e.id), [
        id,
      ], reason: 'the last write on the server reaches A too');
    });

    test('both phones delete the same note: it ends deleted on both, no '
        'stuck jobs', () async {
      final id = _id(
        await a.repo.write(body: 'call supplier', kind: NotebookKind.note),
      );
      await a.sync();
      await b.sync();

      await a.repo.delete(id);
      await b.repo.delete(id);
      await a.sync();
      await b.sync();
      await a.sync();

      expect(await a.notes(), isEmpty);
      expect(await b.notes(), isEmpty);
      expect(await a.engine.unsentCount(), 0);
      expect(await b.engine.unsentCount(), 0);
    });

    test(
      'notes written on both phones at the same moment both survive',
      () async {
        await a.repo.write(body: 'from A', kind: NotebookKind.note);
        await b.repo.write(body: 'from B', kind: NotebookKind.note);
        await a.sync();
        await b.sync();
        await a.sync();

        final onA = (await a.notes()).map((e) => e.body).toSet();
        final onB = (await b.notes()).map((e) => e.body).toSet();
        expect(onA, {'from A', 'from B'});
        expect(onB, onA);
      },
    );
  });

  group('editing', () {
    test('A edits a note: B gets the new words', () async {
      final id = _id(
        await a.repo.write(body: 'rice 5kg', kind: NotebookKind.note),
      );
      await a.sync();
      await b.sync();
      now = now.add(const Duration(minutes: 1));
      await a.repo.edit(id, 'rice 10kg');
      await a.sync();
      await b.sync();
      expect((await b.notes()).single.body, 'rice 10kg');
    });

    test('A edits while B deletes: the later change wins on both', () async {
      final id = _id(
        await a.repo.write(body: 'ice 3 bags', kind: NotebookKind.note),
      );
      await a.sync();
      await b.sync();
      await b.repo.delete(id);
      await b.sync();
      now = now.add(const Duration(minutes: 1));
      // A was offline and edits the copy it still has: its put comes last.
      await a.repo.edit(id, 'ice 4 bags');
      await a.sync();
      await b.sync();
      expect((await a.notes()).single.body, 'ice 4 bags');
      expect((await b.notes()).single.body, 'ice 4 bags');
    });
  });

  group('the server refuses a write', () {
    test('refused (demoted to viewer): the note is kept and marked Not saved, '
        'not retried by itself', () async {
      final id = _id(
        await a.repo.write(body: 'refused note', kind: NotebookKind.note),
      );
      server.failures.add(ShopApiException.forbiddenRole);
      await a.sync();

      final mine = (await a.notes()).single;
      expect(mine.id, id);
      expect(mine.failed, isTrue, reason: 'the row says Not saved yet');
      expect(await a.engine.unsentCount(), 1, reason: 'kept, not dropped');
      expect(server.writes, isEmpty);

      // Draining again does not resend it: it waits for Try again.
      await a.engine.drain();
      expect(server.writes, isEmpty);
      await b.sync();
      expect(await b.notes(), isEmpty);
    });

    test(
      'Try again after the role is back: sent, and Not saved clears',
      () async {
        final id = _id(
          await a.repo.write(body: 'refused note', kind: NotebookKind.note),
        );
        server.failures.add(ShopApiException.forbiddenRole);
        await a.sync();
        expect((await a.notes()).single.failed, isTrue);

        expect(await a.repo.retry(id), isA<Ok<void>>());
        await a.sync();
        expect((await a.notes()).single.failed, isFalse);
        expect(await a.engine.unsentCount(), 0);
        await b.sync();
        expect((await b.notes()).map((e) => e.body), ['refused note']);
      },
    );

    test('Try again while still refused: stays Not saved', () async {
      final id = _id(
        await a.repo.write(body: 'still refused', kind: NotebookKind.note),
      );
      server.failures.add(ShopApiException.forbiddenRole);
      await a.sync();
      server.failures.add(ShopApiException.forbiddenRole);
      await a.repo.retry(id);
      await a.sync();
      expect((await a.notes()).single.failed, isTrue);
      expect(await a.engine.unsentCount(), 1);
    });

    test('a note still failing (server error) also shows Not saved', () async {
      await a.repo.write(body: 'flaky', kind: NotebookKind.note);
      server.failures.add(const AppException('Server error', statusCode: 500));
      a.online = true;
      await a.engine.drain();
      expect((await a.notes()).single.failed, isTrue);
    });

    test('Try again with nothing waiting is an error, not a crash', () async {
      final id = _id(await a.repo.write(body: 'sent', kind: NotebookKind.note));
      await a.sync();
      expect(await a.repo.retry(id), isA<Err<void>>());
    });

    test('removed from the shop: its notes leave the phone', () async {
      await a.repo.write(body: 'shop secret', kind: NotebookKind.note);
      await a.sync();
      expect(await a.notes(), isNotEmpty);

      await a.repo.write(body: 'one more', kind: NotebookKind.note);
      // The real server refuses both the write and the pull after removal.
      server.failures
        ..add(ShopApiException.notMember)
        ..add(ShopApiException.notMember);
      await a.sync();

      final rows = await a.db.select(a.db.notebookEntryTable).get();
      expect(rows, isEmpty, reason: 'a removed member keeps no shop notes');
    });

    test('a 409 (id taken by another shop) is dropped, not retried', () async {
      await a.repo.write(body: 'clashing id', kind: NotebookKind.note);
      server.failures.add(const ShopApiException('id_in_use', 409));
      await a.sync();
      expect(await a.engine.unsentCount(), 0);
      expect(await a.engine.failedJobs(), isEmpty);
    });

    test('a server error (500) is kept and sent again later', () async {
      await a.repo.write(body: 'retry me', kind: NotebookKind.note);
      server.failures.add(const AppException('Server error', statusCode: 500));
      a.online = true;
      await a.engine.drain();
      expect(await a.engine.unsentCount(), 1, reason: 'kept for a retry');

      now = now.add(const Duration(hours: 1));
      await a.engine.retryNow();
      await a.engine.drain();
      expect(await a.engine.unsentCount(), 0);
      expect(server.writes.single, startsWith('put notebookEntry'));
    });
  });
}
