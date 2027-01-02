import 'dart:math';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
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
  @override
  MemberRole get role => MemberRole.owner;
  @override
  String get shopId => 's1';
  @override
  bool get syncs => false;
  @override
  String get userId => 'u1';
}

const _paper = Color(0xFFFBFAF6);

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (la > lb ? la + 0.05 : lb + 0.05) / (la > lb ? lb + 0.05 : la + 0.05);
}

void main() {
  late AppDatabase db;
  late NotebookRepository repo;
  final now = DateTime(2026, 12, 8, 9);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    final connectivity = _Connectivity();
    when(() => connectivity.isOnline).thenAnswer((_) async => false);
    repo = NotebookRepository(
      NotebookDao(db),
      _Scope(),
      SyncEngine(database: db, transport: AdapterSyncTransport([])),
      connectivity,
      clock: () => now,
    );
  });
  tearDown(() => db.close());

  /// Lets the Drift streams emit, which needs real async.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Widget app(
    NotebookCubit cubit, {
    ThemeMode mode = ThemeMode.light,
    bool kinds = false,
  }) => MaterialApp(
    theme: AppTheme.lightTheme,
    darkTheme: AppTheme.darkTheme,
    themeMode: mode,
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: BlocProvider.value(
        value: cubit,
        child: NotebookView(clock: () => now, kinds: kinds),
      ),
      // The tab's add button, as the home page wires it.
      floatingActionButton: BlocProvider.value(
        value: cubit,
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                openNoteWritePage(context, clock: () => now, kinds: kinds),
            child: const Text('Add note'),
          ),
        ),
      ),
    ),
  );

  Future<NotebookCubit> pumpView(
    WidgetTester tester, {
    ThemeMode mode = ThemeMode.light,
    bool kinds = false,
  }) async {
    final cubit = NotebookCubit(repo)..start();
    addTearDown(cubit.close);
    await tester.pumpWidget(app(cubit, mode: mode, kinds: kinds));
    await settle(tester);
    return cubit;
  }

  /// The row a line's text sits in.
  Finder rowOf(String text) =>
      find.ancestor(of: find.text(text), matching: find.byType(InkWell)).first;

  /// Every vertical scroll area on the paper stands still.
  void expectNoScrolling(WidgetTester tester) {
    final states = tester.stateList<ScrollableState>(
      find.descendant(
        of: find.byType(NotebookPaper),
        matching: find.byType(Scrollable),
      ),
    );
    for (final state in states) {
      expect(state.position.maxScrollExtent, 0);
    }
  }

  testWidgets('the keyboard covers the page and moves nothing', (tester) async {
    tester.view.physicalSize = const Size(360, 640) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    for (var i = 0; i < 20; i++) {
      await repo.write(
        body: 'n$i',
        kind: NotebookKind.note,
        writtenAt: now.add(Duration(minutes: i)),
      );
    }
    await pumpView(tester);
    final paper = tester.getRect(find.byType(NotebookPaper));
    final row = tester.getRect(rowOf('n19'));
    final count = find.textContaining(RegExp(r'^\d+ / \d+$'));
    final pages = tester.widget<Text>(count).data;

    tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getRect(find.byType(NotebookPaper)), paper);
    expect(tester.getRect(rowOf('n19')), row);

    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(NotebookPaper)), paper);
    expect(tester.widget<Text>(count).data, pages);
  });

  group('pages fit the screen', () {
    // Real widths: the test font is about twice as wide, and has no Khmer.
    setUpAll(() async {
      final font = FontLoader('KantumruyPro');
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        font.addFont(rootBundle.load('fonts/KantumruyPro-$weight.ttf'));
      }
      await font.load();
    });

    const words = [
      'ទឹកត្រជាក់ ២ កេស',
      'ពូ បុល យកទឹកត្រជាក់ ហើយនឹងបង់ថ្ងៃស្អែក',
      'rice 5kg 20,000៛',
      '18,500+16,500+18,000+20,000 = 73,000',
      'ស្ករ\n\nអំបិល',
      '😀 ice',
    ];

    for (final (size, scale) in [
      (const Size(320, 568), 1.0),
      (const Size(320, 568), 1.3),
      (const Size(320, 568), 2.0),
      (const Size(360, 640), 1.0),
      (const Size(360, 640), 1.5),
      (const Size(393, 873), 1.0),
      (const Size(800, 1200), 1.0),
    ]) {
      testWidgets('${size.width}x${size.height}, text $scale: no scrolling, '
          'every word on some page', (tester) async {
        tester.view.physicalSize = size * 2;
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        final random = Random(7);
        final bodies = <String>[];
        for (var i = 0; i < 24; i++) {
          // Mostly a few lines; every sixth is far longer than a page.
          final parts = i % 6 == 5 ? 40 : 1 + random.nextInt(5);
          final body = [
            for (var w = 0; w < parts; w++) words[random.nextInt(words.length)],
          ].join(random.nextBool() ? '\n' : ' ');
          bodies.add(body);
          await repo.write(
            body: body,
            kind: NotebookKind.note,
            writtenAt: now.add(Duration(hours: i * 5)),
          );
        }
        final cubit = NotebookCubit(repo)..start();
        addTearDown(cubit.close);
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(scale),
            ),
            child: app(cubit),
          ),
        );
        await settle(tester);

        final seen = <String>[];
        var turns = 0;
        while (true) {
          expect(tester.takeException(), isNull);
          expectNoScrolling(tester);
          final page = tester.widget<NotebookPaper>(find.byType(NotebookPaper));
          final drawn = [
            for (final line in page.page.lines)
              if (line is EntryLine)
                line.entry.body.substring(line.start, line.end),
          ];
          for (final text in drawn) {
            // The part is on the paper in full, above the footer.
            final shown = text.endsWith('\n')
                ? text.substring(0, text.length - 1)
                : text;
            final found = find.text(shown);
            expect(found, findsWidgets);
            expect(
              tester.getBottomLeft(found.last).dy,
              lessThan(
                tester.getTopLeft(find.byIcon(Icons.chevron_left_rounded)).dy,
              ),
            );
          }
          seen.insertAll(0, drawn);
          if (page.onPrevious == null) break;
          page.onPrevious!();
          await tester.pumpAndSettle();
          turns++;
        }
        expect(turns, greaterThan(1));
        expect(seen.join(), bodies.join());
      });
    }

    testWidgets('larger text keeps the same note on screen', (tester) async {
      for (var i = 0; i < 40; i++) {
        await repo.write(
          body: 'note $i\nsecond\nthird',
          kind: NotebookKind.note,
          writtenAt: now.add(Duration(minutes: i)),
        );
      }
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      Widget scaled(double scale) => MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: app(cubit),
      );
      await tester.pumpWidget(scaled(1));
      await settle(tester);
      for (var i = 0; i < 3; i++) {
        await tester.tap(find.byIcon(Icons.chevron_left_rounded));
        await tester.pumpAndSettle();
      }
      EntryLine first() => tester
          .widget<NotebookPaper>(find.byType(NotebookPaper))
          .page
          .lines
          .whereType<EntryLine>()
          .first;
      final body = first().entry.body;
      await tester.pumpWidget(scaled(1.6));
      await tester.pumpAndSettle();
      expect(find.text(body), findsOneWidget);
    });

    testWidgets('a note opens from its second part too', (tester) async {
      await repo.write(body: 'word ' * 700, kind: NotebookKind.note);
      await pumpView(tester);
      expect(find.text('…'), findsOneWidget);
      await tester.tap(find.text('…'));
      await tester.pumpAndSettle();
      expect(find.text('Edit'), findsOneWidget);
    });
  });

  group('a note shows its words, not one line', () {
    testWidgets('a 3-line note is 3 lines tall; a short one stays one', (
      tester,
    ) async {
      await repo.write(body: 'short', kind: NotebookKind.note);
      await repo.write(
        body: 'Bol took 2 cases\npays Friday\nask about ice',
        kind: NotebookKind.note,
      );
      await pumpView(tester);

      final shortRow = tester.getSize(rowOf('short')).height;
      final longRow = tester
          .getSize(
            find
                .ancestor(
                  of: find.textContaining('pays Friday'),
                  matching: find.byType(InkWell),
                )
                .first,
          )
          .height;
      expect(longRow, greaterThan(shortRow * 1.4));
      expect(tester.takeException(), isNull);
    });

    testWidgets('tall notes: the page still opens on the newest', (
      tester,
    ) async {
      for (var i = 0; i < 6; i++) {
        await repo.write(
          body: 'note $i\nsecond line\nthird line',
          kind: NotebookKind.note,
          writtenAt: now.subtract(Duration(minutes: 10 - i)),
        );
      }
      await pumpView(tester);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('note 5').hitTestable(),
        findsOneWidget,
        reason: 'the newest note is in view',
      );
    });

    for (final scale in [1.3, 2.0]) {
      testWidgets('320x568, Khmer, text $scale: long notes lay out', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(320, 568) * 2;
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        for (var i = 0; i < 5; i++) {
          await repo.write(
            body: 'ពូ បុល យកទឹកត្រជាក់ ២ កេស ហើយនឹងបង់ថ្ងៃស្អែក ' * 4,
            kind: NotebookKind.note,
          );
        }
        final cubit = NotebookCubit(repo)..start();
        addTearDown(cubit.close);
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: app(cubit),
          ),
        );
        await settle(tester);
        expect(tester.takeException(), isNull);
      });
    }
  });

  testWidgets('large text makes the lines taller, not clipped', (tester) async {
    await repo.write(body: 'rice', kind: NotebookKind.note);
    final cubit = NotebookCubit(repo)..start();
    addTearDown(cubit.close);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(textScaler: TextScaler.linear(2)),
        child: app(cubit),
      ),
    );
    await settle(tester);
    expect(tester.getSize(rowOf('rice')).height, greaterThanOrEqualTo(104));
    expect(tester.takeException(), isNull);
  });

  testWidgets('in dark mode the paper keeps dark ink', (tester) async {
    await repo.write(body: 'rice', kind: NotebookKind.debt);
    await pumpView(tester, mode: ThemeMode.dark, kinds: true);

    // The words, the day, the kind line (muted) and the page number.
    for (final text in ['rice', 'Today', 'Debt', 'Page 1']) {
      final color = tester
          .renderObject<RenderParagraph>(
            find.descendant(
              of: find.byType(NotebookPaper),
              matching: find.text(text),
            ),
          )
          .text
          .style!
          .color!;
      expect(
        _contrast(color, _paper),
        greaterThanOrEqualTo(4.5),
        reason: '"$text" on the paper',
      );
    }
  });

  testWidgets('delete asks first, then Undo brings the note back', (
    tester,
  ) async {
    await repo.write(body: 'rice', kind: NotebookKind.note);
    await pumpView(tester);

    Future<void> openAndDelete() async {
      await tester.tap(find.text('rice'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete this note?'), findsOneWidget);
    }

    await openAndDelete();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(
      await tester.runAsync(() => repo.watchEntries().first),
      hasLength(1),
    );
    // Still on the entry sheet; close it.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await openAndDelete();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Delete'),
      ),
    );
    await tester.pumpAndSettle();
    await settle(tester);
    expect(await tester.runAsync(() => repo.watchEntries().first), isEmpty);
    expect(find.text('Note deleted'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    await settle(tester);
    expect(
      await tester.runAsync(() => repo.watchEntries().first),
      hasLength(1),
    );
    expect(find.text('rice'), findsOneWidget);
  });

  testWidgets('the counter counts UTF-16 units, as the repository does', (
    tester,
  ) async {
    await pumpView(tester);
    await tester.tap(find.text('Add note'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '😀' * 1950);
    await tester.pump();
    expect(find.text('3900/4000'), findsOneWidget);
  });

  group('Utf16LengthLimitingFormatter', () {
    const formatter = Utf16LengthLimitingFormatter(3);
    TextEditingValue typed(String text) => TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );

    test('keeps text at or under the limit', () {
      expect(formatter.formatEditUpdate(typed(''), typed('abc')).text, 'abc');
    });

    test('cuts longer text to the limit in code units', () {
      expect(formatter.formatEditUpdate(typed(''), typed('abcd')).text, 'abc');
    });

    test('never splits an emoji', () {
      final out = formatter.formatEditUpdate(typed(''), typed('ab😀'));
      expect(out.text, 'ab');
      expect(out.selection.extentOffset, 2);
    });

    test('a full field ignores more typing', () {
      final out = formatter.formatEditUpdate(typed('abc'), typed('abcd'));
      expect(out.text, 'abc');
    });
  });
}
