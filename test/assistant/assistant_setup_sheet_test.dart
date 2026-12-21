import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy/assistant/assistant.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_net/jabhouy_net.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

class _Device extends AssistantDevice {
  @override
  Future<AssistantSupport> support() async => AssistantSupport.supported;
}

class _MobileData extends ConnectivityService {
  @override
  Future<bool> get isOnWifi async => false;

  @override
  Future<bool> get isOnline async => true;
}

void main() {
  testWidgets('on mobile data the size is shown before the download starts', (
    tester,
  ) async {
    var installs = 0;
    final controller = AssistantController(
      _Device(),
      _MobileData(),
      isInstalled: () async => false,
      install: ({required onProgress}) async => installs++,
    );
    await controller.check();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showAssistantSetupSheet(context, controller: controller),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Download (2.6 GB)'));
    await tester.pumpAndSettle();
    expect(find.text('Download on mobile data?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(installs, 0);

    await tester.tap(find.text('Download (2.6 GB)'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('assistant-use-mobile-data')));
    await tester.pumpAndSettle();
    expect(installs, 1);
    expect(controller.status, AssistantModelStatus.ready);
  });
}
