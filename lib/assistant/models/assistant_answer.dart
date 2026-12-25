import 'package:jabhouy_core/jabhouy_core.dart';

/// What the assistant server answered. It holds the shop's own records,
/// matched and added up by the server's code; the app does the wording.
sealed class AssistantAnswer {
  const AssistantAnswer();

  /// Throws [FormatException] when the answer cannot be read.
  factory AssistantAnswer.fromJson(Map<String, dynamic> json) {
    try {
      return _read(json);
      // A wrong shape shows up as a failed cast; the caller handles one error.
      // ignore: avoid_catching_errors
    } on TypeError catch (e) {
      throw FormatException('assistant answer: $e');
    }
  }

  static AssistantAnswer _read(Map<String, dynamic> j) => switch (j['type']) {
    'price' => PriceAnswer(
      item: NamedRef.fromJson(_map(j['item'])),
      tier: AnswerTier.values.byNameOr(j['tier'], AnswerTier.selling),
      qty: (j['qty'] as num).toDouble(),
      unitFound: j['unitFound'] as bool,
      rows: [
        for (final r in _maps(j['rows']))
          PriceAnswerRow(
            unit: r['unit'] as String,
            packQty: r['packQty'] as int?,
            unitPrice: _money(r['unitPrice'], r['currency']),
            total: _money(r['total'], r['currency']),
          ),
      ],
    ),
    'balance' => BalanceAnswer(
      customer: NamedRef.fromJson(_map(j['customer'])),
      totals: _totals(j['totals']),
      withoutAmount: j['withoutAmount'] as int,
      oldest: _maps(j['credits']).isEmpty
          ? null
          : DateTime.parse(_maps(j['credits']).first['takenAt'] as String),
    ),
    'unpaid' => UnpaidAnswer(
      totals: _totals(j['totals']),
      rows: [
        for (final r in _maps(j['rows']))
          (
            customer: NamedRef.fromJson(_map(r['customer'])),
            totals: _totals(r['totals']),
          ),
      ],
    ),
    'ask' => switch (j['reason']) {
      'which_customer' => ChooseCustomer(
        j['said'] as String,
        _refs(j['customers']),
      ),
      'which_item' => ChooseItem(_refs(j['items'])),
      'which_unit' => ChooseUnit(NamedRef.fromJson(_map(j['item'])), [
        for (final u in j['units'] as List<dynamic>) u as String,
      ]),
      'which_credit' => ChooseCredit(NamedRef.fromJson(_map(j['customer'])), [
        for (final c in _maps(j['credits']))
          CreditRef(
            id: c['id'] as String,
            takenAt: DateTime.parse(c['takenAt'] as String),
            amount: _money(c['amount'], c['currency']),
            items: [
              for (final l in _maps(c['lines'])) '${l['name']} ×${l['qty']}',
            ],
          ),
      ]),
      'new_customer' => const SayMore(SayMoreReason.newCustomer),
      'missing_amount' => const SayMore(SayMoreReason.missingAmount),
      'missing_price' => const SayMore(SayMoreReason.missingPrice),
      'missing_note' => const SayMore(SayMoreReason.missingNote),
      _ => const SayMore(SayMoreReason.unclear),
    },
    'not_found' => NotFoundAnswer(
      said: j['said'] as String,
      isItem: j['kind'] == 'item',
    ),
    'proposal' => ProposalAnswer(ProposedAction.fromJson(_map(j['action']))),
    'other_shop' => const OtherShop(),
    'not_offered' => const NotOffered(),
    'not_allowed' => const NotAllowed(),
    // Also for an answer a newer server knows and this app does not.
    _ => const SayMore(SayMoreReason.unclear),
  };
}

enum AnswerTier { selling, wholesale, cost }

/// A record's id, its name, and what tells two alike apart.
class NamedRef {
  const NamedRef(this.id, this.name, [this.note]);

