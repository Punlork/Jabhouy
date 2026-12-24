import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jabhouy/assistant/assistant.dart';
import 'package:jabhouy/credit/credit.dart';
import 'package:jabhouy/notebook/notebook.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_net/jabhouy_net.dart';
import 'package:jabhouy_shop/jabhouy_shop.dart';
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

const _water = Item(
  id: 'i1',
  name: 'ទឹកសុទ្ធ',
  prices: [
    PriceOption(
      id: 'p1',
      unit: 'កេស',
      packQty: 24,
      currency: Currency.khr,
      price: 20000,
      cost: 15000,
    ),
  ],
);

/// The chat, the real forms and an in-memory database; only the assistant
/// server is made up.
void main() {
  late CreditRepository credits;
  late ItemRepository items;
  late NotebookRepository notebook;
  late List<Map<String, dynamic>> asked;
  late Map<String, dynamic> Function(Map<String, dynamic> body) reply;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 15)),
      );
      await tester.pump(const Duration(milliseconds: 80));
    }
  }

  Future<T> real<T>(WidgetTester tester, Future<T> Function() f) async =>
      (await tester.runAsync(f)) as T;

  Future<List<Credit>> unpaid(WidgetTester tester) =>
      real(tester, () => credits.watchCredits().first);

  Future<void> open(WidgetTester tester) async {
    final db = AppDatabase(NativeDatabase.memory());
    final connectivity = _Connectivity();
    when(() => connectivity.isOnline).thenAnswer((_) async => false);
    final engine = SyncEngine(
      database: db,
      transport: AdapterSyncTransport([]),
    );
    credits = CreditRepository(CreditDao(db), _Scope(), engine, connectivity);
    items = ItemRepository(ItemDao(db), _Scope(), engine, connectivity);
    notebook = NotebookRepository(
      NotebookDao(db),
      _Scope(),
      engine,
      connectivity,
    );
    asked = [];
    await tester.runAsync(() async {
      await credits.saveCustomer(const CreditCustomer(id: 'c3', name: 'ដារា'));
      await items.saveItem(_water);
      for (final (id, amount) in [('k1', 25000), ('k2', 9000)]) {
        await credits.saveCredit(
          Credit(
            id: id,
            customerId: 'c3',
            currency: Currency.khr,
            khrPerUsd: 4000,
            amount: amount,
            takenAt: DateTime.utc(2026, 12, 19),
          ),
        );
      }
    });
    tester.view.physicalSize = const Size(780, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: BlocProvider(
          create: (_) => AssistantChatCubit(
            AssistantServer(
              url: Uri.parse('http://localhost:8789'),
              shopId: () => 's1',
              cookie: () => 's=1',
              client: MockClient((r) async {
                final body = jsonDecode(r.body) as Map<String, dynamic>;
                asked.add(body);
                return http.Response.bytes(
                  utf8.encode(jsonEncode(reply(body))),
                  200,
                );
              }),
            ),
          ),
          child: AssistantChatPage(
            actions: AssistantActions(
              credits: credits,
              items: items,
              notebook: notebook,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> say(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField).last, text);
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await settle(tester);
  }

  Map<String, dynamic> proposal(Map<String, dynamic> action) => {
    'type': 'proposal',
    'action': action,
  };
  const dara = {'id': 'c3', 'name': 'ដារា', 'note': null};
  Map<String, dynamic> credit(String id, int amount) => {
    'id': id,
    'customerId': 'c3',
    'takenAt': '2026-12-19T03:00:00.000Z',
    'currency': 'KHR',
    'amount': amount,
    'lines': <Object>[],
  };
  final addCredit = {
    'tool': 'add_credit',
    'customer': dara,
    'customerSaid': 'ដារា',
    'lines': [
      {'priceId': 'p1', 'name': 'ទឹកសុទ្ធ', 'unit': 'កេស', 'qty': 2},
      {'priceId': null, 'name': 'សាប៊ូ', 'unit': '', 'qty': 1},
    ],
    'amount': null,
    'currency': 'KHR',
    'dueDate': '2026-12-31',
    'note': null,
  };

  testWidgets('a price is answered in the chat, with the total', (
    tester,
  ) async {
    await open(tester);
    reply = (_) => {
      'type': 'price',
      'item': {'id': 'i1', 'name': 'ទឹកសុទ្ធ'},
      'tier': 'selling',
      'qty': 3,
      'unitFound': true,
      'rows': [
        {
          'unit': 'កេស',
          'packQty': 24,
          'currency': 'KHR',
          'unitPrice': 20000,
          'total': 60000,
        },
      ],
    };
    await say(tester, 'x');
    expect(
      find.text('កេស (24) · Selling price: 20,000 ៛ × 3 = 60,000 ៛'),
      findsOneWidget,
    );
  });

  testWidgets('a question about another shop is refused', (tester) async {
    await open(tester);
    reply = (_) => {'type': 'other_shop'};
    await say(tester, 'x');
    expect(find.textContaining('only knows your own shop'), findsOneWidget);
  });

  testWidgets('picking one of two customers asks again with their id', (
    tester,
  ) async {
    await open(tester);
    reply = (body) => body.containsKey('customerId')
        ? {
            'type': 'balance',
            'customer': dara,
            'totals': <Object>[],
            'withoutAmount': 0,
            'credits': <Object>[],
          }
        : {
            'type': 'ask',
            'reason': 'which_customer',
            'said': 'ដារា',
            'customers': [
              {...dara, 'note': 'market'},
              {'id': 'c9', 'name': 'ដារា', 'note': 'cafe'},
            ],
          };
    await say(tester, 'q');
    await tester.tap(find.text('ដារា · market'));
    await settle(tester);
    expect(asked.last, {'text': 'q', 'customerId': 'c3'});
    expect(find.text('ដារា owes nothing'), findsOneWidget);
  });

  testWidgets('a credit opens filled in, saves only on Save, and undoes', (
    tester,
  ) async {
    await open(tester);
    reply = (_) => proposal(addCredit);
    await say(tester, 'x');
    expect(find.byType(CreditFormPage), findsOneWidget);
    expect(find.text('ដារា'), findsOneWidget);
    expect(find.text('Not added, please choose: សាប៊ូ ×1'), findsOneWidget);
    expect(await unpaid(tester), hasLength(2));

    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(find.byType(CreditFormPage), findsNothing);
    expect(find.text('Saved: ដារា · 40,000 ៛'), findsOneWidget);
    final saved = (await unpaid(tester)).firstWhere((c) => c.amount == 40000);
    expect(saved.dueDate, '2026-12-31');

    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(find.text('Undone.'), findsOneWidget);
    expect(await unpaid(tester), hasLength(2));
  });

  testWidgets('leaving the form saves nothing, and it can be reopened', (
    tester,
  ) async {
    await open(tester);
    reply = (_) => proposal(addCredit);
    await say(tester, 'x');
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await settle(tester);
    expect(find.text('Nothing was saved.'), findsOneWidget);
    expect(await unpaid(tester), hasLength(2));
    await tester.tap(find.text('Check and save'));
    await settle(tester);
    expect(find.byType(CreditFormPage), findsOneWidget);
  });

  testWidgets('undo leaves a credit that changed since alone', (tester) async {
    await open(tester);
    reply = (_) => proposal(addCredit);
    await say(tester, 'x');
    await tester.tap(find.text('Save'));
    await settle(tester);
    final saved = (await unpaid(tester)).firstWhere((c) => c.amount == 40000);
    await real(tester, () => credits.markPaid(saved.id));
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(find.textContaining('Undo is too late'), findsOneWidget);
    expect(await real(tester, () => credits.credit(saved.id)), isNotNull);
  });

  testWidgets('mark paid lists the credits first, and undo unpays them', (
    tester,
  ) async {
    await open(tester);
    reply = (_) => proposal({
      'tool': 'mark_paid',
      'customer': dara,
      'credits': [credit('k1', 25000), credit('k2', 9000)],
      'totals': <Object>[],
    });
    await say(tester, 'x');
    expect(find.text('25,000 ៛'), findsOneWidget);
    expect(find.text('9,000 ៛'), findsOneWidget);
    expect(find.text('Total: 34,000 ៛'), findsOneWidget);
    expect(await unpaid(tester), hasLength(2));
    await tester.tap(find.text('Mark as paid'));
    await settle(tester);
    expect(await unpaid(tester), isEmpty);
    await tester.tap(find.text('Undo'));
    await settle(tester);
    final back = await unpaid(tester);
    expect(back, hasLength(2));
    expect(back.every((c) => c.paidAt == null), isTrue);
  });

  testWidgets('a credit already paid here is not offered', (tester) async {
    await open(tester);
    await real(tester, () => credits.markPaid('k1'));
    reply = (_) => proposal({
      'tool': 'mark_paid',
      'customer': dara,
      'credits': [credit('k1', 25000), credit('k2', 9000)],
      'totals': <Object>[],
    });
    await say(tester, 'x');
    expect(find.byType(MarkPaidSheet), findsNothing);
    expect(find.textContaining("doesn't have that record"), findsOneWidget);
  });

  testWidgets('which credit: tapping one marks only that one', (tester) async {
    await open(tester);
    reply = (_) => {
      'type': 'ask',
      'reason': 'which_credit',
      'customer': dara,
      'credits': [credit('k1', 25000), credit('k2', 9000)],
    };
    await say(tester, 'x');
    await tester.tap(find.textContaining('9,000 ៛'));
    await settle(tester);
    await tester.tap(find.text('Mark as paid'));
    await settle(tester);
    expect((await unpaid(tester)).map((c) => c.id), ['k1']);
  });

  testWidgets('a price change shows old and new, saves, and undoes', (
    tester,
  ) async {
    await open(tester);
    reply = (_) => proposal({
      'tool': 'update_item_price',
      'item': {'id': 'i1', 'name': 'ទឹកសុទ្ធ'},
      'priceId': 'p1',
      'before': null,
      'after': {
        'unit': 'កេស',
        'packQty': 24,
        'currency': 'KHR',
        'selling': 21000,
        'wholesale': null,
        'cost': 15000,
      },
    });
    Future<int?> price() async => (await real(
      tester,
      () => items.watchItems().first,
    )).single.prices.single.price;
    await say(tester, 'x');
    expect(
      find.text('កេស (24) · Selling price: 20,000 ៛ → 21,000 ៛'),
      findsOneWidget,
    );
    expect(await price(), 20000);
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(await price(), 21000);
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(await price(), 20000);
  });

  testWidgets('a new item opens with its price rows', (tester) async {
    await open(tester);
    reply = (_) => proposal({
      'tool': 'create_item',
      'name': 'សាប៊ូ',
      'prices': [
        {
          'unit': 'កញ្ចប់',
          'packQty': null,
          'currency': 'USD',
          'selling': 150,
          'wholesale': null,
          'cost': null,
        },
      ],
    });
    await say(tester, 'x');
    await tester.tap(find.text('Save'));
    await settle(tester);
    final all = await real(tester, () => items.watchItems().first);
    final soap = all.firstWhere((i) => i.name == 'សាប៊ូ');
    expect(soap.prices.single.price, 150);
    expect(soap.prices.single.currency, Currency.usd);
  });

  testWidgets('a note opens with its words and customer', (tester) async {
    await open(tester);
    reply = (_) => proposal({
      'tool': 'add_note',
      'text': 'ដារាសងថ្ងៃសៅរ៍',
      'customer': dara,
    });
    await say(tester, 'x');
    expect(find.byType(NoteWritePage), findsOneWidget);
    await tester.tap(find.text('Save'));
    await settle(tester);
    final notes = await real(tester, () => notebook.watchEntries().first);
    expect(notes.single.body, 'ដារាសងថ្ងៃសៅរ៍');
    expect(notes.single.customerId, 'c3');
  });
}
