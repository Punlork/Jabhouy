// Notebook on a real device or simulator: the real keyboard, rendering and
// text input, with a real (in-memory) Drift database and no API.
//
//   fvm flutter test integration_test/notebook_flow_test.dart -d <device>
//
// The full app needs a signed-in account and the dev API, so this pumps the
// Notebook tab itself, the way the widget tests do.
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:jabhouy/notebook/notebook.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_net/jabhouy_net.dart';
import 'package:jabhouy_sync/jabhouy_sync.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';
import 'package:mocktail/mocktail.dart';

class _Connectivity extends Mock implements ConnectivityService {}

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
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late NotebookRepository repo;
  final now = DateTime.now();

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    final connectivity = _Connectivity();
    when(() => connectivity.isOnline).thenAnswer((_) async => false);
    repo = NotebookRepository(
      NotebookDao(db),
      _Scope(),
      SyncEngine(database: db, transport: AdapterSyncTransport([])),
      connectivity,
    );
  });
  tearDown(() => db.close());

  /// Real time passes on a device: let streams, animations and the keyboard
  /// move without pumpAndSettle (the scrollbar and caret never settle).
  Future<void> wait(WidgetTester tester, [int ms = 600]) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<NotebookCubit> pumpView(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    ThemeMode mode = ThemeMode.light,
    double textScale = 1,
  }) async {
    final cubit = NotebookCubit(repo)..start();
    addTearDown(cubit.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: mode,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: BlocProvider.value(value: cubit, child: const NotebookView()),
          // The tab's add button, as the home page wires it.
          floatingActionButton: BlocProvider.value(
            value: cubit,
            child: Builder(
              builder: (context) => TextButton(
                onPressed: () => openNoteWritePage(context),
                child: const Text('Add note'),
              ),
            ),
          ),
        ),
      ),
    );
    await wait(tester);
    return cubit;
  }

  Future<void> seed(int count) async {
    for (var i = 1; i <= count; i++) {
      await repo.write(
        body: 'note $i',
        kind: NotebookKind.note,
        writtenAt: now.subtract(Duration(minutes: count - i)),
      );
    }
  }

  testWidgets('add, write, Save, see it on the page (no sheet)', (
    tester,
  ) async {
    final cubit = await pumpView(tester, locale: const Locale('km'));
    await tester.tap(find.text('Add note'));
    await wait(tester, 800);
    await tester.enterText(find.byType(TextField), 'ទិញអង្ករ 5kg');
    await wait(tester, 300);
    await tester.tap(find.byType(FilledButton).first);
    await wait(tester, 1200);

    expect(tester.takeException(), isNull);
    // Back on the list, which shows it; the draft is empty for the next.
    expect(find.byType(TextField), findsNothing);
    expect(find.text('ទិញអង្ករ 5kg'), findsOneWidget);
    final saved = await repo.watchEntries().first;
    expect(saved.single.body, 'ទិញអង្ករ 5kg');
    expect(cubit.draft, isEmpty);
  });

  testWidgets('delete asks first, then Undo brings the note back', (
    tester,
  ) async {
    await seed(1);
    await pumpView(tester);
    await tester.tap(find.text('note 1'));
    await wait(tester, 900);
    await tester.tap(find.text('Delete'));
    await wait(tester, 700);
    expect(find.text('Delete this note?'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Delete'),
      ),
    );
    await wait(tester, 1000);
    expect(await repo.watchEntries().first, isEmpty);
    expect(find.text('Note deleted'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await wait(tester, 1000);
    expect((await repo.watchEntries().first).single.body, 'note 1');
    expect(find.text('note 1'), findsOneWidget);
  });

  testWidgets('dark mode, Khmer, 2x text: lays out without overflow', (
    tester,
  ) async {
    for (var i = 1; i <= 7; i++) {
      await repo.write(
        body: 'កំណត់ចំណាំ $i ជំពាក់ ១០០០០ ៛ សម្រាប់អតិថិជន',
        kind: i.isEven ? NotebookKind.debt : NotebookKind.note,
        writtenAt: now.subtract(Duration(days: 40 - i)),
      );
    }
    await pumpView(
      tester,
      locale: const Locale('km'),
      mode: ThemeMode.dark,
      textScale: 2,
    );
    await wait(tester, 800);
    expect(tester.takeException(), isNull);
    // Back a page and forward again with the arrows.
    await tester.tap(find.byIcon(Icons.chevron_left_rounded).first);
    await wait(tester, 700);
    expect(tester.takeException(), isNull);
  });
}
