import 'package:get_it/get_it.dart';
import 'package:jabhouy/app/app.dart';
import 'package:jabhouy/app/service/database/database_connection.dart';
import 'package:jabhouy/app/service/user_scoped_shop_sync_api.dart';
import 'package:jabhouy/assistant/assistant.dart';
import 'package:jabhouy/auth/auth.dart';
import 'package:jabhouy/credit/credit.dart';
import 'package:jabhouy/income/income.dart';
import 'package:jabhouy/membership/membership.dart';
import 'package:jabhouy/notebook/notebook.dart';
import 'package:jabhouy/profile/profile.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_net/jabhouy_net.dart';
import 'package:jabhouy_shop/jabhouy_shop.dart';
import 'package:jabhouy_sync/jabhouy_sync.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

final getIt = GetIt.instance;

const _voiceLanguageKey = 'voice_language';

Future<void> setupDependencies() async {
  final apiService = ApiService();
  await apiService.cookies.initCookies();
  getIt.registerSingleton(await SharedPreferences.getInstance());
  // The voice sheet opens in the last language picked, across restarts.
  final prefs = getIt<SharedPreferences>();
  getIt.registerSingleton(
    VoiceLanguage(prefs.getString(_voiceLanguageKey))..addListener(() {
      prefs.setString(_voiceLanguageKey, getIt<VoiceLanguage>().value);
    }),
  );
  getIt
    // Read through the interface so a runtime source can replace this
    // one line; see FeatureFlags.
    ..registerSingleton<FeatureFlags>(const BuildTimeFeatureFlags())
    ..registerSingleton<ApiService>(apiService)
    ..registerSingleton<AppLogService>(AppLogService.instance)
    ..registerSingleton<NetworkInspectorService>(
      NetworkInspectorService.instance,
    )
    ..registerSingleton<AppDatabase>(AppDatabase(openAppDatabaseConnection()))
    ..registerSingleton(ConnectivityService())
    ..registerLazySingleton(() => UploadService(getIt<ApiService>()))
    ..registerLazySingleton(() => ProfileService(getIt<ApiService>()))
    // Flip FEATURE_SERVER_SHOPS in config/features/<flavor>.json to switch.
    ..registerLazySingleton(
      () => meApiFor(getIt<FeatureFlags>(), getIt<ApiService>()),
    )
    ..registerLazySingleton(() => CurrentShop(getIt<MeApi>()))
    ..registerLazySingleton(() => MembershipApi(getIt<ApiService>()))
    ..registerLazySingleton(
      () => AuthService(
        getIt<ApiService>(),
        getIt<ConnectivityService>(),
        flags: getIt<FeatureFlags>(),
      ),
    )
    ..registerLazySingleton(NotificationTrackingBridge.new)
    ..registerLazySingleton(
      () => NotificationDiagnosticsService(getIt<NotificationTrackingBridge>()),
    )
    ..registerLazySingleton(
      () => FcmService(
        getIt<ApiService>(),
        getIt<NotificationDiagnosticsService>(),
      ),
    )
    ..registerLazySingleton(
      () => FirebaseIncomeSyncService(
        getIt<ConnectivityService>(),
        getIt<AuthService>(),
        getIt<FcmService>(),
        getIt<NotificationDiagnosticsService>(),
      ),
    )
    ..registerLazySingleton(() => ShopDao(getIt<AppDatabase>()))
    ..registerLazySingleton(() => ShopApi(getIt<ApiService>()))
    ..registerLazySingleton(() => CategoryDao(getIt<AppDatabase>()))
    ..registerLazySingleton(() => CategoryApi(getIt<ApiService>()))
    ..registerLazySingleton(() => IncomeDao(getIt<AppDatabase>()))
    ..registerLazySingleton(() => IncomeApi(getIt<ApiService>()))
    ..registerLazySingleton(() => CreditDao(getIt<AppDatabase>()))
    ..registerLazySingleton(() => NotebookDao(getIt<AppDatabase>()))
    // The server for Shop-scoped data. To go live (jabhouy-api #3–#8),
    // register an HTTP `ShopSyncApi` here instead; nothing else changes.
    ..registerLazySingleton<ShopSyncApi>(
      () => getIt<FeatureFlags>().isEnabled(Feature.userScopedApi)
          ? UserScopedShopSyncApi(
              getIt<ApiService>(),
              shopScoped: getIt<FeatureFlags>().isEnabled(Feature.serverShops),
            )
          : InMemoryShopSyncApi(),
    )
    // One engine for the whole app: the outbox is one queue, and ordering
    // a shop item after its category only works if both drain together.
    ..registerLazySingleton(() {
      final shop = ShopSyncAdapter(getIt<ShopDao>(), getIt<ShopApi>());
      final category = CategorySyncAdapter(
        getIt<CategoryDao>(),
        getIt<CategoryApi>(),
      );
      final items = getIt<ItemDao>();
      final credits = getIt<CreditDao>();
      final shopSync = getIt<ShopSyncApi>();
      String shopId() => getIt<CurrentShop>().shopId!;
      return SyncEngine(
        database: getIt<AppDatabase>(),
        transport: AdapterSyncTransport([
          shop,
          category,
          ItemSyncAdapter(items, shopSync, shopId),
          ItemCategorySyncAdapter(items, shopSync, shopId),
          ShopSettingsSyncAdapter(items, shopSync),
          CreditCustomerSyncAdapter(credits, shopSync, shopId),
          CreditSyncAdapter(credits, shopSync, shopId),
          NotebookEntrySyncAdapter(getIt<NotebookDao>(), shopSync, shopId),
          // Registered even when Feature.income is off: a job queued
          // before the flag flipped would otherwise be rejected for good.
          IncomeSyncAdapter(
            getIt<IncomeDao>(),
            getIt<FirebaseIncomeSyncService>().syncNotification,
            getIt<FirebaseIncomeSyncService>().canAcceptLocalCapture,
          ),
        ]),
        // Income pulls through PullRemoteNotificationsUseCase instead.
        // shop and category read the old `GET /items` and `/categories`
        // shapes, which the user-scoped API has replaced.
        pullAdapters: getIt<FeatureFlags>().isEnabled(Feature.userScopedApi)
            ? const []
            : [shop, category],
        // Categories first, so an item's category is already here.
        changesSource: shopSync,
        changeAppliers: [
          ItemCategoryChangeApplier(items),
          CreditCustomerChangeApplier(credits),
          ItemChangeApplier(items),
          CreditChangeApplier(credits),
          NotebookEntryChangeApplier(getIt<NotebookDao>()),
          ShopSettingsChangeApplier(items),
          MemberChangeApplier(MemberDao(getIt<AppDatabase>())),
        ],
      );
    })
    ..registerLazySingleton(
      () => SyncCoordinator(
        getIt<SyncEngine>(),
        getIt<ConnectivityService>(),
        syncedShopId: () {
          final shop = getIt<CurrentShop>();
          return shop.syncs ? shop.shopId : null;
        },
      ),
    )
    ..registerLazySingleton(
      () => CreditRepository(
        getIt<CreditDao>(),
        getIt<CurrentShop>(),
        getIt<SyncEngine>(),
        getIt<ConnectivityService>(),
      ),
    )
    ..registerLazySingleton(
      () => AssistantController(
        AssistantDevice(),
        getIt<ConnectivityService>(),
        serverUrl: AssistantServer.configuredUrl(),
      ),
    )
    ..registerLazySingleton(
      () => NotebookRepository(
        getIt<NotebookDao>(),
        getIt<CurrentShop>(),
        getIt<SyncEngine>(),
        getIt<ConnectivityService>(),
      ),
    )
    ..registerLazySingleton<IncomeRepository>(
      () => DefaultIncomeRepository(
        getIt<IncomeDao>(),
        getIt<IncomeApi>(),
        getIt<SyncEngine>(),
      ),
    )
    ..registerLazySingleton(
      () => PullRemoteNotificationsUseCase(
        getIt<IncomeRepository>(),
        getIt<NotificationDiagnosticsService>(),
      ),
    )
    ..registerLazySingleton<ShopRepository>(
      () => DefaultShopRepository(
        getIt<ShopDao>(),
        getIt<ShopApi>(),
        getIt<SyncEngine>(),
        getIt<ConnectivityService>(),
        flags: getIt<FeatureFlags>(),
      ),
    )
    ..registerLazySingleton(() => ItemDao(getIt<AppDatabase>()))
    ..registerLazySingleton(
      () => ItemRepository(
        getIt<ItemDao>(),
        getIt<CurrentShop>(),
        getIt<SyncEngine>(),
        getIt<ConnectivityService>(),
      ),
    )
    ..registerLazySingleton(
      () => IncomeService(
        getIt<IncomeRepository>(),
        getIt<PullRemoteNotificationsUseCase>(),
        getIt<NotificationTrackingBridge>(),
        getIt<FirebaseIncomeSyncService>(),
        getIt<NotificationDiagnosticsService>(),
      ),
    )
    ..registerLazySingleton<CategoryRepository>(
      () => DefaultCategoryRepository(
        getIt<CategoryDao>(),
        getIt<CategoryApi>(),
        getIt<SyncEngine>(),
        getIt<ConnectivityService>(),
        flags: getIt<FeatureFlags>(),
      ),
    )
    ..registerLazySingleton(
      () => SessionCleanupService(
        apiService: getIt<ApiService>(),
        authService: getIt<AuthService>(),
        database: getIt<AppDatabase>(),
        incomeSyncService: getIt<FirebaseIncomeSyncService>(),
        notificationTrackingBridge: getIt<NotificationTrackingBridge>(),
        notificationDiagnosticsService: getIt<NotificationDiagnosticsService>(),
        currentShop: getIt<CurrentShop>(),
      ),
    )
    ..registerFactory(
      () => AppBloc(
        getIt<FirebaseIncomeSyncService>(),
        getIt<AppLogService>(),
        getIt<NetworkInspectorService>(),
      ),
    )
    ..registerFactory(
      () => UploadBloc(UploadImageAdapter(getIt<UploadService>())),
    )
    ..registerFactory(
      () => AuthBloc(
        getIt<AuthService>(),
        getIt<ConnectivityService>(),
        getIt<SessionCleanupService>(),
        getIt<CurrentShop>(),
      )..add(AuthCheckRequested()),
    )
    ..registerFactory(
      () => ProfileBloc(getIt<UploadBloc>(), getIt<ProfileService>()),
    )
    ..registerFactory(
      () => ShopBloc(
        getIt<ShopRepository>(),
        getIt<UploadBloc>(),
        getIt<ConnectivityService>(),
        flags: getIt<FeatureFlags>(),
      ),
    )
    ..registerFactory(
      () => CategoryBloc(
        getIt<CategoryRepository>(),
        flags: getIt<FeatureFlags>(),
      ),
    )
    ..registerFactory(() => SigninBloc(getIt<AuthService>()))
    ..registerFactory(() => SignoutBloc(getIt<AuthService>()))
    ..registerFactory(
      () => IncomeBloc(getIt<IncomeService>(), getIt<FcmService>()),
    );

  logger.i('Dependencies setup successfully');
}
