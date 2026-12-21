import 'package:jabhouy_assistant/src/model.dart';
import 'package:jabhouy_assistant/src/resolve.dart';
import 'package:jabhouy_assistant/src/shop_data.dart';
import 'package:jabhouy_assistant/src/tools.dart';
import 'package:jabhouy_core/jabhouy_core.dart';

enum PriceTier { selling, wholesale, cost }

enum AskReason { twoMatch, newCustomer, missingAmount, other }

/// What the app shows for one reply. Built in code from the shop's own
/// data, so prices, totals and names never come from the model.
sealed class AssistantOutcome {
  const AssistantOutcome();
}

final class PriceOutcome extends AssistantOutcome {
  const PriceOutcome(this.item, this.tier, this.prices);

  final AssistantItem item;
  final PriceTier tier;

  /// The rows for the unit said, or every row when none was said or none
  /// matched.
  final List<AssistantPrice> prices;
}

final class BalanceOutcome extends AssistantOutcome {
  const BalanceOutcome(this.customer, this.open);

  final AssistantCustomer customer;

  /// Unpaid credits, oldest first; empty when they owe nothing.
  final List<AssistantCredit> open;
}

class UnpaidRow {
  const UnpaidRow(this.customer, this.open);

  final AssistantCustomer customer;
  final List<AssistantCredit> open;
}

final class UnpaidOutcome extends AssistantOutcome {
  const UnpaidOutcome(this.rows);

  final List<UnpaidRow> rows;
}

/// The seller has to choose, e.g. between two customers named alike.
final class AskUserOutcome extends AssistantOutcome {
  const AskUserOutcome(this.reason, {this.choices = const [], this.said});

  final AskReason reason;
  final List<AssistantCustomer> choices;
  final String? said;
}

enum NotFoundKind { item, customer }

final class NotFoundOutcome extends AssistantOutcome {
  const NotFoundOutcome(this.kind, this.said);

  final NotFoundKind kind;
  final String said;
}

/// A write the model proposed. Nothing is saved: the app shows it for the
/// seller to confirm (version 2) or opens the normal form.
final class ProposalOutcome extends AssistantOutcome {
  const ProposalOutcome(this.tool, this.args, {this.customer});

  final String tool;
  final Map<String, Object?> args;
  final AssistantCustomer? customer;
}

/// The model answered in words (e.g. that deleting is not offered).
final class TextOutcome extends AssistantOutcome {
  const TextOutcome(this.text);

  final String text;
}

/// The reply could not be used: unknown tool, wrong arguments, or a write
/// for a member who may not write.
final class InvalidOutcome extends AssistantOutcome {
  const InvalidOutcome(this.reason);

  final String reason;
}

/// Turns the model's one tool call into an [AssistantOutcome]. Read tools
/// run against [AssistantShopData]; write tools only become proposals.
class ToolRunner {
  const ToolRunner(this._data, {required this.canWrite});

  final AssistantShopData _data;
  final bool canWrite;

  Future<AssistantOutcome> run(ModelReply reply) async {
    switch (reply) {
      case TextReply(:final text):
        return TextOutcome(text);
      case ToolCallReply(:final name, :final args):
        final tool = toolNamed(name);
        if (tool == null) return InvalidOutcome('unknown tool $name');
        if (tool.kind == ToolKind.write && !canWrite) {
          return InvalidOutcome('$name needs an owner or editor');
        }
        return switch (name) {
          ToolNames.itemPrice => _price(args),
          ToolNames.customerBalance => _balance(args),
          ToolNames.listUnpaid => _unpaid(args),
          ToolNames.askUser => _ask(args),
          _ => _proposal(name, args),
        };
    }
  }

  Future<AssistantOutcome> _price(Map<String, Object?> args) async {
    final said = _string(args['item']);
    if (said == null) return const InvalidOutcome('item_price needs item');
    final items = await _data.items();
    final item = switch (resolveItem(said, items)) {
      OneMatch(:final value) => value,
      ManyMatches(:final values) => values.first,
      NoMatch() => null,
    };
    if (item == null) return NotFoundOutcome(NotFoundKind.item, said);
    final tier = PriceTier.values.asNameMap()[_string(args['tier']) ?? 'selling'] ?? PriceTier.selling;
    final unit = _string(args['unit']);
    final forUnit = unit == null
        ? <AssistantPrice>[]
        : [for (final p in item.prices) if (canonicalUnit(p.unit) == canonicalUnit(unit)) p];
    return PriceOutcome(item, tier, forUnit.isEmpty ? item.prices : forUnit);
  }

  Future<AssistantOutcome> _balance(Map<String, Object?> args) async {
    final said = _string(args['customer']);
    if (said == null) return const InvalidOutcome('customer_balance needs customer');
    switch (resolveCustomer(said, await _data.customers())) {
      case NoMatch():
        return NotFoundOutcome(NotFoundKind.customer, said);
      case ManyMatches(:final values):
        return AskUserOutcome(AskReason.twoMatch, choices: values, said: said);
      case OneMatch(:final value):
        final open = [
          for (final c in await _data.unpaidCredits())
            if (c.customerId == value.id) c,
        ];
        return BalanceOutcome(value, open);
    }
  }

  Future<AssistantOutcome> _unpaid(Map<String, Object?> args) async {
    final customers = {for (final c in await _data.customers()) c.id: c};
    final byCustomer = <String, List<AssistantCredit>>{};
    for (final credit in await _data.unpaidCredits()) {
      byCustomer.putIfAbsent(credit.customerId, () => []).add(credit);
    }
    final olderThan = parseNumber(args['older_than_days'])?.toInt();
    final minAmount = parseNumber(args['min_amount']);
    final currency = parseCurrency(args['currency']) ?? Currency.khr;
    final cutoff = olderThan == null ? null : _data.today.subtract(Duration(days: olderThan));
    final rows = <UnpaidRow>[];
    for (final MapEntry(key: id, value: open) in byCustomer.entries) {
      final customer = customers[id];
      if (customer == null) continue;
      if (cutoff != null && !open.any((c) => c.takenAt.isBefore(cutoff))) continue;
      if (minAmount != null) {
        final total = open
            .where((c) => c.amount?.currency == currency)
            .fold<double>(0, (sum, c) => sum + majorUnits(c.amount!));
        if (total <= minAmount) continue;
      }
      rows.add(UnpaidRow(customer, open));
    }
    return UnpaidOutcome(rows);
  }

  Future<AssistantOutcome> _ask(Map<String, Object?> args) async {
    final reason = switch (_string(args['reason'])) {
      'two_match' => AskReason.twoMatch,
      'new_customer' => AskReason.newCustomer,
      'missing_amount' => AskReason.missingAmount,
      _ => AskReason.other,
    };
    return AskUserOutcome(reason);
  }

  Future<AssistantOutcome> _proposal(String name, Map<String, Object?> args) async {
    final said = _string(args['customer']);
    if (said == null) return ProposalOutcome(name, args);
    return switch (resolveCustomer(said, await _data.customers())) {
      OneMatch(:final value) => ProposalOutcome(name, args, customer: value),
      ManyMatches(:final values) => AskUserOutcome(AskReason.twoMatch, choices: values, said: said),
      NoMatch() => name == ToolNames.addCredit
          ? AskUserOutcome(AskReason.newCustomer, said: said)
          : NotFoundOutcome(NotFoundKind.customer, said),
    };
  }
}

String? _string(Object? value) {
  final s = value?.toString().trim();
  return s == null || s.isEmpty ? null : s;
}
