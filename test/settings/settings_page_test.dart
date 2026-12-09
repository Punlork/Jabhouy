import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy/app/app.dart';
import 'package:jabhouy/auth/auth.dart';
import 'package:jabhouy/membership/membership.dart';
import 'package:jabhouy/settings/settings.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_shop/jabhouy_shop.dart';
import 'package:jabhouy_sync/jabhouy_sync.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubMeApi implements MeApi {
  const _StubMeApi(this.role);

  final MemberRole role;

  @override
  Future<Result<List<ShopMembership>>> shops(String userId) async =>
      Ok([ShopMembership(id: 's1', name: 'ហាងម្តាយ', role: role)]);
}

class _MockAppBloc extends MockBloc<AppEvent, AppState> implements AppBloc {}

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class _MockSignoutBloc extends MockBloc<SignoutEvent, SignoutState>
    implements SignoutBloc {}

class _MockSyncEngine extends Mock implements SyncEngine {}

class _MockPriceSettings extends MockCubit<PriceSettings?>
    implements PriceSettingsCubit {}

class _MockCategories extends MockCubit<List<ItemCategory>?>
    implements CategoriesCubit {}

void main() {
  late _MockAppBloc app;
  late _MockSignoutBloc signout;
  late _MockSyncEngine engine;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'Jabhouy',
      packageName: 'com.pl.shop_management',
      version: '1.0.27',
      buildNumber: '32',
      buildSignature: '',
    );
    await getIt.reset();
    final shop = CurrentShop(const FakeMeApi());
    await shop.load('u1');
    engine = _MockSyncEngine();
    when(engine.unsentCount).thenAnswer((_) async => 0);
    when(engine.retryNow).thenAnswer((_) async {});
    when(engine.drain).thenAnswer((_) async => 0);
    getIt
      ..registerSingleton<FeatureFlags>(const FixedFeatureFlags({}))
      ..registerSingleton(shop)
      ..registerSingleton<SyncEngine>(engine);
    app = _MockAppBloc();
    when(() => app.state).thenReturn(
      const AppState(
        locale: Locale('km'),
        isGridView: false,
        isDarkMode: false,
        isAppLogCaptureEnabled: false,
        isNetworkLogCaptureEnabled: false,
        deviceRole: DeviceRole.main,
      ),
    );
    signout = _MockSignoutBloc();
    when(() => signout.state).thenReturn(SignoutInitial());
  });

  tearDown(getIt.reset);

  Future<void> pumpPage(WidgetTester tester) async {
    final auth = _MockAuthBloc();
    when(() => auth.state).thenReturn(
      const Authenticated(User(id: 'u1', name: 'ដារ៉ា', username: 'dara')),
    );
    final prices = _MockPriceSettings();
    when(() => prices.state).thenReturn(
      const PriceSettings(useWholesale: true),
    );
    final categories = _MockCategories();
    when(() => categories.state).thenReturn(const [
      ItemCategory(id: 'a', name: 'ភេសជ្ជៈ'),
      ItemCategory(id: 'b', name: 'អង្ករ', hidden: true),
    ]);
    await tester.binding.setSurfaceSize(const Size(390, 1100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AppBloc>.value(value: app),
          BlocProvider<AuthBloc>.value(value: auth),
          BlocProvider<SignoutBloc>.value(value: signout),
          BlocProvider<PriceSettingsCubit>.value(value: prices),
          BlocProvider<CategoriesCubit>.value(value: categories),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          locale: const Locale('km'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const SettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('profile card shows the user and their role', (tester) async {
    await pumpPage(tester);

    expect(find.text('ដារ៉ា'), findsOneWidget);
    expect(find.text('ម្ចាស់ហាង'), findsOneWidget);
  });

  testWidgets('the prices row sums up the shop settings', (tester) async {
    await pumpPage(tester);

    expect(find.text('តម្លៃ និងរូបិយប័ណ្ណ'), findsOneWidget);
    expect(find.text(r'$1 = 4,000 ៛ · លក់ដុំ · ដើម'), findsOneWidget);
  });

  testWidgets('the categories row counts every category', (tester) async {
    await pumpPage(tester);

    expect(find.text('ប្រភេទទំនិញ និងពាក្យកាត់'), findsOneWidget);
    expect(find.text('2 ប្រភេទ'), findsOneWidget);
  });

  testWidgets('sign out asks first', (tester) async {
    await pumpPage(tester);

    await tester.tap(find.text('ចាកចេញ'));
    await tester.pumpAndSettle();
    expect(find.text('តើអ្នកប្រាកដថាចង់ចាកចេញទេ?'), findsOneWidget);
    await tester.tap(find.text('ចាកចេញ').last);
    await tester.pumpAndSettle();
    verify(() => signout.add(const SignoutSubmitted())).called(1);
  });

  group('sign out with changes not yet sent', () {
    setUp(() {
      when(engine.unsentCount).thenAnswer((_) async => 3);
    });

    testWidgets('warns that they will be deleted from this phone', (
      tester,
    ) async {
      await pumpPage(tester);

      await tester.tap(find.text('ចាកចេញ'));
      await tester.pumpAndSettle();

      final l10n = lookupAppLocalizations(const Locale('km'));
      expect(find.text(l10n.signOutUnsentChanges(3)), findsOneWidget);
      expect(find.text('តើអ្នកប្រាកដថាចង់ចាកចេញទេ?'), findsNothing);
    });

    testWidgets('sends the queue before asking', (tester) async {
      await pumpPage(tester);

      await tester.tap(find.text('ចាកចេញ'));
      await tester.pumpAndSettle();

      verifyInOrder([engine.retryNow, engine.drain]);
    });

    testWidgets('no warning when the queue empties', (tester) async {
      var calls = 0;
      when(engine.unsentCount).thenAnswer((_) async => calls++ == 0 ? 3 : 0);
      await pumpPage(tester);

      await tester.tap(find.text('ចាកចេញ'));
      await tester.pumpAndSettle();

      expect(find.text('តើអ្នកប្រាកដថាចង់ចាកចេញទេ?'), findsOneWidget);
    });

    testWidgets('cancel keeps the account signed in', (tester) async {
      await pumpPage(tester);

      await tester.tap(find.text('ចាកចេញ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('បោះបង់'));
      await tester.pumpAndSettle();

      verifyNever(() => signout.add(const SignoutSubmitted()));
    });

    testWidgets('sign out still signs out', (tester) async {
      await pumpPage(tester);

      await tester.tap(find.text('ចាកចេញ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ចាកចេញ').last);
      await tester.pumpAndSettle();

      verify(() => signout.add(const SignoutSubmitted())).called(1);
    });

    test('the English warning counts one and many', () {
      final l10n = lookupAppLocalizations(const Locale('en'));
      expect(
        l10n.signOutUnsentChanges(3),
        '3 changes have not been sent yet. '
        'Signing out deletes them from this phone.',
      );
      expect(
        l10n.signOutUnsentChanges(1),
        '1 change has not been sent yet. '
        'Signing out deletes it from this phone.',
      );
    });
  });

  group('with server shops', () {
    Future<void> useShop(MemberRole role) async {
      final shop = CurrentShop(_StubMeApi(role));
      await shop.load('u1');
      getIt
        ..unregister<FeatureFlags>()
        ..unregister<CurrentShop>()
        ..registerSingleton<FeatureFlags>(
          const FixedFeatureFlags({Feature.serverShops}),
        )
        ..registerSingleton(shop);
    }

    testWidgets('an owner can switch shops and manage members', (tester) async {
      await useShop(MemberRole.owner);
      await pumpPage(tester);

      expect(find.text('ប្តូរហាង'), findsOneWidget);
      expect(find.text('សមាជិក និងសិទ្ធិ'), findsOneWidget);
    });

    testWidgets('a viewer can switch shops but not manage members', (
      tester,
    ) async {
      await useShop(MemberRole.viewer);
      await pumpPage(tester);

      expect(find.text('ប្តូរហាង'), findsOneWidget);
      expect(find.text('សមាជិក និងសិទ្ធិ'), findsNothing);
    });
  });

  testWidgets('without server shops there is no switcher or members row', (
    tester,
  ) async {
    await pumpPage(tester);

    expect(find.text('ប្តូរហាង'), findsNothing);
    expect(find.text('សមាជិក និងសិទ្ធិ'), findsNothing);
  });
}
