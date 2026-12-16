// Home keeps the tab the user was on after a pushed page closes.
//
// Reported: open the app, Shop tab -> Credit tab -> a credit -> Edit (the
// form page) -> back or swipe back landed on Shop instead of Credit, only
// the first time after a cold start.
//
// Cause: on a cold start Home is built while sign-in is still loading, under
// a MultiBlocProvider keyed on CurrentShop's id and role (see
// AppRouter's home route). CurrentShop.load set the Shop without notifying,
// so the key stayed "null:null" until the route rebuilt for the first pushed
// page, which replaced Home and its blocs with fresh ones on the Shop tab.
import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:jabhouy/app/app.dart';
import 'package:jabhouy/auth/auth.dart';
import 'package:jabhouy/credit/credit.dart';
import 'package:jabhouy/home/views/home_page.dart';
import 'package:jabhouy/membership/membership.dart';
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
  testWidgets('back from the credit form after a cold start stays on the Credit tab', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final db = AppDatabase(NativeDatabase.memory());
    final connectivity = _Connectivity();
    when(() => connectivity.isOnline).thenAnswer((_) async => false);
    final engine = SyncEngine(database: db, transport: AdapterSyncTransport([]));
    final scope = _Scope();
    final credits = CreditRepository(CreditDao(db), scope, engine, connectivity);
    await credits.saveCustomer(const CreditCustomer(id: 'bol', name: 'Bol'));
    await credits.saveCredit(
      Credit(
        id: 'c1',
        customerId: 'bol',
        currency: Currency.khr,
        khrPerUsd: 4000,
        takenAt: DateTime.utc(2026, 12, 1, 4),
        amount: 23000,
      ),
    );

    getIt
      ..registerSingleton<FeatureFlags>(const FixedFeatureFlags({}))
      ..registerSingleton<SyncEngine>(engine)
      ..registerSingleton<CreditRepository>(credits)
      ..registerSingleton<ConnectivityService>(connectivity);
    addTearDown(getIt.reset);

    // Cold start: sign-in is still loading when Home is first built.
    final authStates = StreamController<AuthState>();
    addTearDown(authStates.close);
    final auth = _Auth();
    whenListen(auth, authStates.stream, initialState: AuthLoading());
    final app = _App();
    whenListen(
      app,
      const Stream<AppState>.empty(),
      initialState: const AppState(
        locale: Locale('en'),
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

    final currentShop = CurrentShop(const FakeMeApi());
    final items = ItemListCubit(ItemRepository(ItemDao(db), scope, engine, connectivity), scope);
    final creditList = CreditListCubit(credits);
    final notebook = NotebookCubit(NotebookRepository(NotebookDao(db), scope, engine, connectivity));

    // The same wrapping as AppRouter's home route: Home and its blocs are
    // rebuilt when the Shop or role changes.
    final router = GoRouter(
      initialLocation: AppRoutes.home.toPath,
      routes: [
        GoRoute(
          path: AppRoutes.home.toPath,
          name: AppRoutes.home,
          builder: (context, state) => ListenableBuilder(
            listenable: currentShop,
            builder: (context, _) => MultiBlocProvider(
              key: ValueKey('${currentShop.shopId}:${currentShop.role}'),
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
          routes: [
            GoRoute(
              path: AppRoutes.formCredit.toPath,
              name: AppRoutes.formCredit,
              builder: (context, state) => Scaffold(appBar: AppBar(title: const Text('Credit form'))),
            ),
          ],
        ),
      ],
    );

    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    bool creditTabShowing() => find.byType(CreditView).hitTestable().evaluate().isNotEmpty;

    final l10n = lookupAppLocalizations(const Locale('en'));
    await tester.pumpWidget(
      MaterialApp.router(
        theme: AppTheme.lightTheme,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    );
    await settle();

    // What AuthBloc does: load the Shop, then report signed in.
    await currentShop.load('u1');
    authStates.add(const Authenticated(User(id: 'u1', name: 'Owner')));
    await settle();
    expect(creditTabShowing(), isFalse, reason: 'opens on Shop');

    await tester.tap(find.text(l10n.credit).last);
    await settle();
    expect(creditTabShowing(), isTrue);

    await tester.tap(find.text('Bol').first);
    await settle();
    await tester.tap(find.widgetWithText(OutlinedButton, l10n.creditEditButton));
    await settle();
    expect(find.text('Credit form'), findsOneWidget);

    // System back, which is also what the swipe-back gesture sends.
    unawaited(tester.binding.handlePopRoute());
    await settle();

    expect(find.text('Credit form'), findsNothing);
    expect(creditTabShowing(), isTrue, reason: 'back returns to the Credit tab');

    // Unmount so no list still watches the in-memory database. It is not
    // closed: Drift's close never completes under the test's fake clock,
    // and the database goes with the test.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  });
}
