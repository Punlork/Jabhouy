import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy/notebook/logic/notebook_pages.dart' as logic;
import 'package:jabhouy/notebook/notebook.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_net/jabhouy_net.dart';
import 'package:jabhouy_sync/jabhouy_sync.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';
import 'package:mocktail/mocktail.dart';

class _Connectivity extends Mock implements ConnectivityService {}

class _Scope implements ShopScope {
  _Scope(this.role, {this.shopId = 's1', this.syncs = false});
  @override
  MemberRole role;
  @override
  String shopId;
  @override
  bool syncs;
  @override
  String get userId => 'u1';
}

class _Api implements ShopSyncApi {
  final calls = <String>[];
  final bodies = <Map<String, Object?>>[];
  @override
  Future<Result<void>> put(
    String shopId,
    SyncEntityType type,
    String id,
    Map<String, Object?> body,
  ) async {
    calls.add('put $shopId $id');
    bodies.add(body);
    return const Ok(null);
  }

  @override
  Future<Result<void>> delete(
    String shopId,
    SyncEntityType type,
    String id,
  ) async {
    calls.add('delete $shopId $id');
    return const Ok(null);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

NotebookEntry _v(Result<NotebookEntry> r) => (r as Ok<NotebookEntry>).value;

NotebookEntry _e(String id, DateTime at, [String body = '']) =>
    NotebookEntry(id: id, kind: NotebookKind.note, body: body, writtenAt: at);

/// Every note one row, as tall as a day line; [linesPerPage] rows to a page.
class _Rows implements PageRuler {
  const _Rows(this.linesPerPage);
  final int linesPerPage;
  @override
  double get pageHeight => linesPerPage.toDouble();
  @override
  double get dayHeight => 1;
  @override
  int textLines(NotebookEntry entry) => 1;
  @override
  double rowHeight(NotebookEntry entry, int lines, {required bool continues}) =>
      1;
  @override
  int lineStart(NotebookEntry entry, int line) => 0;
}

List<NotebookPage> paginate(
  Iterable<NotebookEntry> entries, {
  int linesPerPage = notebookLinesPerPage,
}) => logic.paginate(entries, _Rows(linesPerPage), linesPerPage: linesPerPage);

void main() {
  late AppDatabase db;
  late DateTime now;
  late _Scope scope;
  late NotebookRepository repo;

  NotebookRepository build(_Scope s) {
    final c = _Connectivity();
    when(() => c.isOnline).thenAnswer((_) async => false);
    return NotebookRepository(
      NotebookDao(db),
      s,
      SyncEngine(database: db, transport: AdapterSyncTransport([])),
      c,
      clock: () => now,
    );
  }

  setUp(() {
    now = DateTime(2026, 12, 8, 9);
    db = AppDatabase(NativeDatabase.memory());
    scope = _Scope(MemberRole.owner);
    repo = build(scope);
  });
  tearDown(() => db.close());

  Future<bool> ok(String body) async =>
      await repo.write(body: body, kind: NotebookKind.note)
          is Ok<NotebookEntry>;

  group('length limit', () {
    test('4000 ok, 4001 refused, spaces around do not count', () async {
      expect(await ok('a' * 4000), isTrue);
      expect(await ok('a' * 4001), isFalse);
      expect(await ok('   ${'a' * 4000}   '), isTrue);
      expect(await ok(' ${'a' * 4001} '), isFalse);
    });

    test('emoji count as 2 (UTF-16): 2000 ok, 2001 refused', () async {
      expect(await ok('😀' * 2000), isTrue);
      expect(await ok('😀' * 2001), isFalse);
    });

    test('Khmer counts UTF-16 units, as the field and the API do', () async {
      // "ក្ក" is typed as 3 code units; the contract is code units.
      expect('ក្ក'.length, 3);
      expect(await ok('ក្ក' * 1333), isTrue); // 3999 units
      expect(await ok('ក្ក' * 1334), isFalse); // 4002 units
    });

    test('whitespace-only, empty, NBSP, newline are refused', () async {
      for (final s in ['', ' ', '\n\n', '\t', '\u00A0', ' \r\n ']) {
        expect(await ok(s), isFalse, reason: 'input ${s.codeUnits}');
      }
    });

    test(
      'zero-width-only note is refused (invisible line otherwise)',
      () async {
        expect(await ok('\u200B'), isFalse);
        expect(await ok('\u200B\u200B  '), isFalse);
      },
    );

    test('inner newlines and spaces kept, outer trimmed', () async {
      final e = _v(
        await repo.write(body: '  a\n\n b  \n', kind: NotebookKind.note),
      );
      expect(e.body, 'a\n\n b');
    });
  });

  group('search', () {
    Future<List<String>> find(String q) async => [
      for (final e in await repo.watchEntries(search: q).first) e.body,
    ];

    test('%, _ and backslash are literal', () async {
      await ok('50% off');
      await ok('a_b');
      await ok(r'c:\path');
      await ok('plain');
      expect(await find('%'), ['50% off']);
      expect(await find('_'), ['a_b']);
      expect(await find(r'\'), [r'c:\path']);
      expect(await find(r'\\'), isEmpty);
      expect(await find('a_'), ['a_b']);
    });

    test('Khmer query, case and zero-width', () async {
      await ok('ទឹក\u200Bត្រជាក់ ២ កេស');
      await ok('Coca COLA');
      expect(await find('ទឹកត្រជាក់'), hasLength(1));
      expect(await find('coca cola'), hasLength(1));
      expect(await find('  '), hasLength(2));
      expect(await find('\u200B'), hasLength(2));
    });

    test('a query with a space matches text across a newline', () async {
      await ok('rice\n5kg');
      expect(await find('rice 5kg'), hasLength(1));
    });

    test('a note deleted while a search is active leaves the stream', () async {
      final a = _v(await repo.write(body: 'rice a', kind: NotebookKind.note));
      await ok('rice b');
      final seen = <List<String>>[];
      final sub = repo
          .watchEntries(search: 'rice')
          .listen((l) => seen.add([for (final e in l) e.body]));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await repo.delete(a.id);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await sub.cancel();
      expect(seen.first, ['rice a', 'rice b']);
      expect(seen.last, ['rice b']);
    });
  });

  group('pages', () {
    test('invariants hold for many notes over many page sizes', () {
      for (final size in [2, 3, 7, 50]) {
        final entries = [
          for (var i = 0; i < 500; i++)
            _e(
              'id${i.toString().padLeft(4, '0')}',
              DateTime(2026, 1, 1 + (i * i) % 40, i % 24, i % 60),
            ),
        ];
        final pages = paginate(entries, linesPerPage: size);
        var count = 0;
        for (var p = 0; p < pages.length; p++) {
          final page = pages[p];
          expect(page.number, p + 1);
          expect(page.lines, isNotEmpty);
          expect(page.lines.length, lessThanOrEqualTo(size));
          expect(
            page.lines.last,
            isA<EntryLine>(),
            reason: 'a day line is never last (size $size)',
          );
          count += page.lines.whereType<EntryLine>().length;
        }
        expect(count, 500);
      }
    });

    test('one note, midnight boundary, identical timestamps', () {
      expect(
        paginate([_e('a', DateTime(2026, 1, 2))]).single.lines,
        hasLength(2),
      );
      final pages = paginate([
        _e('a', DateTime(2026, 1, 1, 23, 59)),
        _e('b', DateTime(2026, 1, 2)),
        _e('c', DateTime(2026, 1, 2)),
      ]);
      expect(pages.single.lines.whereType<DayLine>(), hasLength(2));
    });

    test('a single huge note with many newlines is one entry line', () {
      final big = _e('a', DateTime(2026), '\n' * 4000);
      expect(paginate([big]).single.lines, hasLength(2));
    });

    test('linesPerPage 1 trips the assertion (UI never passes it)', () {
      expect(
        () => paginate([_e('a', DateTime(2026))], linesPerPage: 1),
        throwsA(isA<AssertionError>()),
      );
    });

    test('pageIndexForDay: before, between, after, blank', () {
      final pages = paginate([
        for (var d = 1; d <= 12; d++) _e('e$d', DateTime(2026, 11, d, 9)),
      ]);
      expect(pageIndexForDay(pages, DateTime(2000)), 0);
      expect(pageIndexForDay(pages, DateTime(2030)), pages.length - 1);
      final i = pageIndexForDay(pages, DateTime(2026, 11, 6, 15));
      expect(pages[i].lastDay!.isBefore(DateTime(2026, 11, 6)), isFalse);
      if (i > 0) {
        expect(pages[i - 1].lastDay!.isBefore(DateTime(2026, 11, 6)), isTrue);
      }
      expect(pageIndexForDay(paginate(const []), DateTime(2026)), 0);
    });
  });

  group('outbox', () {
    test('create then delete offline folds to one delete job', () async {
      final s = build(_Scope(MemberRole.owner, syncs: true));
      final e = _v(await s.write(body: 'x', kind: NotebookKind.note));
      now = now.add(const Duration(minutes: 1));
      await s.delete(e.id);
      await s.delete(e.id);
      final jobs = await db.select(db.outboxEntries).get();
      expect(jobs, hasLength(1));
      expect(jobs.single.operation, SyncOperation.delete);
    });

    test('two notes make two jobs, no duplicates', () async {
      final s = build(_Scope(MemberRole.owner, syncs: true));
      await s.write(body: 'a', kind: NotebookKind.note);
      await s.write(body: 'b', kind: NotebookKind.note);
      expect(await db.select(db.outboxEntries).get(), hasLength(2));
    });

    test('a refused write queues nothing', () async {
      final s = build(_Scope(MemberRole.owner, syncs: true));
      await s.write(body: 'a' * 4001, kind: NotebookKind.note);
      await s.write(body: ' ', kind: NotebookKind.note);
      expect(await db.select(db.outboxEntries).get(), isEmpty);
    });

    test('Shop B cannot delete a Shop A entry by id', () async {
      final a = _v(await repo.write(body: 'mine', kind: NotebookKind.note));
      final b = build(_Scope(MemberRole.owner, shopId: 's2', syncs: true));
      await b.delete(a.id);
      expect(
        [for (final e in await repo.watchEntries().first) e.body],
        ['mine'],
        reason: 'repository deletes by id without checking the Shop',
      );
      expect(
        await db.select(db.outboxEntries).get(),
        isEmpty,
        reason: 'and queues a job for a row that is not its Shop',
      );
    });

    test('deleting an unknown id queues no job', () async {
      final s = build(_Scope(MemberRole.owner, syncs: true));
      await s.delete('nope');
      expect(await db.select(db.outboxEntries).get(), isEmpty);
    });

    test(
      'after a Shop switch a queued job still goes to its own Shop',
      () async {
        final sc = _Scope(MemberRole.owner, syncs: true);
        final s = build(sc);
        final e = _v(await s.write(body: 'x', kind: NotebookKind.note));
        sc.shopId = 's2';
        final api = _Api();
        final job = (await db.select(db.outboxEntries).get()).single;
        await NotebookEntrySyncAdapter(
          NotebookDao(db),
          api,
          () => sc.shopId,
        ).push(job);
        expect(api.calls, ['put s1 ${e.id}']);
      },
    );

    test('the PUT body carries the customer', () async {
      final sc = _Scope(MemberRole.owner, syncs: true);
      final s = build(sc);
      await s.write(body: 'x', kind: NotebookKind.note, customerId: 'c1');
      final api = _Api();
      final job = (await db.select(db.outboxEntries).get()).single;
      await NotebookEntrySyncAdapter(
        NotebookDao(db),
        api,
        () => sc.shopId,
      ).push(job);
      expect(api.bodies.single['customerId'], 'c1');
    });

    test('shop switch: repository reads the new Shop only', () async {
      await repo.write(body: 'one', kind: NotebookKind.note);
      scope.shopId = 's2';
      expect(await repo.watchEntries().first, isEmpty);
    });
  });

  group('cubit', () {
    test('close() while the stream is emitting does not throw', () async {
      final cubit = NotebookCubit(repo)..start();
      final writes = [
        for (var i = 0; i < 20; i++)
          repo.write(body: 'n$i', kind: NotebookKind.note),
      ];
      await cubit.close();
      await Future.wait(writes);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(cubit.isClosed, isTrue);
    });

    test('stop() after close() does not throw', () async {
      final cubit = NotebookCubit(repo)..start();
      await cubit.close();
      await expectLater(cubit.stop(), completes);
    });

    test('search() after close() does not throw', () async {
      final cubit = NotebookCubit(repo)..start();
      await cubit.close();
      expect(() => cubit.search('x'), returnsNormally);
    });

    test('rapid search changes end on the last query', () async {
      await ok('rice');
      await ok('sugar');
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      for (final q in ['r', 'ri', 'x', 'sug', '', 'rice', 'sugar']) {
        cubit.search(q);
      }
      expect(cubit.state.query, 'sugar');
      final bodies = [for (final e in cubit.state.entries) e.body];
      expect(bodies, ['sugar']);
    });

    test("a customer's name finds their notes", () async {
      await db
          .into(db.customerTable)
          .insert(
            CustomerTableCompanion.insert(id: 'c1', shopId: 's1', name: 'Bol'),
          );
      await repo.write(
        body: 'rice 2kg',
        kind: NotebookKind.note,
        customerId: 'c1',
      );
      await ok('sugar');
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      cubit.search('bol');
      final bodies = [for (final e in cubit.state.entries) e.body];
      expect(bodies, ['rice 2kg']);
    });

    test(
      'stop() then start() reads again; start() twice is one stream',
      () async {
        await ok('a');
        final cubit = NotebookCubit(repo)
          ..start()
          ..start();
        addTearDown(cubit.close);
        await Future<void>.delayed(const Duration(milliseconds: 80));
        expect(cubit.state.loading, isFalse);
        await cubit.stop();
        expect(cubit.state.loading, isTrue);
        cubit.start();
        await Future<void>.delayed(const Duration(milliseconds: 80));
        expect(cubit.state.entries, hasLength(1));
      },
    );

    test('stop() resets the search text and chip', () async {
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      cubit.search('abc');
      await cubit.stop();
      expect(cubit.state.query, '');
    });

    test(
      'start() without stop() after a Shop change keeps the old Shop',
      () async {
        await ok('shop one');
        final cubit = NotebookCubit(repo)..start();
        addTearDown(cubit.close);
        await Future<void>.delayed(const Duration(milliseconds: 80));
        scope.shopId = 's2';
        cubit.start();
        await build(_Scope(MemberRole.owner, shopId: 's2'))
            .write(body: 'shop two', kind: NotebookKind.note);
        await Future<void>.delayed(const Duration(milliseconds: 80));
        final bodies = [for (final e in cubit.state.entries) e.body];
        expect(
          bodies,
          isNot(contains('shop one')),
          reason: 'cubit stays on the Shop it first subscribed to',
        );
      },
    );
  });

  group('widgets', () {
    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> pumpView(
      WidgetTester tester,
      NotebookCubit cubit, {
      String lang = 'en',
      double scale = 1,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          locale: Locale(lang),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: BlocProvider.value(
              value: cubit,
              child: NotebookView(clock: () => now),
            ),
            // The tab's add button, as the home page wires it.
            floatingActionButton: BlocProvider.value(
              value: cubit,
              child: Builder(
                builder: (context) => TextButton(
                  onPressed: () => openNoteWritePage(context, clock: () => now),
                  child: const Text('Add note'),
                ),
              ),
            ),
          ),
        ),
      );
      await settle(tester);
    }

    Future<void> openWriter(WidgetTester tester) async {
      await tester.tap(find.text('Add note'));
      await tester.pumpAndSettle();
    }

    Future<void> saveWith(WidgetTester tester, String text) async {
      await openWriter(tester);
      await tester.enterText(find.byType(TextField), text);
      // Save turns on with the next frame.
      await tester.pump();
      // Kinds are off: Save saves straight away, no sheet.
      await tester.tap(find.byType(FilledButton).first);
      await tester.pumpAndSettle();
      await settle(tester);
    }

    testWidgets('field stops at 4000 characters (4001 never reaches save)', (
      tester,
    ) async {
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);
      await openWriter(tester);
      await tester.enterText(find.byType(TextField), 'a' * 4001);
      await tester.pump();
      final f = tester.widget<TextField>(find.byType(TextField));
      expect(f.controller!.text.length, 4000);
    });

    testWidgets('2001 emoji: the field keeps 2000 whole ones, which save', (
      tester,
    ) async {
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);
      await saveWith(tester, '😀' * 2001);
      expect(find.textContaining('Too long'), findsNothing);
      final saved = await tester.runAsync(() => repo.watchEntries().first);
      expect(saved!.single.body, '😀' * 2000);
    });

    testWidgets('an empty search says "No notes found"', (tester) async {
      await ok('rice');
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);
      cubit.search('zzz');
      await settle(tester);
      expect(find.text('No notes found'), findsOneWidget);
      cubit.search('%');
      await settle(tester);
      expect(find.text('No notes found'), findsOneWidget);
    });

    for (final scale in [1.0, 2.0]) {
      testWidgets('Khmer, 320x568, text scale $scale: no overflow', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(320, 568) * 2;
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        await repo.write(
          body: 'ពូ បុល យកទឹកត្រជាក់ ២ កេស ហើយនឹងបង់ថ្ងៃស្អែក ' * 6,
          kind: NotebookKind.debt,
        );
        await repo.write(body: 'ស' * 400, kind: NotebookKind.supplier);
        await repo.write(body: 'line\n' * 60, kind: NotebookKind.note);
        final cubit = NotebookCubit(repo)..start();
        addTearDown(cubit.close);
        await pumpView(tester, cubit, lang: 'km', scale: scale);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the save sheet on 320x568 at 2.0 scale in Khmer', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568) * 2;
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit, lang: 'km', scale: 2);
      await openWriter(tester);
      expect(tester.takeException(), isNull, reason: 'the write page');
      await tester.enterText(find.byType(TextField), 'ស' * 1000);
      // Save turns on with the next frame.
      await tester.pump();
      await tester.tap(find.byType(FilledButton).first);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('a very tall screen with many notes lays out', (tester) async {
      tester.view.physicalSize = const Size(400, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (var i = 0; i < 30; i++) {
        await repo.write(
          body: 'n$i',
          kind: NotebookKind.note,
          writtenAt: DateTime(2026, 11, 1 + i % 5, i),
        );
      }
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);
      expect(tester.takeException(), isNull);
    });
  });
}
