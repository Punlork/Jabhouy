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
      'which_credit' => ChooseCredit(
        NamedRef.fromJson(_map(j['customer'])),
        [
          for (final c in _maps(j['credits']))
            CreditRef(
              id: c['id'] as String,
              takenAt: DateTime.parse(c['takenAt'] as String),
              amount: _money(c['amount'], c['currency']),
              items: [
                for (final l in _maps(c['lines'])) '${l['name']} ×${l['qty']}',
              ],
            ),
        ],
        delete: j['operation'] == 'delete',
        change: _change(_map(j['fields'])['changes']),
      ),
      'new_customer' => const SayMore(SayMoreReason.newCustomer),
      'missing_item' => const SayMore(SayMoreReason.missingItem),
      'missing_customer' => const SayMore(SayMoreReason.missingCustomer),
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
    'chat' => ChatAnswer(ChatKind.values.byNameOr(j['kind'], ChatKind.help)),
    'has_credits' => HasCredits(NamedRef.fromJson(_map(j['customer']))),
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

/// Which credit was paid, is to be deleted ([delete]) or corrected
/// ([change]).
final class ChooseCredit extends AssistantAnswer {
  const ChooseCredit(
    this.customer,
    this.credits, {
    this.delete = false,
    this.change,
  });

  final NamedRef customer;
  final List<CreditRef> credits;
  final bool delete;
  final CreditChange? change;

  /// Only "paid" makes sense for all at once with one tap.
  bool get allowsAll => !delete && change == null;

  /// The [ProposedAction.key] of what a tap opens.
  String get key => pick([credits.first.id]).key;

  /// What a tap on these credits opens.
  ProposedAction pick(List<String> ids) => switch (change) {
    _ when delete => DeleteCreditsAction(customer, ids),
    final change? => EditCreditAction(customer, ids.single, change),
    null => MarkPaidAction(customer, ids),
  };
}

enum SayMoreReason {
  newCustomer,
  missingItem,
  missingCustomer,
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

enum ChatKind { greeting, thanks, bye, help }

/// Small talk; the app has the words.
final class ChatAnswer extends AssistantAnswer {
  const ChatAnswer(this.kind);

  final ChatKind kind;
}

/// A customer with credits cannot be deleted.
final class HasCredits extends AssistantAnswer {
  const HasCredits(this.customer);

  final NamedRef customer;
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

/// A change to open in the app's own form, or a delete to confirm. Nothing
/// has been done.
sealed class ProposedAction {
  const ProposedAction();

  factory ProposedAction.fromJson(Map<String, dynamic> j) {
    final f = _map(j['fields']);
    NamedRef ref(String key) => NamedRef.fromJson(_map(f[key]));
    List<String> credits() => [
      for (final c in _maps(f['credits'])) c['id'] as String,
    ];
    return switch ('${j['entity']}.${j['operation']}') {
      'credit.create' => AddCreditAction(
        customer: _ref(f['customer']),
        customerSaid: f['customerSaid'] as String,
        lines: [
          for (final l in _maps(f['lines']))
            (
              priceId: l['priceId'] as String?,
              name: l['name'] as String,
              unit: l['unit'] as String,
              qty: l['qty'] as int,
            ),
        ],
        amount: f['amount'] as int?,
        currency: _currency(f['currency']),
        dueDate: _day(f['dueDate']),
        note: f['note'] as String?,
      ),
      'credit.update' => switch (_change(f['changes'])) {
        final change? => EditCreditAction(
          ref('customer'),
          credits().single,
          change,
        ),
        null => MarkPaidAction(ref('customer'), credits()),
      },
      'credit.delete' => DeleteCreditsAction(ref('customer'), credits()),
      'note.create' => AddNoteAction(f['text'] as String, _ref(f['customer'])),
      'note.read' => _notes(NoteUse.read, f),
      'note.update' => _notes(NoteUse.edit, f),
      'note.delete' => _notes(NoteUse.delete, f),
      'item.create' => CreateItemAction(f['name'] as String, [
        for (final p in _maps(f['prices'])) PriceSet.fromJson(p),
      ]),
      'item.update' => UpdateItemAction(
        item: ref('item'),
        priceId: f['priceId'] as String?,
        after: f['after'] == null ? null : PriceSet.fromJson(_map(f['after'])),
        newName: f['newName'] as String?,
      ),
      'item.delete' => DeleteItemAction(ref('item')),
      'customer.create' => CreateCustomerAction(f['name'] as String),
      'customer.update' => RenameCustomerAction(
        ref('customer'),
        f['newName'] as String?,
      ),
      'customer.delete' => DeleteCustomerAction(ref('customer')),
      final other => throw FormatException('unknown action $other'),
    };
  }

