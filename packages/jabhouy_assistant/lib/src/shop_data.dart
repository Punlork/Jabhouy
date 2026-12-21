import 'package:jabhouy_core/jabhouy_core.dart';

/// One price row of an item, amounts in whole riel or cents.
class AssistantPrice {
  const AssistantPrice({
    required this.unit,
    required this.currency,
    this.packQty,
    this.selling,
    this.wholesale,
    this.cost,
  });

  final String unit;
  final int? packQty;
  final Currency currency;
  final int? selling;
  final int? wholesale;
  final int? cost;
}

class AssistantItem {
  const AssistantItem({
    required this.id,
    required this.name,
    this.nicknames = const [],
    this.prices = const [],
  });

  final String id;
  final String name;
  final List<String> nicknames;
  final List<AssistantPrice> prices;
}

class AssistantCustomer {
  const AssistantCustomer({required this.id, required this.name, this.note});

  final String id;
  final String name;

  /// What tells two customers of the same name apart (ហាងកាហ្វេ).
  final String? note;
}

/// An unpaid credit; [amount] is null when the seller has not set one.
class AssistantCredit {
  const AssistantCredit({
    required this.id,
    required this.customerId,
    required this.takenAt,
    this.amount,
    this.itemIds = const [],
  });

  final String id;
  final String customerId;
  final DateTime takenAt;
  final Money? amount;

  /// Items on its lines, so "the beer one" can pick it.
  final List<String> itemIds;
}

/// What the tools may read. The app fills it from its repositories; the
/// test set fills it from made-up fixtures. Read-only on purpose: writes
/// go through the app's own repositories after the seller confirms.
abstract interface class AssistantShopData {
  DateTime get today;

  Future<List<AssistantItem>> items();

  Future<List<AssistantCustomer>> customers();

  /// Unpaid credits only, oldest first.
  Future<List<AssistantCredit>> unpaidCredits();
}
