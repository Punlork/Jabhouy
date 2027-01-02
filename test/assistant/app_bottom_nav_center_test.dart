import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

void main() {
  testWidgets('the centre widget sits between two equal halves of the tabs', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          bottomNavigationBar: AppBottomNav(
            tabs: const [
              AppNavTab(icon: Icons.store, label: 'Shop'),
              AppNavTab(icon: Icons.people, label: 'Credit'),
              AppNavTab(icon: Icons.edit, label: 'Notes'),
            ],
            selectedIndex: 0,
            onTabChanged: (_) {},
            actionLabel: null,
            center: const SizedBox(key: Key('centre'), width: 56, height: 56),
          ),
        ),
      ),
    );
    final screen = tester.getSize(find.byType(Scaffold));
    final centre = tester.getCenter(find.byKey(const Key('centre')));
    expect(centre.dx, moreOrLessEquals(screen.width / 2, epsilon: 1));
    expect(tester.getCenter(find.text('Shop')).dx, lessThan(centre.dx));
    expect(tester.getCenter(find.text('Credit')).dx, greaterThan(centre.dx));
  });
}
