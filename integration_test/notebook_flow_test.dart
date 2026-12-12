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
  late NotebookDao dao;
  final now = DateTime.now();

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    final connectivity = _Connectivity();
    when(() => connectivity.isOnline).thenAnswer((_) async => false);
    dao = NotebookDao(db);
    repo = NotebookRepository(
      dao,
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

  testWidgets('calendar opens when a note is dated after today', (
    tester,
  ) async {
    // As a pull from a phone whose clock runs ahead would store it.
    final tomorrow = now.add(const Duration(days: 1));
    await dao.saveEntry(
      's1',
      NotebookEntry(
        id: 'ahead',
        kind: NotebookKind.note,
        body: 'from the other phone',
        writtenAt: tomorrow,
      ),
      now: now,
    );
    // Today's date line and 5 notes fill 6 of 7 lines, so tomorrow starts
    // the last page, which the Notebook opens on: the calendar would open
    // on a day after today.
    await seed(5);
    await pumpView(tester);
    expect(find.text('from the other phone'), findsOneWidget);
    expect(find.text('note 5'), findsNothing);

    await tester.tap(find.byIcon(Icons.calendar_today_outlined).first);
    await wait(tester, 900);
    expect(tester.takeException(), isNull);
    expect(find.byType(DatePickerDialog), findsOneWidget);

    // Today is the last day it offers; picking it turns to today's page.
    await tester.tap(find.text('OK'));
    await wait(tester, 900);
    expect(tester.takeException(), isNull);
    expect(find.byType(DatePickerDialog), findsNothing);
    expect(find.text('note 5'), findsOneWidget);
  });

  testWidgets('a refused note shows Not saved yet; other sync work '
      'rebuilds nothing', (tester) async {
    await seed(1);
    final id = (await repo.watchEntries().first).single.id;
    final cubit = await pumpView(tester);
    final states = <NotebookState>[];
    final sub = cubit.stream.listen(states.add);
    addTearDown(sub.cancel);

    Future<void> job(SyncEntityType type, String localId, {String? error}) => db
        .into(db.outboxEntries)
        .insert(
          OutboxEntriesCompanion.insert(
            entityType: type,
            localId: localId,
            operation: SyncOperation.create,
            idempotencyKey: '$type-$localId',
            lastError: Value(error),
          ),
        );
    // The note's one job (a row has at most one), refused with [error].
    // One transaction, so watchers see only the end state.
    Future<void> refuse(String error) => db.transaction(() async {
      await (db.delete(
        db.outboxEntries,
      )..where((j) => j.localId.equals(id))).go();
      await job(SyncEntityType.notebookEntry, id, error: error);
    });

    // The server refuses the note's create job.
    await refuse('forbidden');
    await wait(tester, 900);
    expect(tester.takeException(), isNull);
    expect(find.text('note 1'), findsOneWidget);
    expect(find.text('Not saved yet'), findsOneWidget);
    final entries = await repo.watchEntries().first;
    expect(entries, hasLength(1));
    expect(entries.single.failed, isTrue);

    // Sync work that changes nothing the Notebook shows: other rows' jobs,
    // another refusal, a new error text on the same job.
    final before = states.length;
    await job(SyncEntityType.notebookEntry, 'other-note');
    await job(SyncEntityType.credit, 'c1', error: 'boom');
    await refuse('forbidden again');
    await wait(tester, 900);
    expect(states.length, before);
    expect(find.text('Not saved yet'), findsOneWidget);

    // Once the job clears, the note is saved.
    await db.delete(db.outboxEntries).go();
    await wait(tester, 900);
    expect(find.text('Not saved yet'), findsNothing);
    expect((await repo.watchEntries().first).single.failed, isFalse);
    expect(states.length, before + 1);
  });
}