  factory NamedRef.fromJson(Map<String, dynamic> j) =>
      NamedRef(j['id'] as String, j['name'] as String, j['note'] as String?);

  final String id;
  final String name;
  final String? note;

  String get label => note == null ? name : '$name · $note';
}

class PriceAnswerRow {
  const PriceAnswerRow({
    required this.unit,
    this.packQty,
    this.unitPrice,
    this.total,
  });

  final String unit;
  final int? packQty;
  final Money? unitPrice;
  final Money? total;
}

final class PriceAnswer extends AssistantAnswer {
  const PriceAnswer({
    required this.item,
    required this.tier,
    required this.qty,
    required this.unitFound,
    required this.rows,
  });

  final NamedRef item;
  final AnswerTier tier;
  final double qty;

  /// False when the unit said has no price; [rows] are then the others.
  final bool unitFound;
  final List<PriceAnswerRow> rows;
}

final class BalanceAnswer extends AssistantAnswer {
  const BalanceAnswer({
    required this.customer,
    required this.totals,
    required this.withoutAmount,
    this.oldest,
  });

  final NamedRef customer;

  /// One per currency; never converted.
  final List<Money> totals;
  final int withoutAmount;
  final DateTime? oldest;
}

final class UnpaidAnswer extends AssistantAnswer {
  const UnpaidAnswer({required this.totals, required this.rows});

  final List<Money> totals;
  final List<({NamedRef customer, List<Money> totals})> rows;
}

final class ChooseCustomer extends AssistantAnswer {
  const ChooseCustomer(this.said, this.customers);

  final String said;
  final List<NamedRef> customers;
}

final class ChooseItem extends AssistantAnswer {
  const ChooseItem(this.items);

  final List<NamedRef> items;
}

final class ChooseUnit extends AssistantAnswer {
  const ChooseUnit(this.item, this.units);

  final NamedRef item;
  final List<String> units;
}

class CreditRef {
  const CreditRef({
    required this.id,
    required this.takenAt,
    this.amount,
    this.items = const [],
  });

  final String id;
  final DateTime takenAt;
  final Money? amount;
  final List<String> items;
}

final class ChooseCredit extends AssistantAnswer {
  const ChooseCredit(this.customer, this.credits);

  final NamedRef customer;
  final List<CreditRef> credits;
}

enum SayMoreReason {
  newCustomer,
  missingAmount,
  missingPrice,
  missingNote,
  unclear,
}

final class SayMore extends AssistantAnswer {
  const SayMore(this.reason);

  final SayMoreReason reason;
}

final class NotFoundAnswer extends AssistantAnswer {
  const NotFoundAnswer({required this.said, required this.isItem});

  final String said;
  final bool isItem;
}

/// Asked about another shop: refused, never answered from this one.
final class OtherShop extends AssistantAnswer {
  const OtherShop();
}

final class NotOffered extends AssistantAnswer {
  const NotOffered();
}

final class NotAllowed extends AssistantAnswer {
  const NotAllowed();
}

final class ProposalAnswer extends AssistantAnswer {
  const ProposalAnswer(this.action);

  final ProposedAction action;
}

/// A change to open in the app's own form. Nothing has been saved.
sealed class ProposedAction {
  const ProposedAction();

  factory ProposedAction.fromJson(Map<String, dynamic> j) =>
      switch (j['tool']) {
        'add_credit' => AddCreditAction(
          customer: _ref(j['customer']),
          customerSaid: j['customerSaid'] as String,
          lines: [
            for (final l in _maps(j['lines']))
              (
                priceId: l['priceId'] as String?,
                name: l['name'] as String,
                unit: l['unit'] as String,
                qty: l['qty'] as int,
              ),
          ],
          amount: j['amount'] as int?,
          currency: _currency(j['currency']),
          dueDate: j['dueDate'] == null
              ? null
              : DateTime.parse(j['dueDate'] as String),
          note: j['note'] as String?,
        ),
        'mark_paid' => MarkPaidAction(NamedRef.fromJson(_map(j['customer'])), [
          for (final c in _maps(j['credits'])) c['id'] as String,
        ]),
        'add_note' => AddNoteAction(j['text'] as String, _ref(j['customer'])),
        'create_item' => CreateItemAction(j['name'] as String, [
          for (final p in _maps(j['prices'])) PriceSet.fromJson(p),
        ]),
        'create_customer' => CreateCustomerAction(j['name'] as String),
        'update_item_price' => UpdatePriceAction(
          item: NamedRef.fromJson(_map(j['item'])),
          priceId: j['priceId'] as String?,
          after: PriceSet.fromJson(_map(j['after'])),
        ),
        final other => throw FormatException('unknown action $other'),
      };
}

