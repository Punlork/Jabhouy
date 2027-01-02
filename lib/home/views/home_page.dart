import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:jabhouy/app/app.dart';
import 'package:jabhouy/assistant/assistant.dart';
import 'package:jabhouy/auth/auth.dart';
import 'package:jabhouy/credit/credit.dart';
import 'package:jabhouy/home/home_tabs.dart';
import 'package:jabhouy/income/income.dart';
import 'package:jabhouy/membership/membership.dart';
import 'package:jabhouy/notebook/notebook.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_net/jabhouy_net.dart';
import 'package:jabhouy_shop/jabhouy_shop.dart';
import 'package:jabhouy_sync/jabhouy_sync.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with SingleTickerProviderStateMixin {
  final _searchController = TextEditingController();
  final _isBarcodeScanEnabled = getIt<FeatureFlags>().isEnabled(Feature.barcodeScan);
  final _assistantUrl = getIt<FeatureFlags>().isEnabled(Feature.assistant)
      ? AssistantServer.configuredUrl()
      : null;
  late final List<ScrollController> _scrollControllers;
  int _selectedIndex = 0;
  late final PageController _pageController;
  bool _hasLoadedProtectedData = false;
  StreamSubscription<SyncNotice>? _syncNotices;
  final _tabs = visibleHomeTabs(getIt<FeatureFlags>());

  HomeTab get _selectedTab => _tabs[_selectedIndex];
  bool get _isIncomeEnabled => _tabs.contains(HomeTab.income);
  final _isBackgroundSyncEnabled = getIt<FeatureFlags>().isEnabled(Feature.backgroundSync);

  /// The search header slides away while scrolling down a list and comes
  /// back only once the list is at the top. Category chips live in the tab, so they stay
  /// put and move up into the header's place (decision 43). The Notebook keeps
  /// its header: it shows one sheet of paper, not a list, and the sheet would
  /// change height under the finger.
  bool _chromeVisible = true;
  double _scrollRun = 0;
  static const _chromeScrollThreshold = 12.0;

  void _setChromeVisible(bool visible) {
    _scrollRun = 0;
    if (_chromeVisible == visible) return;
    setState(() => _chromeVisible = visible);
  }

  bool _onPageScroll(ScrollUpdateNotification notification) {
    if (_selectedTab == HomeTab.notebook) return false;
    final metrics = notification.metrics;
    // Category chips scroll sideways; only the tab's list counts.
    if (metrics.axis != Axis.vertical) return false;

    // At the top, pulling to refresh or scrolled back by code: show.
    if (metrics.pixels <= metrics.minScrollExtent) {
      _setChromeVisible(true);
      return false;
    }
    // The bounce past the end, and the viewport growing as the header
    // collapses, both read as scrolling up; neither should bring it back.
    if (metrics.pixels >= metrics.maxScrollExtent) return false;

    final delta = notification.scrollDelta ?? 0;
    if (delta == 0) return false;
    if (delta.sign != _scrollRun.sign) _scrollRun = 0;
    _scrollRun += delta;

    // Only the top brings it back (above), never a scroll up mid-list.
    // A search in progress keeps its field on screen.
    if (_scrollRun >= _chromeScrollThreshold && _searchController.text.isEmpty) {
      _setChromeVisible(false);
    }
    return false;
  }

  Widget _pageFor(HomeTab tab) => switch (tab) {
    HomeTab.shop => ItemsTab(
      onEditItem: _openItemForm,
      onAddItem: (name) => _openItemForm(null, null, name),
      chromeVisible: _chromeVisible,
    ),
    HomeTab.credit => CreditView(
      onOpen: (credit) => showCreditDetails(context, credit, onEdit: _openCreditForm),
      chromeVisible: _chromeVisible,
    ),
    HomeTab.income => const IncomeView(),
    HomeTab.notebook => NotebookView(
      kinds: getIt<FeatureFlags>().isEnabled(Feature.notebookKinds),
      pickCustomer: _notebookCustomerPicker(),
    ),
  };

  void _onItemTapped(int index) {
    if (index == _selectedIndex) {
      final controller = _scrollControllers[_tabs[index].index];
      if (!controller.hasClients) return;
      controller.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
    } else {
      _selectedIndex = index;
    }
    _pageController.jumpToPage(_selectedIndex);
  }

  void _onSearchChanged(String? value) {
    switch (_selectedTab) {
      case HomeTab.shop:
        context.read<ItemListCubit>().search(value ?? '');
      case HomeTab.credit:
        context.read<CreditListCubit>().search(value ?? '');
      case HomeTab.income:
        context.read<IncomeBloc>().add(LoadIncomeDashboard(searchQuery: value));
      case HomeTab.notebook:
        context.read<NotebookCubit>().search(value ?? '');
    }
  }

  void _showFilterSheet() {
    switch (_selectedTab) {
      case HomeTab.shop:
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
          builder: (_) => MultiBlocProvider(
            providers: [
              BlocProvider.value(value: context.read<CategoryBloc>()),
              BlocProvider.value(value: context.read<ShopBloc>()),
            ],
            child: FilterSheet(
              initialCategoryFilter: context.read<ShopBloc>().state.asLoaded?.categoryFilter,
              onApply: (category) => context.read<ShopBloc>().add(
                ShopGetItemsEvent(categoryFilter: category, clearCategoryFilter: category == null),
              ),
            ),
          ),
        );
      case HomeTab.credit:
      case HomeTab.notebook:
        break;
      case HomeTab.income:
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
          builder: (_) => BlocProvider.value(
            value: context.read<IncomeBloc>(),
            child: Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
              child: IncomeFilterSheet(
                initialFromDate: context.read<IncomeBloc>().state.asLoaded?.fromDate,
                initialToDate: context.read<IncomeBloc>().state.asLoaded?.toDate,
                initialBankFilter: context.read<IncomeBloc>().state.asLoaded?.bankFilter,
                initialRecordFilter:
                    context.read<IncomeBloc>().state.asLoaded?.recordFilter ?? NotificationRecordFilter.all,
                onApply: (fromDate, toDate, bankFilter, recordFilter) => context.read<IncomeBloc>().add(
                  LoadIncomeDashboard(
                    fromDate: fromDate,
                    toDate: toDate,
                    bankFilter: bankFilter,
                    recordFilter: recordFilter,
                  ),
                ),
              ),
            ),
          ),
        );
    }
  }

  void _openSettingsPage() {
    context.pushNamed(
      AppRoutes.settings,
      extra: {
        if (_isIncomeEnabled) 'incomeBloc': context.read<IncomeBloc>(),
        'signoutBloc': context.read<SignoutBloc>(),
      },
    );
  }

  /// Adds a Credit, or edits [credit] (from its details sheet).
  void _openCreditForm([Credit? credit]) {
    context.pushNamed(AppRoutes.formCredit, extra: {'existingCredit': credit});
  }

  /// The note page, like Add Debt; the Notebook used to write in a bar.
  void _openNoteWriter() {
    final flags = getIt<FeatureFlags>();
    openNoteWritePage(
      context,
      kinds: flags.isEnabled(Feature.notebookKinds),
      pickCustomer: _notebookCustomerPicker(),
    );
  }

  /// Add Debt's customer picker, so both lists stay one; null when
  /// `Feature.notebookCustomer` is off.
  PickNotebookCustomer? _notebookCustomerPicker() {
    if (!getIt<FeatureFlags>().isEnabled(Feature.notebookCustomer)) return null;
    return (context, selectedId) async {
      final customer = await showCustomerPicker(context, getIt<CreditRepository>(), selectedId: selectedId);
      return customer == null ? null : (id: customer.id, name: customer.name);
    };
  }

  /// Adds an Item, or edits [item] (from the details sheet). A [barcode]
  /// no Item uses yet starts the new Item's first price row; a [name]
  /// (from a search) fills the new Item's name.
  void _openItemForm([Item? item, String? barcode, String? name]) {
    context.pushNamed(AppRoutes.formItem, extra: {'existingItem': item, 'barcode': barcode, 'name': name});
  }

  /// Scan → the match's details, Join shop with an invite code, or Add item
  /// with the unknown code.
  Future<void> _scanItem() async {
    final result = await findByBarcode(
      context,
      context.read<ItemListCubit>().itemsWithBarcode,
      isJoinCode: isInviteCode,
    );
    if (!mounted) return;
    switch (result) {
      case (join: final String code):
        await openJoinShop(context, code: code);
      case final Item item:
        await showItemDetails(context, item, onEdit: _openItemForm);
      case final String code:
        _openItemForm(null, code);
    }
  }

  void _seedIncomeDemoData(AppState appState) {
    if (appState.deviceRole.isSub) {
      showErrorSnackBar(null, context.l10n.mainDeviceRoleRequired);
      return;
    }

    final trackingStatus = context.read<IncomeBloc>().state.asLoaded?.trackingStatus;
    if (trackingStatus?.isBlockedByAnotherMainDevice ?? false) {
      showErrorSnackBar(null, context.l10n.anotherMainDeviceActive);
      return;
    }

    context.read<IncomeBloc>().add(
      SeedIncomeDemoData(context.l10n.demoDataAdded, context.l10n.anotherMainDeviceActive),
    );
  }

  /// Null: the tab has no add button (a Notebook viewer cannot write).
  // Takes the builder's context: context.select only works during that widget's build.
  _BottomActionConfig? _buildBottomActionConfig(BuildContext context, AppState appState) {
    switch (_selectedTab) {
      case HomeTab.notebook:
        if (!context.select((NotebookCubit c) => c.state.canWrite)) return null;
        return _BottomActionConfig(label: context.l10n.notebookAdd, onPressed: _openNoteWriter);
      case HomeTab.shop:
        return _BottomActionConfig(label: context.l10n.itemAdd, onPressed: _openItemForm);
      case HomeTab.credit:
        return _BottomActionConfig(label: context.l10n.creditAdd, onPressed: _openCreditForm);
      case HomeTab.income:
        if (kReleaseMode) {
          return _BottomActionConfig(
            label: context.l10n.refreshStatus,
            onPressed: () => context.read<IncomeBloc>().add(const RefreshIncomeTrackingStatus()),
          );
        }

        final isMainDevice = appState.deviceRole.isMain;
        final isBlocked =
            context.read<IncomeBloc>().state.asLoaded?.trackingStatus?.isBlockedByAnotherMainDevice ?? false;

        return _BottomActionConfig(
          label: isMainDevice ? context.l10n.addDemoData : context.l10n.mainDeviceOnly,
          onPressed: isMainDevice && !isBlocked ? () => _seedIncomeDemoData(appState) : null,
        );
    }
  }

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _selectedIndex);
    // One per slot, not per visible tab: see HomeTab.
    _scrollControllers = [for (final _ in HomeTab.values) ScrollController()];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final authState = context.read<AuthBloc>().state;
      if (authState is Authenticated) {
        _loadProtectedData();
      }
    });
  }

  void _loadProtectedData() {
    if (_hasLoadedProtectedData) return;

    _hasLoadedProtectedData = true;
    context.read<ShopBloc>().add(ShopGetItemsEvent());
    context.read<ItemListCubit>().start();
    context.read<CreditListCubit>().start();
    if (_tabs.contains(HomeTab.notebook)) context.read<NotebookCubit>().start();
    _syncNotices ??= getIt<SyncEngine>().notices.listen((notice) {
      // A removed Member's data is already gone; /me picks the Shop to
      // show instead. A refused write may mean a new role: /me has it.
      if (notice == SyncNotice.shopRemoved && mounted) {
        showErrorSnackBar(context, context.l10n.shopRemovedNotice);
      }
      if (notice == SyncNotice.noPermission && mounted) {
        showErrorSnackBar(context, context.l10n.syncNoPermission);
      }
      if (notice == SyncNotice.shopRemoved || notice == SyncNotice.noPermission) {
        unawaited(getIt<CurrentShop>().refresh());
      }
    });
    context.read<CategoryBloc>().add(CategoryGetEvent());
    // With background sync the loads above only read the phone; this is
    // what brings the lists up to date.
    if (_isBackgroundSyncEnabled) getIt<SyncCoordinator>().start();
    if (_isIncomeEnabled) {
      context.read<IncomeBloc>().add(const RefreshIncomeTrackingStatus());
    }
  }

  @override
  void dispose() {
    _syncNotices?.cancel();
    for (final controller in _scrollControllers) {
      controller.dispose();
    }
    _pageController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<AuthBloc, AuthState>(
      listenWhen: (previous, current) => previous.runtimeType != current.runtimeType,
      listener: (context, authState) {
        if (authState is Authenticated) {
          _loadProtectedData();
          return;
        }

        if (authState is Unauthenticated) {
          context.go(AppRoutes.signin.toPath);
          _hasLoadedProtectedData = false;
          getIt<SyncCoordinator>().stop();
          context.read<ItemListCubit>().stop();
          context.read<CreditListCubit>().stop();
          if (_tabs.contains(HomeTab.notebook)) context.read<NotebookCubit>().stop();
        }
      },
      child: BlocBuilder<AuthBloc, AuthState>(
        builder: (context, authState) {
          if (authState is! Authenticated) {
            return const Scaffold(body: SizedBox.expand());
          }

          return _buildAuthenticatedScaffold(context);
        },
      ),
    );
  }

  Widget _buildAuthenticatedScaffold(BuildContext context) {
    final appState = context.watch<AppBloc>().state;
    final bottomAction = _buildBottomActionConfig(context, appState);
    final isTablet = AppBreakpoints.isTablet(context);
    final navTabs = [
      for (final tab in _tabs)
        switch (tab) {
          HomeTab.shop => AppNavTab(icon: Icons.storefront_outlined, label: context.l10n.shop),
          HomeTab.credit => AppNavTab(icon: Icons.menu_book_outlined, label: context.l10n.credit),
          HomeTab.income => AppNavTab(icon: Icons.account_balance_wallet_outlined, label: context.l10n.income),
          HomeTab.notebook => AppNavTab(icon: Icons.edit_note_rounded, label: context.l10n.notebook),
        },
    ];

    void onTabChanged(int index) {
      _setChromeVisible(true);
      if (index != _selectedIndex) {
        // One search box serves every tab, so leaving a tab clears its search.
        _onSearchChanged('');
        _searchController.clear();
      }
      _onItemTapped(index);
      setState(() => _selectedIndex = index);
    }

    return MultiBlocListener(
      listeners: [
        BlocListener<SignoutBloc, SignoutState>(
          listener: (context, state) {
            if (state is SignoutSuccess) {
              context.read<AuthBloc>().add(AuthSignedOut());
            }
          },
        ),
        BlocListener<AuthBloc, AuthState>(
          listener: (context, state) {
            if (state is Unauthenticated) {
              if (state.sessionExpired) {
                showErrorSnackBar(context, context.l10n.sessionExpired);
              } else {
                showSuccessSnackBar(context, context.l10n.signoutSuccessful);
              }
              context.goNamed(AppRoutes.signin);
            }
          },
        ),
      ],
      child: Scaffold(
        // The list scrolls behind the nav bar's floating button.
        extendBody: !isTablet,
        // Tablet: the add button floats bottom-right over the content.
        floatingActionButton: isTablet && bottomAction != null
            ? AppAddButton(label: bottomAction.label, onPressed: bottomAction.onPressed)
            : null,
        body: _withTabletRail(
          isTablet: isTablet,
          rail: AppNavRail(
            tabs: navTabs,
            selectedIndex: _selectedIndex,
            onTabChanged: onTabChanged,
            bottom: _assistantButton(),
          ),
          content: SafeArea(
            bottom: false,
            child: Column(
              children: [
                ClipRect(
                  child: AnimatedAlign(
                    // At once for the Notebook: its pages are laid out for the
                    // room left, so a sliding header would lay them out again.
                    duration: Duration(milliseconds: _selectedTab == HomeTab.notebook ? 0 : 200),
                    curve: Curves.easeOut,
                    alignment: Alignment.bottomCenter,
                    heightFactor: _chromeVisible ? 1 : 0,
                    child: Builder(
                      builder: (context) {
                        Widget buildShopHeader({
                          bool hasFilter = false,
                          String? searchHintText,
                          bool withFilter = true,
                          VoidCallback? onScanPressed,
                        }) {
                          return ShopHeader(
                            hasFilter: hasFilter,
                            searchHintText: searchHintText,
                            onSettingsPressed: _openSettingsPage,
                            onSearchChanged: _onSearchChanged,
                            onFilterPressed: withFilter ? _showFilterSheet : null,
                            onScanPressed: onScanPressed,
                            searchController: _searchController,
                            trailing: _isBackgroundSyncEnabled
                                ? SyncIndicator(engine: getIt<SyncEngine>(), connectivity: getIt<ConnectivityService>())
                                : null,
                          );
                        }

                        return switch (_selectedTab) {
                          // Filtering is the chips under the header.
                          HomeTab.shop => buildShopHeader(
                            searchHintText: context.l10n.itemSearchHint,
                            withFilter: false,
                            onScanPressed: _isBarcodeScanEnabled ? _scanItem : null,
                          ),
                          HomeTab.credit => buildShopHeader(
                            searchHintText: context.l10n.searchCustomers,
                            withFilter: false,
                          ),
                          HomeTab.notebook => buildShopHeader(
                            searchHintText: context.l10n.notebookSearchHint,
                            withFilter: false,
                          ),
                          HomeTab.income => BlocBuilder<IncomeBloc, IncomeState>(
                            builder: (context, state) {
                              final loaded = state.asLoaded;
                              return buildShopHeader(
                                hasFilter: loaded?.hasFilter ?? false,
                                searchHintText: context.l10n.searchIncome,
                              );
                            },
                          ),
                        };
                      },
                    ),
                  ),
                ),
                Expanded(
                  child: Builder(
                    builder: (context) {
                      Widget content = TabScrollManager(
                        controllers: _scrollControllers,
                        child: NotificationListener<ScrollUpdateNotification>(
                          onNotification: _onPageScroll,
                          child: PageView(
                            controller: _pageController,
                            physics: const NeverScrollableScrollPhysics(),
                            children: [for (final tab in _tabs) _pageFor(tab)],
                          ),
                        ),
                      );

                      if (_isIncomeEnabled) {
                        content = BlocProvider.value(value: context.read<IncomeBloc>(), child: content);
                      }

                      return content;
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
        bottomNavigationBar: isTablet
            ? null
            : AppBottomNav(
                tabs: navTabs,
                selectedIndex: _selectedIndex,
                onTabChanged: onTabChanged,
                actionLabel: bottomAction?.label,
                onAction: bottomAction?.onPressed,
                center: _assistantButton(),
              ),
      ),
    );
  }

  /// The mic, in the middle of the bottom bar or at the foot of the tablet
  /// rail. Hidden when no assistant server is set.
  Widget? _assistantButton() {
    final url = _assistantUrl;
    if (url == null) return null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: AssistantButton(serverUrl: url),
    );
  }

  Widget _withTabletRail({required bool isTablet, required Widget rail, required Widget content}) => isTablet
      ? Row(
          children: [
            rail,
            Expanded(child: ContentWidth(child: content)),
          ],
        )
      : content;
}

class _BottomActionConfig {
  const _BottomActionConfig({required this.label, this.onPressed});

  final String label;
  final VoidCallback? onPressed;
}
