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
  }) async {
    say = onText;
    return true;
  }

  @override
  Future<void> stop() async {}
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
  }) async {
    Widget view = BlocProvider.value(
      value: cubit,
      child: NotebookView(clock: () => now, kinds: kinds),
    );
    // The app adds a VoiceScope only when Feature.voiceInput is on.
    if (speech != null) view = VoiceScope(service: speech, child: view);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: view),
      ),
    );
    await settle(tester);
  }

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  testWidgets('kinds on: type, tick, pick Debt, save, and the line shows', (
    tester,
  ) async {
    final repo = build(MemberRole.owner);
    final cubit = NotebookCubit(repo)..start();
    addTearDown(cubit.close);
    await pumpView(tester, cubit, kinds: true);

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

  group('kinds off (Feature.notebookKinds)', () {
    testWidgets('type, tick: saved as a plain note now, in one tap', (
      tester,
    ) async {
      final repo = build(MemberRole.owner);
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);

      await tester.enterText(find.byType(TextField), 'buy ice');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.check_rounded));
      await tester.pumpAndSettle();
      await settle(tester);

      expect(find.byType(BottomSheet), findsNothing, reason: 'no save sheet');
      expect(find.text('buy ice'), findsOneWidget);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, isEmpty, reason: 'ready for the next');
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
      expect(find.text('Edit note'), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'rice 10kg',
      );
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await settle(tester);

      expect(find.text('rice 10kg'), findsOneWidget);
      expect(find.text('rice 5kg'), findsNothing);
    });

    testWidgets('Cancel leaves the note as it was', (tester) async {
      final repo = build(MemberRole.owner);
      await repo.write(body: 'keep me', kind: NotebookKind.note);
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);

      await tester.tap(find.text('keep me'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'changed',
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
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
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        '   ',
      );
      await tester.pump();
      final save = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Save'),
      );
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
    testWidgets('dictate, confirm, then tick saves it', (tester) async {
      final repo = build(MemberRole.owner);
      final cubit = NotebookCubit(repo)..start();
      addTearDown(cubit.close);
      final speech = _FakeSpeech();
      await pumpView(tester, cubit, speech: speech);

      await tester.tap(find.byIcon(Icons.mic_none_rounded));
      await tester.pumpAndSettle();
      speech.say!('ពូ បុល យកទឹក ២ កេស');
      await tester.pump();
      await tester.tap(find.text('Use this text'));
      await tester.pumpAndSettle();

      // The voice sheet writes Khmer digits as 0-9, like everywhere else.
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'ពូ បុល យកទឹក 2 កេស');
      expect(cubit.draft, 'ពូ បុល យកទឹក 2 កេស', reason: 'kept as the draft');

      await tester.tap(find.byIcon(Icons.check_rounded));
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

      await tester.enterText(find.byType(TextField), 'rice');
      await tester.tap(find.byIcon(Icons.mic_none_rounded));
      await tester.pumpAndSettle();
      speech.say!('5kg');
      await tester.pump();
      await tester.tap(find.text('Use this text'));
      await tester.pumpAndSettle();

      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, 'rice 5kg');
    });

    testWidgets('no mic when voice input is off', (tester) async {
      final cubit = NotebookCubit(build(MemberRole.owner))..start();
      addTearDown(cubit.close);
      await pumpView(tester, cubit);
      expect(find.byIcon(Icons.mic_none_rounded), findsNothing);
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
