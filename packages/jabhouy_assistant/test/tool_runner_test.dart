import 'package:jabhouy_assistant/jabhouy_assistant.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:test/test.dart';

void main() {
  final shop = FixtureShopData.fromJson();
  final owner = ToolRunner(shop, canWrite: true);
  final viewer = ToolRunner(shop, canWrite: false);

  test('a price comes from the price list, for the unit said', () async {
    final outcome = await owner.run(const ToolCallReply('item_price', {'item': 'ទឹកធំ', 'tier': 'wholesale', 'unit': 'កេះ'}));
    expect(outcome, isA<PriceOutcome>());
    final price = outcome as PriceOutcome;
    expect(price.item.id, 'i2');
    expect(price.tier, PriceTier.wholesale);
    expect(price.prices.single.wholesale, 18000);
  });

  test('an unknown item is not found, never guessed', () async {
    final outcome = await owner.run(const ToolCallReply('item_price', {'item': 'ការ៉េម'}));
    expect(outcome, isA<NotFoundOutcome>());
  });

  test('two customers with one name become a question', () async {
    final outcome = await owner.run(const ToolCallReply('customer_balance', {'customer': 'សុខ'}));
    expect(outcome, isA<AskUserOutcome>());
    expect((outcome as AskUserOutcome).choices.map((c) => c.id), unorderedEquals(['c1', 'c2']));
  });

  test("the customer's note picks one of the two", () async {
    final outcome = await owner.run(const ToolCallReply('customer_balance', {'customer': 'សុខហាងកាហ្វេ'}));
    expect((outcome as BalanceOutcome).customer.id, 'c1');
    expect(outcome.open.single.amount, const Money(40000, Currency.khr));
  });

  test('a balance lists every open credit', () async {
    final outcome = await owner.run(const ToolCallReply('customer_balance', {'customer': 'មីងហេង'}));
    expect((outcome as BalanceOutcome).open.map((c) => c.id), ['cr5', 'cr4']);
  });

  test('unpaid customers filter by age and by amount', () async {
    final old = await owner.run(const ToolCallReply('list_unpaid', {'older_than_days': 30}));
    expect((old as UnpaidOutcome).rows.map((r) => r.customer.id), unorderedEquals(['c4', 'c5']));
    final big = await owner.run(const ToolCallReply('list_unpaid', {'min_amount': 20000, 'currency': 'KHR'}));
    expect((big as UnpaidOutcome).rows.map((r) => r.customer.id), unorderedEquals(['c1', 'c3', 'c5']));
  });

  test('a write is only a proposal, and a viewer cannot make one', () async {
    const call = ToolCallReply('add_credit', {'customer': 'ដារា', 'amount': 5000, 'currency': 'KHR'});
    expect(await owner.run(call), isA<ProposalOutcome>());
    expect(await viewer.run(call), isA<InvalidOutcome>());
    expect(toolsFor(canWrite: false).map((t) => t.name), isNot(contains('add_credit')));
  });

  test('a new customer on a credit becomes a question', () async {
    final outcome = await owner.run(const ToolCallReply('add_credit', {'customer': 'វណ្ណា', 'amount': 30000}));
    expect((outcome as AskUserOutcome).reason, AskReason.newCustomer);
  });

  test('an unknown tool runs nothing', () async {
    expect(await owner.run(const ToolCallReply('delete_credit', {})), isA<InvalidOutcome>());
  });

  test('the prompt lists names and the tools for the role', () async {
    final prompt = await buildPrompt(shop, ' ដារាជំពាក់ប៉ុន្មាន? ', canWrite: false);
    expect(prompt.userText, 'ដារាជំពាក់ប៉ុន្មាន?');
    expect(prompt.system, contains('សុខ (ហាងកាហ្វេ)'));
    expect(prompt.system, contains('Today is 2026-12-21'));
    expect(prompt.tools.any((t) => t.kind == ToolKind.write), isFalse);
  });
}
