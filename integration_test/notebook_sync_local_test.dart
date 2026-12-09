// Notebook sync against the LOCAL API (jabhouy-api `wrangler dev` on
// 127.0.0.1:8788, local D1): the real repository, outbox, adapter and
// /changes applier, with in-memory Drift databases. No UI.
//
//   fvm flutter test integration_test/notebook_sync_local_test.dart -d <iOS simulator>
//
// The iOS simulator shares the Mac's 127.0.0.1; an Android emulator would
// need 10.0.2.2. Each run signs up a fresh throwaway account.
import 'package:drift/native.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:jabhouy/app/service/user_scoped_shop_sync_api.dart';
import 'package:jabhouy/notebook/notebook.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_net/jabhouy_net.dart';
import 'package:jabhouy_sync/jabhouy_sync.dart';
import 'package:mocktail/mocktail.dart';

class _Connectivity extends Mock implements ConnectivityService {}

class _Scope implements ShopScope {
  _Scope(this.shopId, this.userId);
  @override
  final String shopId;
  @override
  final String userId;
  @override
  MemberRole get role => MemberRole.owner;
  @override
  bool get syncs => true;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late ApiService api;
  late String shopId;
  late String userId;

  setUpAll(() async {
    dotenv.testLoad(fileInput: 'BASE_URL=http://localhost:8788');
    api = ApiService();
    await api.cookies.clearCookies();
    final tag = DateTime.now().millisecondsSinceEpoch;
    final signup = await api.post<Map<String, dynamic>>(
      '/auth/sign-up/email',
      body: {
        'name': 'Sync Test',
        'email': 'sync$tag@example.com',
        'username': 'sync$tag',
        'password': 'password1234',
      },
      showSnackBar: false,
      parser: (v) => (v as Map).cast<String, dynamic>(),
    );
    expect(signup.success, isTrue, reason: 'sign up: ${signup.message}');
    final me = await api.get<Map<String, dynamic>>(
      '/me',
      showSnackBar: false,
      parser: (v) => (v as Map).cast<String, dynamic>(),
    );
    userId = ((me.data!['user'] as Map)['id']) as String;
    shopId = (((me.data!['shops'] as List).first as Map)['id']) as String;
  });

  /// One phone: its own database, outbox and engine.
  ({AppDatabase db, NotebookDao dao, SyncEngine engine, NotebookRepository repo})
  phone({bool online = true}) {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final dao = NotebookDao(db);
    final shopSync = UserScopedShopSyncApi(api, shopScoped: true);
    final engine = SyncEngine(
      database: db,
      transport: AdapterSyncTransport([
        NotebookEntrySyncAdapter(dao, shopSync, () => shopId),
      ]),
      changesSource: shopSync,
      changeAppliers: [NotebookEntryChangeApplier(dao)],
    );
    final connectivity = _Connectivity();
    when(() => connectivity.isOnline).thenAnswer((_) async => online);
    final repo = NotebookRepository(
      dao,
      _Scope(shopId, userId),
      engine,
      connectivity,
    );
    return (db: db, dao: dao, engine: engine, repo: repo);
  }

  /// The server's notebook rows for this Shop, from the first pull.
  Future<Map<String, Map<String, dynamic>>> serverRows() async {
    final res = await api.get<Map<String, dynamic>>(
      '/shops/$shopId/changes',
      showSnackBar: false,
      parser: (v) => (v as Map).cast<String, dynamic>(),
    );
    expect(res.success, isTrue, reason: '/changes: ${res.message}');
    return {
      for (final r in res.data!['notebook'] as List)
        (r as Map)['id'] as String: r.cast<String, dynamic>(),
    };
  }

  testWidgets('write reaches the server, delete leaves a tombstone, '
      'undo brings it back', (tester) async {
    final p = phone();
    final written = await p.repo.write(
      body: 'លោកសុខ ជំពាក់ 5000៛',
      kind: NotebookKind.debt,
      pinned: true,
    );
    final entry = (written as Ok<NotebookEntry>).value;
    await p.engine.drain();
    expect(await p.engine.unsentCount(), 0);

    var row = (await serverRows())[entry.id]!;
    expect(row['body'], 'លោកសុខ ជំពាក់ 5000៛');
    expect(row['kind'], 'debt');
    expect(row['pinned'], isTrue);
    expect(row['userId'], userId);
    expect(row['deletedAt'], isNull);

    expect(await p.repo.delete(entry.id), isA<Ok<void>>());
    await p.engine.drain();
    expect(await p.engine.unsentCount(), 0);
    expect((await serverRows())[entry.id]!['deletedAt'], isNotNull);

    expect(await p.repo.restore(entry.id), isA<Ok<void>>());
    await p.engine.drain();
    row = (await serverRows())[entry.id]!;
    expect(row['deletedAt'], isNull);
  });

  testWidgets('a reinstall gets the notes back, and not the deleted ones', (
    tester,
  ) async {
    final first = phone();
    final kept = (await first.repo.write(
      body: 'keep me',
      kind: NotebookKind.note,
    ) as Ok<NotebookEntry>).value;
    final gone = (await first.repo.write(
      body: 'delete me',
      kind: NotebookKind.note,
    ) as Ok<NotebookEntry>).value;
    await first.repo.delete(gone.id);
    await first.engine.drain();

    final fresh = phone();
    await fresh.engine.pullShop(shopId);
    final back = await fresh.dao.entryById(kept.id);
    expect(back?.body, 'keep me');
    expect(back?.createdBy, userId);
    expect(await fresh.dao.entryById(gone.id), isNull);
  });

  testWidgets('sign-out sends a note written offline before clearing', (
    tester,
  ) async {
    final p = phone(online: false);
    final offline = (await p.repo.write(
      body: 'written offline',
      kind: NotebookKind.supplier,
    ) as Ok<NotebookEntry>).value;
    expect(await p.engine.unsentCount(), 1);

    // What the settings page does before it asks (settings_page.dart).
    await p.engine.retryNow();
    await p.engine.drain().timeout(const Duration(seconds: 20));

    expect(await p.engine.unsentCount(), 0);
    expect((await serverRows())[offline.id]?['body'], 'written offline');
  });
}
