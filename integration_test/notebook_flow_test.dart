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
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: BlocProvider.value(
            value: cubit,
            child: const NotebookView(),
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

  Rect rowOf(WidgetTester tester, String text) => tester.getRect(
    find.ancestor(of: find.text(text), matching: find.byType(InkWell)).first,
  );

  Rect linesViewport(WidgetTester tester) =>
      tester.getRect(find.byType(SingleChildScrollView).first);

  testWidgets('the keyboard does not resize the listing (reported bug)', (
    tester,
  ) async {
    await seed(6);
    await pumpView(tester);
    final before = rowOf(tester, 'note 1').height;
    expect(rowOf(tester, 'note 6').height, before);

    // Let the platform's real keyboard show instead of the test one.
    tester.testTextInput.unregister();
    addTearDown(tester.testTextInput.register);
    await tester.tap(find.byType(TextField));
    var shown = false;
    for (var i = 0; i < 60 && !shown; i++) {
      await wait(tester, 100);
      shown = tester.view.viewInsets.bottom > 0;
    }
    if (!shown) {
      // iOS simulator with a hardware keyboard attached shows none.
      debugPrint('No soft keyboard appeared: simulating a 300px one.');
      tester.view.viewInsets = FakeViewPadding(
        bottom: 300 * tester.view.devicePixelRatio,
      );
      addTearDown(tester.view.resetViewInsets);
    }
    await wait(tester, 800);

    expect(tester.takeException(), isNull, reason: 'no overflow');
    expect(rowOf(tester, 'note 1').height, before, reason: 'oldest row');
    final newest = rowOf(tester, 'note 6');
    expect(newest.height, before, reason: 'newest row');
    final viewport = linesViewport(tester);
    expect(
      newest.bottom,
      lessThanOrEqualTo(viewport.bottom + 1),
      reason: 'the newest note stays in view above the keyboard',
    );
    expect(newest.top, greaterThanOrEqualTo(viewport.top - 1));

    // Keyboard down again.
    FocusManager.instance.primaryFocus?.unfocus();
    if (!shown) tester.view.resetViewInsets();
    await wait(tester, 1200);
    expect(tester.takeException(), isNull);
    expect(rowOf(tester, 'note 6').height, before);
  });

  testWidgets('write, pick a kind in the save sheet, see it on the page', (
    tester,
  ) async {
    await pumpView(tester, locale: const Locale('km'));
    await tester.enterText(find.byType(TextField), 'ទិញអង្ករ 5kg');
    await wait(tester, 300);
    await tester.tap(find.byIcon(Icons.check_rounded).first);
    await wait(tester, 900);
    // The save sheet: its filled Save button.
    await tester.tap(find.byType(FilledButton).last);
    await wait(tester, 1200);

    expect(tester.takeException(), isNull);
    expect(find.text('ទិញអង្ករ 5kg'), findsOneWidget);
    final saved = await repo.watchEntries().first;
    expect(saved.single.body, 'ទិញអង្ករ 5kg');
    // The field is cleared for the next note.
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      isEmpty,
    );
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
