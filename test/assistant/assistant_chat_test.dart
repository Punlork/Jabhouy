import 'dart:async';
import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  _Scope([this.role = MemberRole.owner]);

  @override
  final MemberRole role;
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

  Future<void> open(
    WidgetTester tester, {
    bool voice = false,
    OfflineVoice? offline,
    MemberRole role = MemberRole.owner,
  }) async {
    final db = AppDatabase(NativeDatabase.memory());
    final connectivity = _Connectivity();
    when(() => connectivity.isOnline).thenAnswer((_) async => false);
    final engine = SyncEngine(
      database: db,
      transport: AdapterSyncTransport([]),
    );
    final scope = _Scope(role);
    credits = CreditRepository(CreditDao(db), scope, engine, connectivity);
    items = ItemRepository(ItemDao(db), scope, engine, connectivity);
    notebook = NotebookRepository(NotebookDao(db), scope, engine, connectivity);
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
                if (r.url.path.endsWith('/transcribe')) {
                  return http.Response.bytes(
                    utf8.encode('{"text":"ដារា ជំពាក់"}'),
                    200,
                  );
                }
                final body = jsonDecode(r.body) as Map<String, dynamic>;
                asked.add(body);
                return http.Response.bytes(
                  utf8.encode(jsonEncode(reply(body))),
                  200,
                );
              }),
            ),
          ),
          child: Builder(
            builder: (context) {
              final page = AssistantChatPage(
                actions: AssistantActions(
                  credits: credits,
                  items: items,
                  notebook: notebook,
                ),
                offlineVoice: offline,
              );
              return voice
                  ? VoiceScope(service: DeviceSpeechService(), child: page)
                  : page;
            },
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

  Map<String, dynamic> proposal(String action, Map<String, dynamic> fields) => {
    'type': 'proposal',
    'action': {
      'entity': action.split('.').first,
      'operation': action.split('.').last,
      'fields': fields,
    },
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
    expect(asked.last, {
      'v': 3,
      'text': 'q',
      'history': <Object>[],
      'customerId': 'c3',
    });
    expect(find.text('ដារា owes nothing'), findsOneWidget);
  });

  testWidgets('a credit opens filled in, saves only on Save, and undoes', (
    tester,
  ) async {
    await open(tester);
    reply = (_) => proposal('credit.create', addCredit);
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
    reply = (_) => proposal('credit.create', addCredit);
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
    reply = (_) => proposal('credit.create', addCredit);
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

  Credit edited(
    Credit c, {
    String? customerId,
    String? dueDate,
    String? note,
  }) => Credit(
    id: c.id,
    customerId: customerId ?? c.customerId,
    currency: c.currency,
    khrPerUsd: c.khrPerUsd,
    amount: c.amount,
    takenAt: c.takenAt,
    dueDate: dueDate ?? c.dueDate,
    note: note ?? c.note,
    lines: c.lines,
  );
  for (final (what, change) in <(String, Credit Function(Credit))>[
    ('note', (c) => edited(c, note: 'pays on Friday')),
    ('due date', (c) => edited(c, dueDate: '2027-01-15')),
    ('customer', (c) => edited(c, customerId: 'c4')),
  ]) {
    testWidgets('undo leaves a credit with a new $what alone', (tester) async {
      await open(tester);
      reply = (_) => proposal('credit.create', addCredit);
      await say(tester, 'x');
      await tester.tap(find.text('Save'));
      await settle(tester);
      final saved = (await unpaid(tester)).firstWhere((c) => c.amount == 40000);
      await tester.runAsync(() async {
        await credits.saveCustomer(
          const CreditCustomer(id: 'c4', name: 'សុខា'),
        );
        await credits.saveCredit(change(saved));
      });
      await tester.tap(find.text('Undo'));
      await settle(tester);
      expect(find.textContaining('Undo is too late'), findsOneWidget);
      expect(await real(tester, () => credits.credit(saved.id)), isNotNull);
    });
  }

  testWidgets('a viewer adds a credit or customer, but gets no Undo', (
    tester,
  ) async {
    await open(tester, role: MemberRole.viewer);
    reply = (_) => proposal('credit.create', addCredit);
    await say(tester, 'x');
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(find.text('Saved: ដារា · 40,000 ៛'), findsOneWidget);
    expect(find.text('Undo'), findsNothing);

    reply = (_) => proposal('customer.create', {'name': 'សុខា'});
    await say(tester, 'y');
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(find.text('Saved: សុខា'), findsOneWidget);
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('mark paid lists the credits first, and undo unpays them', (
    tester,
  ) async {
    await open(tester);
    reply = (_) => proposal('credit.update', {
      'paid': true,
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
    reply = (_) => proposal('credit.update', {
      'paid': true,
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
      'operation': 'update',
      'fields': {'paid': true},
    };
    await say(tester, 'x');
    expect(find.text('All of them'), findsOneWidget);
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
    reply = (_) => proposal('item.update', {
      'newName': null,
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
    reply = (_) => proposal('item.create', {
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
    reply = (_) =>
        proposal('note.create', {'text': 'ដារាសងថ្ងៃសៅរ៍', 'customer': dara});
    await say(tester, 'x');
    expect(find.byType(NoteWritePage), findsOneWidget);
    await tester.tap(find.text('Save'));
    await settle(tester);
    final notes = await real(tester, () => notebook.watchEntries().first);
    expect(notes.single.body, 'ដារាសងថ្ងៃសៅរ៍');
    expect(notes.single.customerId, 'c3');
  });

  testWidgets('a new customer: the form with the name, saves, undoes', (
    tester,
  ) async {
    await open(tester);
    reply = (_) => proposal('customer.create', {'name': 'សុខា'});
    Future<List<String>> names() async => [
      for (final b in await real(tester, () => credits.watchCustomers().first))
        b.customer.name,
    ];
    await say(tester, 'x');
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('សុខា'), findsOneWidget);
    expect(await names(), ['ដារា']);
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(await names(), containsAll(['ដារា', 'សុខា']));
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(await names(), ['ដារា']);
  });

  const water = {'id': 'i1', 'name': 'ទឹកសុទ្ធ'};

  testWidgets('deleting an item asks first, and undo brings it back', (
    tester,
  ) async {
    await open(tester);
    reply = (_) => proposal('item.delete', {'item': water});
    Future<List<Item>> all() => real(tester, () => items.watchItems().first);
    await say(tester, 'x');
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(find.text('Nothing was saved.'), findsOneWidget);
    expect(await all(), hasLength(1));

    await tester.tap(find.widgetWithText(ActionChip, 'Delete'));
    await settle(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await settle(tester);
    expect(find.text('Deleted: ទឹកសុទ្ធ'), findsOneWidget);
    expect(await all(), isEmpty);
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect((await all()).single.prices.single.cost, 15000);
  });

  testWidgets('a new name for an item keeps its prices, and undoes', (
    tester,
  ) async {
    await open(tester);
    reply = (_) => proposal('item.update', {
      'item': water,
      'newName': 'ទឹកបរិសុទ្ធ',
      'priceId': null,
      'before': null,
      'after': null,
    });
    Future<Item> one() async =>
        (await real(tester, () => items.watchItems().first)).single;
    await say(tester, 'x');
    expect(find.text('Item name: ទឹកសុទ្ធ → ទឹកបរិសុទ្ធ'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect((await one()).name, 'ទឹកបរិសុទ្ធ');
    expect((await one()).prices.single.price, 20000);
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect((await one()).name, 'ទឹកសុទ្ធ');
  });

  testWidgets('a customer: renamed in the form, not deleted with credits', (
    tester,
  ) async {
    await open(tester);
    Future<String> name() async => (await real(
      tester,
      () => credits.watchCustomers().first,
    )).single.customer.name;
    reply = (_) =>
        proposal('customer.update', {'customer': dara, 'newName': 'ដារ៉ា'});
    await say(tester, 'x');
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(await name(), 'ដារ៉ា');
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(await name(), 'ដារា');

    // The server may not know of a credit still waiting on this phone.
    reply = (_) => proposal('customer.delete', {'customer': dara});
    await say(tester, 'y');
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await settle(tester);
    expect(await name(), 'ដារា');
    expect(find.text('Nothing was saved.'), findsOneWidget);

    reply = (_) => {'type': 'has_credits', 'customer': dara};
    await say(tester, 'z');
    expect(find.textContaining('still has credits'), findsWidgets);
  });

  testWidgets('a customer without credits is deleted and comes back', (
    tester,
  ) async {
    await open(tester);
    await real(
      tester,
      () => credits.saveCustomer(
        const CreditCustomer(id: 'c9', name: 'Lina', phone: '012'),
      ),
    );
    reply = (_) => proposal('customer.delete', {
      'customer': {'id': 'c9', 'name': 'Lina', 'note': null},
    });
    Future<List<CreditCustomer>> all() async => [
      for (final b in await real(tester, () => credits.watchCustomers().first))
        b.customer,
    ];
    await say(tester, 'x');
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await settle(tester);
    expect(await all(), hasLength(1));
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect((await all()).firstWhere((c) => c.id == 'c9').phone, '012');
  });

  testWidgets('deleting credits lists them first, and undo restores them', (
    tester,
  ) async {
    await open(tester);
    reply = (_) => {
      'type': 'ask',
      'reason': 'which_credit',
      'customer': dara,
      'credits': [credit('k1', 25000), credit('k2', 9000)],
      'operation': 'delete',
      'fields': <String, dynamic>{},
    };
    await say(tester, 'x');
    expect(find.text('All of them'), findsNothing);
    await tester.tap(find.textContaining('9,000 ៛'));
    await settle(tester);
    expect(find.text('Delete these credits of ដារា?'), findsOneWidget);
    expect(await unpaid(tester), hasLength(2));
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await settle(tester);
    expect((await unpaid(tester)).map((c) => c.id), ['k1']);
    expect(find.text('Deleted: ដារា · 9,000 ៛'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(await unpaid(tester), hasLength(2));
  });

  testWidgets('correcting a credit opens it with the new amount', (
    tester,
  ) async {
    await open(tester);
    reply = (_) => proposal('credit.update', {
      'customer': dara,
      'credits': [credit('k1', 25000)],
      'changes': {
        'amount': 20000,
        'currency': 'KHR',
        'dueDate': '2026-12-31',
        'note': null,
      },
    });
    Future<Credit> k1() =>
        real(tester, () async => (await credits.credit('k1'))!);
    await say(tester, 'x');
    expect(find.byType(CreditFormPage), findsOneWidget);
    expect(find.text('25,000 ៛ → 20,000 ៛'), findsOneWidget);
    expect((await k1()).amount, 25000);
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect((await k1()).amount, 20000);
    expect((await k1()).dueDate, '2026-12-31');
    expect(await unpaid(tester), hasLength(2), reason: 'not a second credit');
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect((await k1()).amount, 25000);
    expect((await k1()).dueDate, isNull);
  });

  testWidgets('notes are found on the phone: read, change, delete', (
    tester,
  ) async {
    await open(tester);
    await tester.runAsync(() async {
      for (final (body, customer) in [
        ('ទិញ ទឹកកក ស្អែក', null),
        ('សងថ្ងៃសៅរ៍', 'c3'),
        ('យកឥវ៉ាន់', 'c3'),
      ]) {
        await notebook.write(
          body: body,
          kind: NotebookKind.note,
          customerId: customer,
        );
      }
    });
    Future<Set<String>> bodies() async => {
      for (final e in await real(tester, () => notebook.watchEntries().first))
        e.body,
    };
    reply = (_) => proposal('note.read', {'find': '', 'customer': dara});
    await say(tester, 'a');
    expect(find.byType(NotesSheet), findsOneWidget);
    expect(find.text('សងថ្ងៃសៅរ៍'), findsOneWidget);
    expect(find.text('ទិញ ទឹកកក ស្អែក'), findsNothing);
    Navigator.of(tester.element(find.byType(NotesSheet))).pop();
    await settle(tester);

    // Typed without the spaces.
    reply = (_) =>
        proposal('note.delete', {'find': 'ទិញទឹកកក', 'customer': null});
    await say(tester, 'b');
    expect(find.text('Delete this note?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await settle(tester);
    expect(await bodies(), {'សងថ្ងៃសៅរ៍', 'យកឥវ៉ាន់'});
    await tester.tap(find.text('Undo'));
    await settle(tester);
    expect(await bodies(), hasLength(3));

    // Two fit: choose one, then its words are changed in the form.
    reply = (_) => proposal('note.update', {
      'find': '',
      'customer': dara,
      'text': 'សងថ្ងៃអាទិត្យ',
    });
    await say(tester, 'c');
    expect(find.text('Which note?'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(NotesSheet),
        matching: find.text('សងថ្ងៃសៅរ៍'),
      ),
    );
    await settle(tester);
    expect(find.byType(NoteWritePage), findsOneWidget);
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(await bodies(), contains('សងថ្ងៃអាទិត្យ'));
    expect(await bodies(), isNot(contains('សងថ្ងៃសៅរ៍')));

    reply = (_) => proposal('note.read', {'find': 'មិនមាន', 'customer': null});
    await say(tester, 'd');
    expect(find.textContaining('No note about that'), findsOneWidget);
  });

  testWidgets('small talk and missing details get their own words', (
    tester,
  ) async {
    await open(tester);
    reply = (_) => {'type': 'chat', 'kind': 'greeting'};
    await say(tester, 'hello');
    expect(find.textContaining('Hello! Ask me a price'), findsOneWidget);
    reply = (_) => {'type': 'ask', 'reason': 'missing_customer'};
    await say(tester, 'x');
    expect(find.text('Which customer?'), findsOneWidget);
    expect((asked.last['history'] as List<dynamic>).last, {
      'said': 'hello',
      'type': 'chat',
    });
    await say(tester, 'y');
    expect((asked.last['history'] as List<dynamic>).last, {
      'said': 'x',
      'type': 'ask',
      'reason': 'missing_customer',
    });
  });

  testWidgets('the next question carries what was said and done', (
    tester,
  ) async {
    await open(tester);
    reply = (_) => proposal('credit.create', addCredit);
    await say(tester, 'first');
    await tester.tap(find.text('Save'));
    await settle(tester);
    reply = (_) => {'type': 'ask', 'reason': 'missing_note'};
    await say(tester, 'with a note too');
    expect(find.text('What should the note say?'), findsOneWidget);
    expect(asked.last['history'], [
      {
        'said': 'first',
        'type': 'proposal',
        'tool': 'credit.create',
        'name': 'ដារា',
        'step': 'saved',
      },
    ]);
    await say(tester, 'pays on Friday');
    expect((asked.last['history'] as List<dynamic>).last, {
      'said': 'with a note too',
      'type': 'ask',
      'reason': 'missing_note',
    });
  });

  testWidgets('a credit picked from a list and saved is no open question', (
    tester,
  ) async {
    await open(tester);
    reply = (_) => {
      'type': 'ask',
      'reason': 'which_credit',
      'customer': dara,
      'operation': 'update',
      'fields': <String, dynamic>{},
      'credits': [credit('k1', 25000), credit('k2', 9000)],
    };
    await say(tester, 'ដារា paid');
    await tester.tap(find.textContaining('9,000 ៛'));
    await settle(tester);
    await tester.tap(find.text('Mark as paid'));
    await settle(tester);
    expect(find.textContaining('Saved: '), findsOneWidget);
    reply = (_) => {'type': 'not_offered'};
    await say(tester, 'next');
    expect((asked.last['history'] as List<dynamic>).last, {
      'said': 'ដារា paid',
      'type': 'proposal',
      'tool': 'credit.paid',
      'name': 'ដារា',
      'step': 'saved',
    });
  });

  testWidgets('what is said stops at the 500 of the field, and a lost round '
      'names the computer only for its own mic', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const channel = MethodChannel('jabhouy/voice');
    final messenger = tester.binding.defaultBinaryMessenger;
    var id = 0;
    var lost = false;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'start') {
        id = (call.arguments as Map<Object?, Object?>)['id']! as int;
        return true;
      }
      if (call.method == 'stop' && lost) throw PlatformException(code: 'x');
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    reply = (_) => {'type': 'not_offered'};
    await open(tester, voice: true);
    final mic = find.byIcon(Icons.mic_none_rounded);
    await tester.tap(mic.last);
    await tester.pump();
    await messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(
        MethodCall('text', {'id': id, 'value': 'ក' * 600}),
      ),
      (_) {},
    );
    await settle(tester);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'ក' * 500,
    );

    lost = true;
    await tester.enterText(find.byType(TextField), '');
    for (final (name, namesComputer) in [
      ('Google', false),
      ('My computer', true),
    ]) {
      await tester.tap(find.text(name));
      await tester.pump();
      await tester.tap(mic.last);
      await tester.pump();
      await tester.tap(find.byIcon(Icons.stop_rounded));
      await settle(tester);
      expect(find.textContaining("Couldn't turn that"), findsOneWidget);
      expect(
        find.textContaining('Tailscale'),
        namesComputer ? findsOneWidget : findsNothing,
      );
      await tester.pump(const Duration(seconds: 10));
      await settle(tester);
    }
    await tester.tap(find.text('Google'));
    await tester.pump();
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a model not built for this phone is not offered', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const models = MethodChannel('jabhouy/offline_voice');
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(models, (call) async {
        final model = (call.arguments as Map<Object?, Object?>)['model'];
        return switch (call.method) {
          'runs' => model != 'tiny',
          'ready' => false,
          _ => null,
        };
      });
    addTearDown(() => messenger.setMockMethodCallHandler(models, null));
    await open(tester, voice: true, offline: OfflineVoice.forTest());
    await settle(tester);
    expect(find.text('Kiri'), findsOneWidget);
    expect(find.text('TinyASR'), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('two mics: live words from Google, or the computer after stop', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const channel = MethodChannel('jabhouy/voice');
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      final record =
          calls.lastWhere((c) => c.method == 'start').arguments
              as Map<Object?, Object?>;
      return switch (call.method) {
        'start' => true,
        'stop' when record['record'] == true => Uint8List(4000),
        _ => null,
      };
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    Future<void> event(String name, Object? value) async {
      final id =
          (calls.lastWhere((c) => c.method == 'start').arguments
              as Map<Object?, Object?>)['id'];
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(
          MethodCall(name, {'id': id, 'value': value}),
        ),
        (_) {},
      );
      await tester.pump();
    }

    String field() =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;

    reply = (_) => {'type': 'not_offered'};
    await open(tester, voice: true);
    await tester.tap(find.byIcon(Icons.mic_none_rounded).last);
    await tester.pump();
    expect(calls.last.arguments, containsPair('locale', 'km-KH'));
    await event('text', 'ដារា');
    expect(find.text('ដារា'), findsOneWidget, reason: 'in the panel');
    await event('phrase', null);
    await event('text', 'ជំពាក់');
    expect(find.text('ដារា ជំពាក់'), findsOneWidget);
    expect(field(), isEmpty);
    await tester.tap(find.byIcon(Icons.stop_rounded));
    await settle(tester);
    expect(field(), 'ដារា ជំពាក់');
    expect(asked, isEmpty, reason: 'never sent by itself');
    expect(find.textContaining(' s'), findsWidgets);

    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.text('My computer'));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.mic_none_rounded).last);
    await tester.pump();
    expect(calls.last.arguments, containsPair('record', true));
    await event('level', 0.5);
    expect(find.text('ខ្មែរ'), findsNothing);
    await tester.tap(find.byIcon(Icons.stop_rounded));
    await settle(tester);
    expect(field(), 'ដារា ជំពាក់');
    expect(asked, isEmpty);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a mic without internet is downloaded once, then writes', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const mic = MethodChannel('jabhouy/voice');
    const models = MethodChannel('jabhouy/offline_voice');
    var id = 0;
    bool listening(MethodCall call) {
      final args = call.arguments as Map<Object?, Object?>;
      expect(args['live'], isTrue);
      id = args['id']! as int;
      return true;
    }

    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(
        mic,
        (call) async => switch (call.method) {
          'start' => listening(call),
          _ => null,
        },
      );
    final calls = <String>[];
    Object? names;
    var download = Completer<bool>();
    var words = '';
    Completer<String>? writing;
    messenger.setMockMethodCallHandler(models, (call) async {
      final args = call.arguments as Map<Object?, Object?>;
      calls.add('${call.method} ${args['model']}');
      if (args['first'] == true) names = args['names'];
      return switch (call.method) {
        'ready' => false,
        'download' => await download.future,
        'load' => true,
        'hear' => words,
        'finish' => await writing!.future,
        _ => null,
      };
    });
    addTearDown(() {
      messenger
        ..setMockMethodCallHandler(mic, null)
        ..setMockMethodCallHandler(models, null);
    });
    final mics = find.byIcon(Icons.mic_none_rounded);
    Future<void> say() async {
      await messenger.handlePlatformMessage(
        mic.name,
        mic.codec.encodeMethodCall(
          MethodCall('sound', {'id': id, 'value': Uint8List(6400)}),
        ),
        (_) {},
      );
      await tester.pump();
    }

    String field() =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;

    reply = (_) => {'type': 'not_offered'};
    await open(tester, voice: true, offline: OfflineVoice.forTest());
    await tester.tap(find.text('Kiri'));
    await settle(tester);
    expect(find.text('Kiri is not on this phone yet.'), findsOneWidget);
    expect(mics, findsOneWidget, reason: 'the label only: nothing to tap yet');

    await tester.tap(find.text('Download 27 MB'));
    await tester.pump();
    await messenger.handlePlatformMessage(
      models.name,
      models.codec.encodeMethodCall(
        const MethodCall('progress', {'model': 'kiri', 'value': 0.42}),
      ),
      (_) {},
    );
    await tester.pump();
    expect(find.text('42%'), findsOneWidget);
    download.completeError(PlatformException(code: 'failed'));
    await settle(tester);
    expect(find.textContaining('The download stopped'), findsOneWidget);

    download = Completer()..complete(true);
    await tester.tap(find.text('Download 27 MB'));
    await settle(tester);
    expect(calls.last, 'load kiri');

    writing = Completer()..complete('ដារា ជំពាក់');
    await tester.tap(mics.last);
    await tester.pump();
    // Written while it is said, before stop.
    words = 'ដារា';
    await say();
    expect(find.text('ដារា'), findsOneWidget, reason: 'in the panel');
    expect(names, ['ដារា', _water.name], reason: 'what the shop has');
    expect(field(), isEmpty);
    words = 'ដារា ជំពា';
    await say();
    expect(find.text('ដារា ជំពា'), findsOneWidget);
    expect(field(), isEmpty);
    await tester.tap(find.byIcon(Icons.stop_rounded));
    await settle(tester);
    expect(calls.last, 'finish kiri');
    expect(field(), 'ដារា ជំពាក់');
    expect(asked, isEmpty, reason: 'never sent by itself');

    // Thrown away: the words before it stay.
    await tester.tap(mics.last);
    await tester.pump();
    words = 'អត់ទេ';
    await say();
    expect(find.text('អត់ទេ'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await settle(tester);
    expect(calls.last, 'forget kiri');
    expect(field(), 'ដារា ជំពាក់');

    writing = Completer();
    await tester.tap(mics.last);
    await tester.pump();
    await say();
    await tester.tap(find.byIcon(Icons.stop_rounded));
    await settle(tester);
    writing.completeError(PlatformException(code: 'failed'));
    await settle(tester);
    expect(find.textContaining('Try again.'), findsOneWidget);

    // The message lies over the button until it goes.
    await tester.pump(const Duration(seconds: 10));
    await settle(tester);
    await tester.tap(find.textContaining('Remove Kiri'));
    await settle(tester);
    await tester.tap(find.text('Delete'));
    await settle(tester);
    expect(calls.last, 'remove kiri');
    expect(find.text('Kiri is not on this phone yet.'), findsOneWidget);

    // The mic picked is kept while the app runs: back for other tests.
    await tester.tap(find.text('Google'));
    await tester.pump();
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('both models without internet always write digits', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    const mic = MethodChannel('jabhouy/voice');
    const models = MethodChannel('jabhouy/offline_voice');
    const heard = 'ពីរ មិន មួយ ពាន់ រៀល';
    final loaded = <Object?>[];
    var id = 0;
    bool listening(MethodCall call) {
      final args = call.arguments as Map<Object?, Object?>;
      expect(args['live'], isTrue);
      id = args['id']! as int;
      return true;
    }

    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(
        mic,
        (call) async => switch (call.method) {
          'start' => listening(call),
          _ => null,
        },
      )
      ..setMockMethodCallHandler(
        models,
        (call) async => switch (call.method) {
          'ready' => true,
          'load' => () {
            loaded.add((call.arguments as Map<Object?, Object?>)['model']);
            return true;
          }(),
          'hear' || 'finish' => heard,
          _ => null,
        },
      );
    addTearDown(() {
      messenger
        ..setMockMethodCallHandler(mic, null)
        ..setMockMethodCallHandler(models, null);
    });
    String field() =>
        tester.widget<TextField>(find.byType(TextField)).controller!.text;
    Future<void> dictate() async {
      await tester.tap(find.byIcon(Icons.mic_none_rounded).last);
      await tester.pump();
      await messenger.handlePlatformMessage(
        mic.name,
        mic.codec.encodeMethodCall(
          MethodCall('sound', {'id': id, 'value': Uint8List(6400)}),
        ),
        (_) {},
      );
      await tester.tap(find.byIcon(Icons.stop_rounded));
      await settle(tester);
    }

    reply = (_) => {'type': 'not_offered'};
    await open(tester, voice: true, offline: OfflineVoice.forTest());
    for (final model in ['Kiri', 'TinyASR']) {
      await tester.tap(find.text(model));
      await settle(tester);
      expect(find.byType(FilterChip), findsNothing);
      await tester.enterText(find.byType(TextField), '');
      await dictate();
      expect(field(), '21000 រៀល', reason: model);
    }
    expect(loaded, ['kiri', 'tiny']);

    // Kept while the app runs: Google again, for other tests.
    await tester.tap(find.text('Google'));
    await tester.pump();
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('long words go on to the next line of the field', (tester) async {
    reply = (_) => {'type': 'not_offered'};
    await open(tester);
    final one = tester.getSize(find.byType(TextField)).height;
    await tester.enterText(find.byType(TextField), 'ទឹកសុទ្ធ មួយកេស ' * 10);
    await tester.pump();
    expect(tester.getSize(find.byType(TextField)).height, greaterThan(one));
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await settle(tester);
    expect(asked, hasLength(1));
  });
}