  static FindNotesAction _notes(NoteUse use, Map<String, dynamic> f) =>
      FindNotesAction(
        use,
        find: f['find'] as String,
        customer: _ref(f['customer']),
        text: f['text'] as String?,
      );

  /// `entity.operation`, for the server's memory of the chat.
  String get key;

  /// Who or what it is about.
  String get about;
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

  @override
  String get key => 'credit.create';

  @override
  String get about => customer?.name ?? customerSaid;
}

final class MarkPaidAction extends ProposedAction {
  const MarkPaidAction(this.customer, this.creditIds);

  final NamedRef customer;
  final List<String> creditIds;

  @override
  String get key => 'credit.paid';

  @override
  String get about => customer.name;
}

final class AddNoteAction extends ProposedAction {
  const AddNoteAction(this.text, [this.customer]);

  final String text;
  final NamedRef? customer;

  @override
  String get key => 'note.create';

  @override
  String get about => customer?.name ?? '';
}

final class CreateItemAction extends ProposedAction {
  const CreateItemAction(this.name, this.prices);

  final String name;
  final List<PriceSet> prices;

  @override
  String get key => 'item.create';

  @override
  String get about => name;
}

final class CreateCustomerAction extends ProposedAction {
  const CreateCustomerAction(this.name);

  /// Empty when none was said.
  final String name;

  @override
  String get key => 'customer.create';

  @override
  String get about => name;
}

/// New prices, a new name, or both.
final class UpdateItemAction extends ProposedAction {
  const UpdateItemAction({
    required this.item,
    this.after,
    this.priceId,
    this.newName,
  });

  final NamedRef item;

  /// The price row to change; null adds a new unit.
  final String? priceId;

  /// Null leaves the prices as they are.
  final PriceSet? after;
  final String? newName;

  @override
  String get key => 'item.update';

  @override
  String get about => item.name;
}

final class DeleteItemAction extends ProposedAction {
  const DeleteItemAction(this.item);

  final NamedRef item;

  @override
  String get key => 'item.delete';

  @override
  String get about => item.name;
}

final class RenameCustomerAction extends ProposedAction {
  const RenameCustomerAction(this.customer, this.newName);

  final NamedRef customer;
  final String? newName;

  @override
  String get key => 'customer.update';

  @override
  String get about => customer.name;
}

final class DeleteCustomerAction extends ProposedAction {
  const DeleteCustomerAction(this.customer);

  final NamedRef customer;

  @override
  String get key => 'customer.delete';

  @override
  String get about => customer.name;
}

/// What to correct on a credit; null leaves it as it is.
typedef CreditChange = ({Money? amount, DateTime? dueDate, String? note});

final class EditCreditAction extends ProposedAction {
  const EditCreditAction(this.customer, this.creditId, this.change);

  final NamedRef customer;
  final String creditId;
  final CreditChange change;

  @override
  String get key => 'credit.update';

  @override
  String get about => customer.name;
}

final class DeleteCreditsAction extends ProposedAction {
  const DeleteCreditsAction(this.customer, this.creditIds);

  final NamedRef customer;
  final List<String> creditIds;

  @override
  String get key => 'credit.delete';

  @override
  String get about => customer.name;
}

enum NoteUse { read, edit, delete }

/// Notes are not sent to the server, so the phone finds them.
final class FindNotesAction extends ProposedAction {
  const FindNotesAction(this.use, {this.find = '', this.customer, this.text});

  final NoteUse use;

  /// Words of the note; empty when none were said.
  final String find;
  final NamedRef? customer;

  /// Its new words, when said.
  final String? text;

  @override
  String get key => switch (use) {
    NoteUse.read => 'note.read',
    NoteUse.edit => 'note.update',
    NoteUse.delete => 'note.delete',
  };

  @override
  String get about => customer?.name ?? find;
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

DateTime? _day(Object? v) => v == null ? null : DateTime.parse(v as String);

CreditChange? _change(Object? v) {
  if (v == null) return null;
  final j = _map(v);
  return (
    amount: _money(j['amount'], j['currency']),
    dueDate: _day(j['dueDate']),
    note: j['note'] as String?,
  );
}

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
