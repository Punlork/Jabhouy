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

class _FakeSpeech implements SpeechService {
  void Function(String)? say;

  @override
  Future<bool> start({
    required String localeId,
    required void Function(String text) onText,
    required void Function(double level) onLevel,
    required void Function() onStopped,
    void Function()? onLanguageMissing,
    void Function()? onPhraseDone,
  }) async {
    say = onText;
    return true;
  }

  @override
  Future<void> stop({bool discard = false}) async {}
}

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

  Future<void> pumpView(
    WidgetTester tester,
    NotebookCubit cubit, {
    bool kinds = false,
    SpeechService? speech,
    PickNotebookCustomer? pickCustomer,
  }) async {
    // The tab's add button, as the home page wires it.
    final view = BlocProvider.value(
      value: cubit,
      child: Scaffold(
        body: NotebookView(
          clock: () => now,
          kinds: kinds,
          pickCustomer: pickCustomer,
        ),
        floatingActionButton: Builder(
          builder: (context) => TextButton(
            onPressed: () => openNoteWritePage(
              context,
              clock: () => now,
              kinds: kinds,
              pickCustomer: pickCustomer,
            ),
            child: const Text('Add note'),
          ),
        ),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        // Above every page, as the app adds it, and only when
        // Feature.voiceInput is on.
        builder: (context, child) => speech == null
            ? child!
            : VoiceScope(service: speech, child: child!),
        home: view,
      ),
    );
    await settle(tester);
  }

  /// Add note → the write page.
  Future<void> openWriter(WidgetTester tester) async {
    await tester.tap(find.text('Add note'));
    await tester.pumpAndSettle();
    expect(find.text('Write a note'), findsOneWidget);
  }

  /// The page's Save, not the save sheet's.
  Finder pageSave() => find.widgetWithText(FilledButton, 'Save').first;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  testWidgets('kinds on: add, type, Save, pick Debt, and the line shows', (
    tester,
  ) async {
    final repo = build(MemberRole.owner);
    final cubit = NotebookCubit(repo)..start();
    addTearDown(cubit.close);
    await pumpView(tester, cubit, kinds: true);
    await openWriter(tester);

    await tester.enterText(find.byType(TextField), 'Bol took 2 cases');
    // Save turns on with the next frame.
    await tester.pump();
    await tester.tap(pageSave());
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

    // Back on the list, which shows it; the draft is empty for the next.
    expect(find.text('Write a note'), findsNothing);
    expect(find.text('Bol took 2 cases'), findsOneWidget);
    expect(cubit.draft, isEmpty);

    final entries = await tester.runAsync(() => repo.watchEntries().first);
    expect(entries, hasLength(1));
    expect(entries!.single.kind, NotebookKind.debt);
  });

  group('kinds off (Feature.notebookKinds)', () {
    testWidgets('add, type, Save: saved as a plain note now, in one tap', (
      tester,
    ) async {
      final repo = build(MemberRole.owner);
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);
      await openWriter(tester);

      await tester.enterText(find.byType(TextField), 'buy ice');
      await tester.pump();
      await tester.tap(pageSave());
      await tester.pumpAndSettle();
      await settle(tester);

      expect(find.byType(BottomSheet), findsNothing, reason: 'no save sheet');
      expect(find.text('Write a note'), findsNothing, reason: 'back on list');
      expect(find.text('buy ice'), findsOneWidget);
      expect(cubit.draft, isEmpty, reason: 'ready for the next');
      final saved = await tester.runAsync(() => repo.watchEntries().first);
      expect(saved!.single.kind, NotebookKind.note);
      expect(saved.single.writtenAt, now);
      expect(saved.single.pinned, isFalse);
    });

    testWidgets('no kind chips, and no kind under a note', (tester) async {
      final repo = build(MemberRole.owner);
      await repo.write(body: 'old debt note', kind: NotebookKind.debt);
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);

      expect(find.text('old debt note'), findsOneWidget);
      expect(find.text('All'), findsNothing, reason: 'no filter chips');
      expect(find.text('Debt'), findsNothing);
      expect(find.text('Not in Credit yet'), findsNothing);

      await tester.tap(find.text('old debt note'));
      await tester.pumpAndSettle();
      expect(find.text('Note'), findsOneWidget, reason: 'sheet title');
      expect(find.text('Debt'), findsNothing);
    });
  });

  group('not saved yet', () {
    Future<String> failedNote(NotebookRepository repo) async {
      final made = await repo.write(body: 'refused', kind: NotebookKind.note);
      final id = (made as Ok<NotebookEntry>).value.id;
      await db
          .into(db.outboxEntries)
          .insert(
            OutboxEntriesCompanion.insert(
              entityType: SyncEntityType.notebookEntry,
              localId: id,
              operation: SyncOperation.update,
              idempotencyKey: 'k',
              lastError: const Value('forbidden_role'),
            ),
          );
      return id;
    }

    testWidgets('the row says Not saved yet', (tester) async {
      final repo = build(MemberRole.owner);
      await tester.runAsync(() => failedNote(repo));
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);
      expect(find.text('refused'), findsOneWidget);
      expect(find.text('Not saved yet'), findsOneWidget);
    });

    testWidgets('its sheet explains and Try again closes it', (tester) async {
      final repo = build(MemberRole.owner);
      await tester.runAsync(() => failedNote(repo));
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);

      await tester.tap(find.text('refused'));
      await tester.pumpAndSettle();
      expect(find.text('Not saved yet'), findsWidgets);
      expect(
        find.textContaining("The shop didn't take this note"),
        findsOneWidget,
      );
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsNothing, reason: 'sheet closed');
    });

    testWidgets('a saved note shows neither', (tester) async {
      final repo = build(MemberRole.owner);
      await repo.write(body: 'fine', kind: NotebookKind.note);
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);
      expect(find.text('Not saved yet'), findsNothing);
      await tester.tap(find.text('fine'));
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsNothing);
    });
  });

  testWidgets("the sheet says who changed someone else's note", (tester) async {
    final repo = build(MemberRole.owner);
    await tester.runAsync(() async {
      for (final (id, name) in [('u1', 'Mom'), ('u2', 'Dara')]) {
        await db
            .into(db.memberTable)
            .insert(
              MemberTableCompanion.insert(
                shopId: 's1',
                userId: id,
                role: 'editor',
                displayName: Value(name),
              ),
            );
      }
      await NotebookDao(db).applyEntries('s1', [
        {
          'id': 'n1',
          'kind': 'note',
          'body': 'ice 3 bags',
          'writtenAt': now.toUtc().toIso8601String(),
          'pinned': false,
          'creditId': null,
          'userId': 'u1',
          'updatedBy': 'u2',
          'updatedAt': now.toUtc().toIso8601String(),
          'deletedAt': null,
          'seq': 1,
        },
      ], {});
    });
    final cubit = NotebookCubit(repo)..start();
    addTearDown(cubit.close);
    await pumpView(tester, cubit);

    await tester.tap(find.text('ice 3 bags'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Changed by Dara'), findsOneWidget);
  });

  group('edit from the note sheet', () {
    testWidgets('Edit, change the words, Save: the page shows them', (
      tester,
    ) async {
      final repo = build(MemberRole.editor);
      await repo.write(body: 'rice 5kg', kind: NotebookKind.note);
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);

      await tester.tap(find.text('rice 5kg'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      // The whole write page, on the note's words, not a dialog.
      expect(find.byType(NoteWritePage), findsOneWidget);
      expect(find.text('Edit note'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'rice 5kg');
      await tester.enterText(find.byType(TextField), 'rice 10kg');
      await tester.pump();
      await tester.tap(pageSave());
      await tester.pumpAndSettle();
      await settle(tester);

      // Back on the page, the entry sheet closed.
      expect(find.byType(NoteWritePage), findsNothing);
      expect(find.text('rice 10kg'), findsOneWidget);
      expect(find.text('rice 5kg'), findsNothing);
      final notes = await tester.runAsync(() => repo.watchEntries().first);
      expect(notes!.single.body, 'rice 10kg');
      expect(cubit.draft, isEmpty, reason: 'editing is not the new-note draft');
    });

    testWidgets('Back leaves the note as it was', (tester) async {
      final repo = build(MemberRole.owner);
      await repo.write(body: 'keep me', kind: NotebookKind.note);
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);

      await tester.tap(find.text('keep me'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'changed');
      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();
      expect(cubit.draft, isEmpty, reason: 'nothing kept as a draft');
      final notes = await tester.runAsync(() => repo.watchEntries().first);
      expect(notes!.single.body, 'keep me');
    });

    testWidgets('Save is off for empty words', (tester) async {
      final repo = build(MemberRole.owner);
      await repo.write(body: 'x', kind: NotebookKind.note);
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);
      await tester.tap(find.text('x'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      final save = tester.widget<FilledButton>(pageSave());
      expect(save.onPressed, isNull);
    });

    testWidgets('a viewer sees no Edit', (tester) async {
      final owner = build(MemberRole.owner);
      await owner.write(body: 'x', kind: NotebookKind.note);
      final cubit = NotebookCubit(build(MemberRole.viewer))..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);
      await tester.tap(find.text('x'));
      await tester.pumpAndSettle();
      expect(find.text('Edit'), findsNothing);
    });
  });

  group('voice into the note field', () {
    testWidgets('dictate, confirm, then Save saves it', (tester) async {
      final repo = build(MemberRole.owner);
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      final speech = _FakeSpeech();
      await pumpView(tester, cubit, speech: speech);
      await openWriter(tester);

      await tester.tap(find.byIcon(Icons.mic_rounded));
      await tester.pump();
      speech.say!('ពូ បុល យកទឹក ២ កេស');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.stop_rounded));
      await tester.pumpAndSettle();

      // Words land in the field live, Khmer digits as 0-9 like everywhere.
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'ពូ បុល យកទឹក 2 កេស');
      expect(cubit.draft, 'ពូ បុល យកទឹក 2 កេស', reason: 'kept as the draft');

      await tester.tap(pageSave());
      await tester.pumpAndSettle();
      await settle(tester);
      final saved = await tester.runAsync(() => repo.watchEntries().first);
      expect(saved!.single.body, 'ពូ បុល យកទឹក 2 កេស');
    });

    testWidgets('dictation adds to what was typed', (tester) async {
      final cubit = NotebookCubit(build(MemberRole.owner))..start();
      addTearDown(cubit.close);
      final speech = _FakeSpeech();
      await pumpView(tester, cubit, speech: speech);
      await openWriter(tester);

      await tester.enterText(find.byType(TextField), 'rice');
      await tester.tap(find.byIcon(Icons.mic_rounded));
      await tester.pump();
      speech.say!('5kg');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.stop_rounded));
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'rice 5kg');
    });

    testWidgets('no mic when voice input is off', (tester) async {
      final cubit = NotebookCubit(build(MemberRole.owner))..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);
      await openWriter(tester);
      expect(find.byIcon(Icons.mic_rounded), findsNothing);
    });

    testWidgets('a viewer gets no mic either', (tester) async {
      final cubit = NotebookCubit(build(MemberRole.viewer))..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit, speech: _FakeSpeech());
      expect(find.byIcon(Icons.mic_none_rounded), findsNothing);
    });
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

  testWidgets('a viewer reads only: no write box on the list', (tester) async {
    final cubit = NotebookCubit(build(MemberRole.viewer))..start();
    addTearDown(cubit.close);
    await pumpView(tester, cubit);

    expect(find.byType(TextField), findsNothing);
    expect(
      find.text('Viewers can read the notebook but not write in it.'),
      findsOneWidget,
    );
  });

  group('customer on a note (Feature.notebookCustomer)', () {
    Future<void> addCustomer(String id, String name) => db
        .into(db.customerTable)
        .insert(
          CustomerTableCompanion.insert(id: id, shopId: 's1', name: name),
        );

    testWidgets('switch off: no customer button', (tester) async {
      final cubit = NotebookCubit(build(MemberRole.owner))..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);
      await openWriter(tester);
      expect(find.byIcon(Icons.person_outline_rounded), findsNothing);
    });

    testWidgets("Edit opens on the note's customer; a new pick is saved", (
      tester,
    ) async {
      await tester.runAsync(() async {
        await addCustomer('c1', 'Bol');
        await addCustomer('c2', 'Dara');
      });
      final repo = build(MemberRole.owner);
      await tester.runAsync(
        () =>
            repo.write(body: 'ice', kind: NotebookKind.note, customerId: 'c1'),
      );
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      String? offered;
      await pumpView(
        tester,
        cubit,
        pickCustomer: (context, selectedId) async {
          offered = selectedId;
          return (id: 'c2', name: 'Dara');
        },
      );

      await tester.tap(find.textContaining('ice'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(NoteWritePage),
          matching: find.text('Bol'),
        ),
        findsOneWidget,
      );

      await tester.tap(
        find.descendant(
          of: find.byType(NoteWritePage),
          matching: find.text('Bol'),
        ),
      );
      await tester.pumpAndSettle();
      expect(offered, 'c1', reason: 'the picker opens on the current one');
      await tester.tap(pageSave());
      await tester.pumpAndSettle();
      await settle(tester);

      final saved = await tester.runAsync(() => repo.watchEntries().first);
      expect(saved!.single.customerId, 'c2');
      expect(saved.single.body, 'ice');
      expect(cubit.draftCustomer, isNull, reason: 'not the new-note draft');
    });

    testWidgets('pick, write, Save: the page shows the name first', (
      tester,
    ) async {
      await tester.runAsync(() => addCustomer('c1', 'Bol'));
      final repo = build(MemberRole.owner);
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      String? offered;
      await pumpView(
        tester,
        cubit,
        pickCustomer: (context, selectedId) async {
          offered = selectedId;
          return (id: 'c1', name: 'Bol');
        },
      );
      await openWriter(tester);

      await tester.tap(find.text('Customer (optional)'));
      await tester.pumpAndSettle();
      expect(offered, isNull);
      expect(find.text('Bol'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '2 cases');
      await tester.pump();
      await tester.tap(pageSave());
      await tester.pumpAndSettle();
      await settle(tester);

      final saved = await tester.runAsync(() => repo.watchEntries().first);
      expect(saved!.single.customerId, 'c1');
      expect(find.text('Bol · 2 cases'), findsOneWidget);
      expect(cubit.draftCustomer, isNull, reason: 'ready for the next');
    });

    testWidgets('✕ takes the customer off before saving', (tester) async {
      final repo = build(MemberRole.owner);
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      await pumpView(
        tester,
        cubit,
        pickCustomer: (context, selectedId) async => (id: 'c1', name: 'Bol'),
      );
      await openWriter(tester);
      await tester.tap(find.text('Customer (optional)'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      expect(find.text('Customer (optional)'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'no one');
      await tester.pump();
      await tester.tap(pageSave());
      await tester.pumpAndSettle();
      await settle(tester);
      final saved = await tester.runAsync(() => repo.watchEntries().first);
      expect(saved!.single.customerId, isNull);
    });

    testWidgets('back without saving keeps the customer too', (tester) async {
      final cubit = NotebookCubit(build(MemberRole.owner))..start();
      addTearDown(cubit.close);
      await pumpView(
        tester,
        cubit,
        pickCustomer: (context, selectedId) async => (id: 'c1', name: 'Bol'),
      );
      await openWriter(tester);
      await tester.tap(find.text('Customer (optional)'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();
      await openWriter(tester);
      expect(find.text('Bol'), findsOneWidget);
    });

    testWidgets('320x568, Khmer at 2x, a long name: no overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final cubit = NotebookCubit(build(MemberRole.owner))..start();
      addTearDown(cubit.close);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            locale: const Locale('km'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: BlocProvider.value(
              value: cubit,
              child: NoteWritePage(
                clock: () => now,
                pickCustomer: (context, selectedId) async =>
                    (id: 'c1', name: 'បង សៅនី ហាងលក់ទឹកកកនៅផ្សារថ្មី'),
              ),
            ),
          ),
        ),
      );
      await settle(tester);
      await tester.tap(find.byIcon(Icons.person_outline_rounded));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('the page margin shows 12-hour time: 7:25 over PM', (
    tester,
  ) async {
    final repo = build(MemberRole.owner);
    await repo.write(
      body: 'evening note',
      kind: NotebookKind.note,
      writtenAt: DateTime(2026, 12, 8, 19, 25),
    );
    await repo.write(
      body: 'morning note',
      kind: NotebookKind.note,
      writtenAt: DateTime(2026, 12, 8, 9, 5),
    );
    final cubit = NotebookCubit(repo)..start();
    addTearDown(cubit.close);
    await pumpView(tester, cubit);
    expect(find.text('7:25\nPM'), findsOneWidget);
    expect(find.text('9:05\nAM'), findsOneWidget);
    expect(find.textContaining('19:25'), findsNothing);
  });

  group('write page', () {
    testWidgets('the mic is big and easy to hit', (tester) async {
      final cubit = NotebookCubit(build(MemberRole.owner))..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit, speech: _FakeSpeech());
      await openWriter(tester);
      final mic = tester.getSize(
        find.ancestor(
          of: find.byIcon(Icons.mic_rounded),
          matching: find.byType(IconButton),
        ),
      );
      expect(mic.width, greaterThanOrEqualTo(56));
      expect(mic.height, greaterThanOrEqualTo(56));
    });

    testWidgets('the list has no write box any more', (tester) async {
      final cubit = NotebookCubit(build(MemberRole.owner))..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('Save is off until there are words', (tester) async {
      final cubit = NotebookCubit(build(MemberRole.owner))..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);
      await openWriter(tester);

      expect(tester.widget<FilledButton>(pageSave()).onPressed, isNull);
      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      expect(tester.widget<FilledButton>(pageSave()).onPressed, isNull);
      await tester.enterText(find.byType(TextField), 'ice');
      await tester.pump();
      expect(tester.widget<FilledButton>(pageSave()).onPressed, isNotNull);
    });

    testWidgets('back without saving keeps the words for next time', (
      tester,
    ) async {
      final repo = build(MemberRole.owner);
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);
      await openWriter(tester);

      await tester.enterText(find.byType(TextField), 'half a thought');
      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();
      await settle(tester);
      final saved = await tester.runAsync(() => repo.watchEntries().first);
      expect(saved, isEmpty);

      await openWriter(tester);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'half a thought');
    });

    testWidgets('calculator puts the sum and its answer at the cursor', (
      tester,
    ) async {
      final cubit = NotebookCubit(build(MemberRole.owner))..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);
      await openWriter(tester);

      await tester.enterText(find.byType(TextField), 'Bol:');
      await tester.tap(find.byTooltip('Calculator'));
      await tester.pumpAndSettle();
      for (final key in ['6', '000', '×', '2']) {
        await tester.tap(find.text(key).last);
        await tester.pump();
      }
      await tester.tap(find.text('Use this number'));
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'Bol: 6,000×2 = 12,000');
    });

    for (final size in const [Size(360, 640), Size(412, 915)]) {
      testWidgets('lays out on a ${size.width}x${size.height} screen', (
        tester,
      ) async {
        tester.view.physicalSize = size * 3;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final cubit = NotebookCubit(build(MemberRole.owner))..start();
        addTearDown(cubit.close);
        await pumpView(tester, cubit, speech: _FakeSpeech());
        await openWriter(tester);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('a short phone with the keyboard up: Save stays in view', (
      tester,
    ) async {
      // 320x568 (iPhone SE size) with a 300 px keyboard: the reported
      // squeeze when the write box sat under the list.
      tester.view.physicalSize = const Size(320, 568) * 3;
      tester.view.devicePixelRatio = 3;
      tester.view.viewInsets = const FakeViewPadding(bottom: 300 * 3);
      addTearDown(tester.view.reset);
      final cubit = NotebookCubit(build(MemberRole.owner))..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit, speech: _FakeSpeech());
      await openWriter(tester);
      await tester.enterText(find.byType(TextField), 'line\n' * 30);
      await tester.pump();

      expect(tester.takeException(), isNull);
      final save = tester.getRect(pageSave());
      expect(save.bottom, lessThanOrEqualTo(568 - 300));
      final field = tester.getRect(find.byType(TextField));
      expect(field.height, greaterThan(80), reason: 'room to write');
    });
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
