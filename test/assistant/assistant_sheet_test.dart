import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy/assistant/assistant.dart';
import 'package:jabhouy_assistant/jabhouy_assistant.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

/// Answers every question with one fixed reply.
class _FixedModel implements AssistantModel {
  _FixedModel(this.reply);

  final ModelReply reply;
  final asked = <String>[];

  @override
  Future<ModelReply> ask(AssistantPrompt prompt) async {
    asked.add(prompt.userText);
    return reply;
  }
}

Future<_FixedModel> _pump(WidgetTester tester, ModelReply reply) async {
  final model = _FixedModel(reply);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme,
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: BlocProvider(
          create: (_) => AssistantCubit(
            model: model,
            data: FixtureShopData.fromJson(),
            canWrite: true,
          ),
          child: const AssistantSheet(),
        ),
      ),
    ),
  );
  return model;
}

void main() {
  testWidgets('a balance is drawn from the shop data, not the model', (
    tester,
  ) async {
    final model = await _pump(
      tester,
      const ToolCallReply('customer_balance', {'customer': 'ដារា'}),
    );
    await tester.tap(find.text('How much does Dara owe?'));
    await tester.pumpAndSettle();
    expect(model.asked, ['How much does Dara owe?']);
    expect(find.text('ដារា'), findsOneWidget);
    expect(find.text('Owes 25,000 ៛'), findsOneWidget);
  });

  testWidgets('two customers with one name ask which, and a pick asks again', (
    tester,
  ) async {
    final model = await _pump(
      tester,
      const ToolCallReply('customer_balance', {'customer': 'សុខ'}),
    );
    await tester.enterText(find.byType(TextField), 'សុខជំពាក់ប៉ុន្មាន?');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(find.text('Which សុខ?'), findsOneWidget);
    await tester.tap(find.text('សុខ · ហាងកាហ្វេ'));
    await tester.pumpAndSettle();
    expect(model.asked.last, 'សុខជំពាក់ប៉ុន្មាន? ហាងកាហ្វេ');
  });

  testWidgets('a proposed change is not saved in this version', (tester) async {
    await _pump(
      tester,
      const ToolCallReply('add_credit', {'customer': 'ដារា', 'amount': 5000}),
    );
    await tester.enterText(find.byType(TextField), 'ដារាជំពាក់ 5000');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Saving changes by voice comes in the next version'),
      findsOneWidget,
    );
  });

  testWidgets('a price shows the tier and the unit asked for', (tester) async {
    await _pump(
      tester,
      const ToolCallReply('item_price', {
        'item': 'Kulen',
        'tier': 'wholesale',
        'unit': 'case',
      }),
    );
    await tester.tap(find.text('How much is a case of water?'));
    await tester.pumpAndSettle();
    expect(find.text('ទឹកសុទ្ធ'), findsOneWidget);
    expect(find.text('កេស (24) · Wholesale price: 18,000 ៛'), findsOneWidget);
  });
}