typedef ProposedLine = ({String? priceId, String name, String unit, int qty});

final class AddCreditAction extends ProposedAction {
  const AddCreditAction({
    required this.customerSaid,
    required this.currency,
    this.customer,
    this.lines = const [],
    this.amount,
    this.dueDate,
    this.note,
  });

  /// Null when nobody by that name is known; [customerSaid] is the name.
  final NamedRef? customer;
  final String customerSaid;

  /// A line without a priceId could not be matched to one price.
  final List<ProposedLine> lines;
  final int? amount;
  final Currency currency;
  final DateTime? dueDate;
  final String? note;
}

final class MarkPaidAction extends ProposedAction {
  const MarkPaidAction(this.customer, this.creditIds);

  final NamedRef customer;
  final List<String> creditIds;
}

final class AddNoteAction extends ProposedAction {
  const AddNoteAction(this.text, [this.customer]);

  final String text;
  final NamedRef? customer;
}

final class CreateItemAction extends ProposedAction {
  const CreateItemAction(this.name, this.prices);

  final String name;
  final List<PriceSet> prices;
}

final class CreateCustomerAction extends ProposedAction {
  const CreateCustomerAction(this.name);

  /// Empty when none was said.
  final String name;
}

final class UpdatePriceAction extends ProposedAction {
  const UpdatePriceAction({
    required this.item,
    required this.after,
    this.priceId,
  });

  final NamedRef item;

  /// The price row to change; null adds a new unit.
  final String? priceId;
  final PriceSet after;
}

/// One unit's prices, in whole riel or cents.
class PriceSet {
  const PriceSet({
    required this.unit,
    required this.currency,
    this.packQty,
    this.selling,
    this.wholesale,
    this.cost,
  });

  factory PriceSet.fromJson(Map<String, dynamic> j) => PriceSet(
    unit: j['unit'] as String,
    packQty: j['packQty'] as int?,
    currency: _currency(j['currency']),
    selling: j['selling'] as int?,
    wholesale: j['wholesale'] as int?,
    cost: j['cost'] as int?,
  );

  final String unit;
  final int? packQty;
  final Currency currency;
  final int? selling;
  final int? wholesale;
  final int? cost;
}

Map<String, dynamic> _map(Object? v) => v! as Map<String, dynamic>;

List<Map<String, dynamic>> _maps(Object? v) => [
  for (final e in v! as List<dynamic>) e as Map<String, dynamic>,
];

NamedRef? _ref(Object? v) => v == null ? null : NamedRef.fromJson(_map(v));

List<NamedRef> _refs(Object? v) => [
  for (final j in _maps(v)) NamedRef.fromJson(j),
];

Currency _currency(Object? v) => switch (v) {
  'KHR' => Currency.khr,
  'USD' => Currency.usd,
  _ => throw FormatException('unknown currency $v'),
};

Money? _money(Object? amount, Object? currency) =>
    amount == null ? null : Money(amount as int, _currency(currency));

List<Money> _totals(Object? v) => [
  for (final t in _maps(v)) _money(t['amount'], t['currency'])!,
];

extension<T extends Enum> on List<T> {
  T byNameOr(Object? name, T other) => asNameMap()[name] ?? other;
}
