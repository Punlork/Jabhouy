// The Notebook is paper: a page never scrolls up and down, its search bar
// stays put, and a swipe turns the page.
//
// Reported with a screen recording: dragging a long page slid the search bar
// away and back and threw the page to its newest note.
import 'package:bloc_test/bloc_test.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy/app/app.dart';
import 'package:jabhouy/auth/auth.dart';
import 'package:jabhouy/credit/credit.dart';
import 'package:jabhouy/home/views/home_page.dart';
import 'package:jabhouy/notebook/notebook.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_net/jabhouy_net.dart';
import 'package:jabhouy_shop/jabhouy_shop.dart';
import 'package:jabhouy_sync/jabhouy_sync.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Connectivity extends Mock implements ConnectivityService {}

class _Auth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class _App extends MockBloc<AppEvent, AppState> implements AppBloc {}

class _Signout extends MockBloc<SignoutEvent, SignoutState> implements SignoutBloc {}

class _Shop extends MockBloc<ShopEvent, ShopState> implements ShopBloc {}

class _Category extends MockBloc<CategoryEvent, CategoryState> implements CategoryBloc {}

class _Scope implements ShopScope {
  @override
  MemberRole get role => MemberRole.owner;
  @override
  String get shopId => 's1';
  @override
  bool get syncs => false;
  @override
  String get userId => 'u1';
}

void main() {
  // The bottom bar only fits a phone in the app's own font (the test font is
  // about twice as wide).
  setUpAll(() async {
    final font = FontLoader('KantumruyPro')..addFont(rootBundle.load('fonts/KantumruyPro-Regular.ttf'));
    await font.load();
  });

  testWidgets('a Notebook page does not scroll; a swipe turns it', (tester) async {
    tester.view.physicalSize = const Size(390, 860) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final db = AppDatabase(NativeDatabase.memory());
    final connectivity = _Connectivity();
    when(() => connectivity.isOnline).thenAnswer((_) async => false);
    final engine = SyncEngine(database: db, transport: AdapterSyncTransport([]));
    final scope = _Scope();
    final notes = NotebookRepository(NotebookDao(db), scope, engine, connectivity);
    final start = DateTime.now().subtract(const Duration(minutes: 10));
    for (var i = 0; i < 6; i++) {
      await notes.write(
        body: 'note $i\nrice\nwater\nice\nsugar',
        kind: NotebookKind.note,
        writtenAt: start.add(Duration(minutes: i)),
      );
    }

    final credits = CreditRepository(CreditDao(db), scope, engine, connectivity);
    getIt
      ..registerSingleton<FeatureFlags>(const FixedFeatureFlags({Feature.notebook}))
      ..registerSingleton<SyncEngine>(engine)
      ..registerSingleton<CreditRepository>(credits)
      ..registerSingleton<ConnectivityService>(connectivity);
    addTearDown(getIt.reset);

    final auth = _Auth();
    whenListen(
      auth,
      const Stream<AuthState>.empty(),
      initialState: const Authenticated(User(id: 'u1', name: 'Owner')),
    );
    final app = _App();
    whenListen(
      app,
      const Stream<AppState>.empty(),
      initialState: const AppState(
        locale: Locale('km'),
        isGridView: false,
        isDarkMode: false,
        isAppLogCaptureEnabled: false,
        isNetworkLogCaptureEnabled: false,
        deviceRole: DeviceRole.main,
      ),
    );
    final signout = _Signout();
    whenListen(signout, const Stream<SignoutState>.empty(), initialState: SignoutInitial());
    final shop = _Shop();
    whenListen(shop, const Stream<ShopState>.empty(), initialState: const ShopInitial());
    final category = _Category();
    whenListen(category, const Stream<CategoryState>.empty(), initialState: const CategoryInitial());

    final items = ItemListCubit(ItemRepository(ItemDao(db), scope, engine, connectivity), scope);
    final creditList = CreditListCubit(credits);
    final notebook = NotebookCubit(notes);

    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    final l10n = lookupAppLocalizations(const Locale('km'));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        locale: const Locale('km'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>.value(value: auth),
            BlocProvider<AppBloc>.value(value: app),
            BlocProvider<SignoutBloc>.value(value: signout),
            BlocProvider<ShopBloc>.value(value: shop),
            BlocProvider<CategoryBloc>.value(value: category),
            BlocProvider.value(value: items),
            BlocProvider.value(value: creditList),
            BlocProvider.value(value: notebook),
          ],
          child: const HomePage(),
        ),
      ),
    );
    await settle();
    await tester.tap(find.text(l10n.notebook).last);
    await settle();

    final paper = find.byType(NotebookPaper);
    NotebookPaper page() => tester.widget(paper);
    final resting = tester.getRect(paper);
    final newest = page().page.number;
    expect(newest, greaterThan(1), reason: 'six tall notes take more than a page');
    expect(find.textContaining('note 5'), findsOneWidget, reason: 'opens on the newest');

    final note = find.textContaining('note 5');
    final at = tester.getRect(note);
    for (final dy in [600.0, -600.0, 30.0]) {
      await tester.drag(paper, Offset(0, dy));
      await tester.pump(const Duration(milliseconds: 40));
      expect(tester.getRect(note), at);
      expect(tester.getRect(paper), resting);
      await settle();
    }
    expect(find.byType(ShopHeader).hitTestable(), findsOneWidget);

    final seen = <String>{};
    for (var number = newest; number >= 1; number--) {
      expect(page().page.number, number);
      for (final line in page().page.lines.whereType<EntryLine>()) {
        seen.add(line.entry.body);
      }
      await tester.fling(paper, const Offset(300, 0), 1500);
      await settle();
    }
    expect(seen, hasLength(6));

    // Unmount so no list still watches the in-memory database.
    await tester.pumpWidget(const SizedBox.shrink());
    await settle();
  });
}
