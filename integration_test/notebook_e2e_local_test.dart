// End to end: the whole app on the iOS simulator against the LOCAL API
// (jabhouy-api `wrangler dev` on localhost:8788, local D1). Real screens:
// sign in, Notebook tab, save sheet, delete + Undo, Settings, Sign out.
//
// Driven by scripts in two runs, with the app uninstalled in between:
//   --dart-define=E2E_PHASE=write      notes, offline note, sign-out flush
//   --dart-define=E2E_PHASE=reinstall  sign in on a fresh install, notes back
// plus --dart-define=E2E_USER=... --dart-define=E2E_PASS=...
//
// In the write phase the test prints E2E_STOP_SERVER / E2E_START_SERVER and
// waits until the host has done it, to write one note while the API is down.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:jabhouy/app/app.dart';
import 'package:jabhouy/bootstrap.dart';
import 'package:jabhouy/notebook/notebook.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_sync/jabhouy_sync.dart';

const _phase = String.fromEnvironment('E2E_PHASE');
const _user = String.fromEnvironment('E2E_USER');
const _pass = String.fromEnvironment('E2E_PASS');
const _base = 'http://localhost:8788';

const noteKept = 'E2E kept ជំពាក់ ៥០០០៛';
const noteUndone = 'E2E undone';
const noteDeleted = 'E2E deleted';
const noteOffline = 'E2E offline';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  /// Pumps real time until [finder] shows, or fails after [seconds].
  Future<void> waitFor(
    WidgetTester tester,
    Finder finder, {
    int seconds = 30,
  }) async {
    final end = DateTime.now().add(Duration(seconds: seconds));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 100));
      if (finder.evaluate().isNotEmpty) return;
    }
    fail('Timed out waiting for $finder');
  }

  Future<void> waitGone(WidgetTester tester, Finder finder) async {
    final end = DateTime.now().add(const Duration(seconds: 15));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 100));
      if (finder.evaluate().isEmpty) return;
    }
    fail('Still showing after 15 s: $finder');
  }

  Future<void> wait(WidgetTester tester, [int ms = 800]) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<bool> serverUp() async {
    try {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 2);
      final res = await (await client.getUrl(Uri.parse('$_base/privacy')))
          .close();
      client.close(force: true);
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<void> waitServer(WidgetTester tester, {required bool up}) async {
    final end = DateTime.now().add(const Duration(seconds: 60));
    while (DateTime.now().isBefore(end)) {
      if (await serverUp() == up) return;
      await wait(tester, 500);
    }
    fail('API did not go ${up ? 'up' : 'down'}');
  }

  AppLocalizations l10nOf(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(Scaffold).first));

  Future<void> launchAndSignIn(WidgetTester tester) async {
    await bootstrap(
      () =>
          const Directionality(textDirection: TextDirection.ltr, child: App()),
      flavor: AppFlavor.development,
      initialize: () async => dotenv.testLoad(fileInput: 'BASE_URL=$_base'),
    );
    await waitFor(tester, find.byType(TextFormField));
    await tester.enterText(find.byType(TextFormField).at(0), _user);
    await tester.enterText(find.byType(TextFormField).at(1), _pass);
    await tester.tap(find.byType(OutlinedButton).last);
    await waitFor(tester, find.byIcon(Icons.edit_note_rounded));
    await tester.tap(find.byIcon(Icons.edit_note_rounded));
    await waitFor(tester, find.byType(NotebookView));
    await wait(tester);
    // Debug builds float the debugger's bubble over the write bar's check
    // button: drag it up out of the way, as a tester would.
    final bubble = find.byIcon(Icons.bug_report);
    if (bubble.evaluate().isNotEmpty) {
      await tester.drag(bubble.last, const Offset(-150, -500));
      await wait(tester);
    }
  }

  Future<void> writeNote(WidgetTester tester, String text) async {
    // A snackbar (signed in, saved, deleted) floats over the write bar: wait
    // until it is gone, as a person would, or the taps land on it.
    await waitGone(tester, find.byType(SnackBar));
    // The app's own start-up takes over the text input channel after the
    // first note; give the test keyboard back so enterText reaches the field.
    if (!tester.testTextInput.isRegistered) tester.testTextInput.register();
    await tester.enterText(
      find.descendant(
        of: find.byType(NotebookView),
        matching: find.byType(TextField),
      ),
      text,
    );
    await wait(tester, 300);
    await tester.tap(find.byIcon(Icons.check_rounded).first);
    // FilledButton.icon is a subclass, which byType does not match.
    final save = find.byWidgetPredicate((w) => w is FilledButton);
    await waitFor(tester, save);
    await wait(tester, 500);
    await tester.tap(save.last);
    // find.text also matches the field itself, so wait for the save to clear
    // the field, then for the line on the page.
    final field = find.descendant(
      of: find.byType(NotebookView),
      matching: find.byType(TextField),
    );
    final end = DateTime.now().add(const Duration(seconds: 15));
    while ((tester.widget<TextField>(field).controller?.text ?? '')
        .isNotEmpty) {
      if (DateTime.now().isAfter(end)) fail('field not cleared after save');
      await tester.pump(const Duration(milliseconds: 100));
    }
    await waitFor(tester, find.text(text));
    await wait(tester);
  }

  Future<void> deleteNote(
    WidgetTester tester,
    String text, {
    bool undo = false,
  }) async {
    final l10n = l10nOf(tester);
    await tester.tap(find.text(text));
    await waitFor(tester, find.text(l10n.delete));
    await tester.tap(find.text(l10n.delete).last);
    await waitFor(tester, find.text(l10n.notebookDeleteConfirm));
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text(l10n.delete),
      ),
    );
    await waitFor(tester, find.text(l10n.notebookDeleted));
    if (undo) {
      // Let the floating snackbar finish sliding in, or the tap lands where
      // the button was mid-animation and misses.
      await wait(tester, 1200);
      await tester.tap(find.text(l10n.notebookUndo));
      await waitFor(tester, find.text(text));
    }
    await wait(tester);
  }

  Future<void> waitSent(WidgetTester tester) async {
    final engine = getIt<SyncEngine>();
    final end = DateTime.now().add(const Duration(seconds: 30));
    while (DateTime.now().isBefore(end)) {
      await engine.drain();
      if (await engine.unsentCount() == 0) return;
      await wait(tester, 500);
    }
    fail('outbox did not empty');
  }

  testWidgets('e2e $_phase', (tester) async {
    expect(_user, isNotEmpty, reason: 'pass E2E_USER');
    await launchAndSignIn(tester);

    if (_phase == 'write') {
      await writeNote(tester, noteKept);
      await writeNote(tester, noteUndone);
      await writeNote(tester, noteDeleted);
      await deleteNote(tester, noteUndone, undo: true);
      await deleteNote(tester, noteDeleted);
      await waitSent(tester);
      debugPrint('E2E_SYNCED');

      // One note while the API is down: it must wait in the outbox.
      debugPrint('E2E_STOP_SERVER');
      await waitServer(tester, up: false);
      await writeNote(tester, noteOffline);
      await wait(tester, 2000);
      expect(await getIt<SyncEngine>().unsentCount(), greaterThan(0));
      debugPrint('E2E_START_SERVER');
      await waitServer(tester, up: true);

      // Sign out from Settings: it must send the queued note first.
      final l10n = l10nOf(tester);
      await tester.tap(find.byIcon(Icons.settings_outlined).first);
      await waitFor(tester, find.text(l10n.signOut));
      // Let the page finish sliding in, or the tap aims off-screen.
      await wait(tester, 1200);
      await tester.ensureVisible(find.text(l10n.signOut).first);
      await wait(tester, 600);
      await tester.tap(find.text(l10n.signOut).first);
      // Sent, so the plain question, not the unsent-changes warning.
      await waitFor(tester, find.text(l10n.confirmSignOut), seconds: 40);
      // The dialog's title and its button both read "sign out": tap the button.
      await tester.tap(
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.text(l10n.signOut),
            )
            .last,
      );
      await waitFor(tester, find.byType(TextFormField));
      debugPrint('E2E_SIGNED_OUT');
    } else {
      expect(find.text(noteKept), findsOneWidget);
      expect(find.text(noteUndone), findsOneWidget);
      expect(find.text(noteOffline), findsOneWidget);
      expect(find.text(noteDeleted), findsNothing);
      debugPrint('E2E_REINSTALL_OK');
    }
  });
}
