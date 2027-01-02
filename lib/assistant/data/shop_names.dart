import 'package:jabhouy/credit/credit.dart';
import 'package:jabhouy_shop/jabhouy_shop.dart';

/// What the seller will most likely name: who owes, items opened lately,
/// then everyone and everything else.
Future<List<String>> shopNames(
  CreditRepository credits,
  ItemRepository itemsOfShop,
) async {
  final customers = await credits.watchCustomers().first;
  final recent = await itemsOfShop.watchRecentItems().first;
  final items = await itemsOfShop.watchItems().first;
  bool owes(CustomerBalance b) => b.owed != null || b.unknownCount > 0;
  return [
    for (final b in customers)
      if (owes(b)) b.customer.name,
    for (final item in recent) item.name,
    for (final b in customers)
      if (!owes(b)) b.customer.name,
    for (final item in items) item.name,
  ];
}
