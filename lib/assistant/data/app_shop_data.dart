import 'package:jabhouy/credit/credit.dart';
import 'package:jabhouy_assistant/jabhouy_assistant.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_shop/jabhouy_shop.dart';

/// The Current Shop's items, customers and unpaid credits, read from
/// Drift through the same repositories the tabs use. Read-only.
class AppShopData implements AssistantShopData {
  AppShopData(this._credits, this._items, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final CreditRepository _credits;
  final ItemRepository _items;
  final DateTime Function() _clock;

  List<Item>? _itemCache;

  @override
  DateTime get today => _clock();

  Future<List<Item>> _allItems() async =>
      _itemCache ??= await _items.watchItems().first;

  @override
  Future<List<AssistantItem>> items() async => [
    for (final item in await _allItems())
      AssistantItem(
        id: item.id,
        name: item.name,
        nicknames: item.nicknames,
        prices: [
          for (final p in item.prices)
            AssistantPrice(
              unit: p.unit,
              packQty: p.packQty,
              currency: p.currency,
              selling: p.price,
              wholesale: p.wholesale,
              cost: p.cost,
            ),
        ],
      ),
  ];

  @override
  Future<List<AssistantCustomer>> customers() async => [
    for (final balance in await _credits.watchCustomers().first)
      AssistantCustomer(
        id: balance.customer.id,
        name: balance.customer.name,
        note: balance.customer.note,
      ),
  ];

  @override
  Future<List<AssistantCredit>> unpaidCredits() async {
    final itemOfPrice = {
      for (final item in await _allItems())
        for (final price in item.prices) price.id: item.id,
    };
    final credits = await _credits.watchCredits().first;
    return [
      for (final credit in credits)
        AssistantCredit(
          id: credit.id,
          customerId: credit.customerId,
          takenAt: credit.takenAt,
          amount: amountOf(credit),
          itemIds: [
            for (final line in credit.lines)
              if (itemOfPrice[line.priceId] case final String id) id,
          ],
        ),
    ]..sort((a, b) => a.takenAt.compareTo(b.takenAt));
  }
}

/// Owner and editor may propose changes; a viewer only looks things up.
bool canWriteFor(ShopScope scope) => scope.role != MemberRole.viewer;
