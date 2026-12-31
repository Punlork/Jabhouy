import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy/assistant/ui/assistant_button.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

void main() {
  // The tablet layout has no bottom bar, so the mic has to be in the rail.
  for (final size in const [Size(960, 600), Size(800, 320)]) {
    testWidgets('the mic is at the foot of the rail at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Row(
              children: [
                AppNavRail(
                  tabs: const [
                    AppNavTab(icon: Icons.store, label: 'Shop'),
                    AppNavTab(icon: Icons.people, label: 'Credit'),
                    AppNavTab(icon: Icons.wallet, label: 'Income'),
                    AppNavTab(icon: Icons.edit, label: 'Notes'),
                  ],
                  selectedIndex: 0,
                  onTabChanged: (_) {},
                  bottom: AssistantButton(serverUrl: Uri.parse('http://pc')),
                ),
                const Expanded(child: SizedBox()),
              ],
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final mic = tester.getRect(find.byType(AssistantButton));
      expect(mic.bottom, lessThanOrEqualTo(size.height));
      expect(mic.top, greaterThan(size.height - 100));
      expect(mic.right, lessThanOrEqualTo(AppNavRail.width));
      expect(find.byType(AssistantButton).hitTestable(), findsOneWidget);
    });
  }
}
