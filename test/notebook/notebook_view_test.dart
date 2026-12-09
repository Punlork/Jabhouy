import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy/notebook/notebook.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_net/jabhouy_net.dart';
import 'package:jabhouy_sync/jabhouy_sync.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';
import 'package:mocktail/mocktail.dart';

class _Connectivity extends Mock implements ConnectivityService {}

class _Scope implements ShopScope {
  _Scope(this.role);

  @override
  final MemberRole role;
  @override
  String get shopId => 's1';
  @override
  bool get syncs => false;
  @override
  String get userId => 'u1';
}

void main() {
  late AppDatabase db;
  final now = DateTime(2026, 12, 8, 9);

  NotebookRepository build(MemberRole role) {
    final connectivity = _Connectivity();
    when(() => connectivity.isOnline).thenAnswer((_) async => false);
    return NotebookRepository(
      NotebookDao(db),
      _Scope(role),
      SyncEngine(database: db, transport: AdapterSyncTransport([])),
      connectivity,
      clock: () => now,
    );
  }

  /// Lets the Drift streams emit, which needs real async.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> pumpView(WidgetTester tester, NotebookCubit cubit) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: BlocProvider.value(
            value: cubit,
            child: NotebookView(clock: () => now),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  testWidgets('writing: type, tick, pick Debt, save, and the line shows', (
    tester,
  ) async {
    final repo = build(MemberRole.owner);
    final cubit = NotebookCubit(repo)..start();
    addTearDown(cubit.close);
    await pumpView(tester, cubit);

    await tester.enterText(find.byType(TextField), 'Bol took 2 cases');
    // ✓ turns on with the next frame.
    await tester.pump();
    await tester.tap(find.byIcon(Icons.check_rounded));
    await tester.pumpAndSettle();

    // The kind chips under the header say Debt too; pick the sheet's.
    await tester.tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Debt'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save').last);
    await tester.pumpAndSettle();
    await settle(tester);

    expect(find.text('Bol took 2 cases'), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, isEmpty);

    final entries = await tester.runAsync(() => repo.watchEntries().first);
    expect(entries, hasLength(1));
    expect(entries!.single.kind, NotebookKind.debt);
  });

  testWidgets('with semantics on (TalkBack), the empty page draws its hint', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final cubit = NotebookCubit(build(MemberRole.owner))..start();
    addTearDown(cubit.close);
    await pumpView(tester, cubit);

    expect(find.text('Write your first note'), findsOneWidget);
    handle.dispose();
  });

  for (final size in const [Size(360, 640), Size(412, 915), Size(440, 1000)]) {
    testWidgets('the page lays out on a ${size.width}x${size.height} screen', (
      tester,
    ) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final repo = build(MemberRole.owner);
      await repo.write(body: 'one line', kind: NotebookKind.note);
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);

      expect(tester.takeException(), isNull);
      expect(find.text('one line'), findsOneWidget);
    });
  }

  testWidgets('a search that finds nothing says so', (tester) async {
    final repo = build(MemberRole.owner);
    await repo.write(body: 'rice order', kind: NotebookKind.note);
    final cubit = NotebookCubit(repo)..start();
    addTearDown(cubit.close);
    await pumpView(tester, cubit);

    cubit.search('eggs');
    await settle(tester);
    expect(find.text('No notes found'), findsOneWidget);
    expect(find.text('Write your first note'), findsNothing);
  });

  testWidgets('a viewer reads only: no write bar', (tester) async {
    final cubit = NotebookCubit(build(MemberRole.viewer))..start();
    addTearDown(cubit.close);
    await pumpView(tester, cubit);

    expect(find.byType(TextField), findsNothing);
    expect(find.byIcon(Icons.check_rounded), findsNothing);
  });

  testWidgets('opens on the newest page; ‹ goes back, a swipe comes forward', (
    tester,
  ) async {
    final repo = build(MemberRole.owner);
    // Twelve days, two lines each: several pages.
    for (var i = 0; i < 12; i++) {
      await repo.write(
        body: 'entry $i',
        kind: NotebookKind.note,
        writtenAt: DateTime(2026, 11, 1 + i, 9),
      );
    }
    final cubit = NotebookCubit(repo)..start();
    addTearDown(cubit.close);
    await pumpView(tester, cubit);

    expect(find.text('entry 11'), findsOneWidget);
    expect(find.text('entry 0'), findsNothing);

    final back = find.byIcon(Icons.chevron_left_rounded).hitTestable();
    for (var i = 0; i < 10 && find.text('entry 0').evaluate().isEmpty; i++) {
      await tester.tap(back.first);
      await tester.pumpAndSettle();
    }
    expect(find.text('entry 0'), findsOneWidget);

    await tester.fling(find.byType(PageView), const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('entry 0'), findsNothing);
  });
}
