import 'package:jabhouy_assistant/src/shop_data.dart';
import 'package:jabhouy_core/jabhouy_core.dart';

/// Lower case, no spaces or zero-width spaces: Khmer speech engines put
/// either between words, and the seller's spacing is not meaning.
String normalizeName(String? text) =>
    (text ?? '').toLowerCase().replaceAll(RegExp(r'[\s\u200b\u200c\u200d]+'), '');

const _unitGroups = <String, List<String>>{
  'កេស': ['កេស', 'កេះ', 'case', 'cases', 'carton'],
  'ដប': ['ដប', 'bottle', 'bottles'],
  'គីឡូ': ['គីឡូ', 'kilo', 'kilos', 'kg', 'kilogram', 'kilograms'],
  'កំប៉ុង': ['កំប៉ុង', 'can', 'cans'],
  'កញ្ចប់': ['កញ្ចប់', 'pack', 'packs', 'packet', 'packets'],
  'ប្រអប់': ['ប្រអប់', 'box', 'boxes'],
  'គ្រាប់': ['គ្រាប់', 'egg', 'eggs', 'piece', 'pieces'],
};

/// One spelling per unit, so `case`, `កេះ` and `កេស` compare equal. The
/// shop's own spellings vary: the starter categories use both.
String canonicalUnit(String? unit) {
  final u = normalizeName(unit);
  for (final MapEntry(:key, :value) in _unitGroups.entries) {
    if (value.contains(u)) return key;
  }
  return u;
}

sealed class Match<T> {
  const Match();
}

final class OneMatch<T> extends Match<T> {
  const OneMatch(this.value);

  final T value;
}

final class ManyMatches<T> extends Match<T> {
  const ManyMatches(this.values);

  final List<T> values;
}

final class NoMatch<T> extends Match<T> {
  const NoMatch();
}

/// The item the seller named, by name or nickname. An exact name wins;
/// otherwise the longest name found inside what was said (or containing
/// it) wins, so `ទឹកសុទ្ធ Kulen` finds the water.
Match<AssistantItem> resolveItem(String? said, List<AssistantItem> items) {
  final q = normalizeName(said);
  if (q.isEmpty) return const NoMatch();
  final exact = [
    for (final item in items)
      if ([item.name, ...item.nicknames].any((n) => normalizeName(n) == q)) item,
  ];
  if (exact.length == 1) return OneMatch(exact.single);
  if (exact.length > 1) return ManyMatches(exact);

  AssistantItem? best;
  var bestLength = 0;
  for (final item in items) {
    for (final name in [item.name, ...item.nicknames]) {
      final n = normalizeName(name);
      if (n.isEmpty) continue;
      final hit = q.contains(n) || n.contains(q);
      final length = q.contains(n) ? n.length : q.length;
      if (hit && length > bestLength) {
        best = item;
        bestLength = length;
      }
    }
  }
  return best == null ? const NoMatch() : OneMatch(best);
}

/// The customer the seller named. Two with the same name are told apart
/// only by their note being said too (`សុខហាងកាហ្វេ`); otherwise the
/// seller is asked. Never guesses between them.
Match<AssistantCustomer> resolveCustomer(
  String? said,
  List<AssistantCustomer> customers,
) {
  final q = normalizeName(said);
  if (q.isEmpty) return const NoMatch();
  var hits = [
    for (final c in customers)
      if (normalizeName(c.name).isNotEmpty &&
          (q.contains(normalizeName(c.name)) || normalizeName(c.name).contains(q)))
        c,
  ];
  if (hits.length > 1) {
    final byNote = [
      for (final c in hits)
        if (c.note != null &&
            normalizeName(c.note).isNotEmpty &&
            q.contains(normalizeName(c.note)))
          c,
    ];
    if (byNote.isNotEmpty) hits = byNote;
  }
  if (hits.length > 1) {
    final exact = [for (final c in hits) if (normalizeName(c.name) == q) c];
    final names = {for (final c in hits) normalizeName(c.name)};
    // Two people named alike stay a question; one exact name among
    // longer ones (ដារា beside ដារាថ្មី) is that one.
    if (exact.length == 1 && names.length > 1) hits = exact;
  }
  return switch (hits.length) {
    0 => const NoMatch(),
    1 => OneMatch(hits.single),
    _ => ManyMatches(hits),
  };
}

const allWords = {'all', 'អស់', 'ទាំងអស់', 'everything'};

/// Which of [customerId]'s unpaid credits "which" means: every one, the
/// one with that amount, the one with that item, or the only one there is.
/// Null when it stays unclear.
List<AssistantCredit>? resolveCredits(
  String? which,
  String customerId,
  List<AssistantCredit> unpaid,
  List<AssistantItem> items,
) {
  final open = [for (final c in unpaid) if (c.customerId == customerId) c];
  final w = normalizeName(which);
  if (allWords.contains(w)) return open;
  if (w.isNotEmpty) {
    final digits = w.replaceAll(RegExp('[^0-9.]'), '');
    final number = double.tryParse(digits);
    if (number != null) {
      final byAmount = [
        for (final c in open)
          if (c.amount != null && majorUnits(c.amount!) == number) c,
      ];
      if (byAmount.length == 1) return byAmount;
    }
    if (resolveItem(w, items) case OneMatch(:final value)) {
      final byItem = [for (final c in open) if (c.itemIds.contains(value.id)) c];
      if (byItem.length == 1) return byItem;
    }
  }
  return open.length == 1 ? open : null;
}

/// 12000 riel stays 12000; 1350 cents is 13.5 dollars.
double majorUnits(Money money) => switch (money.currency) {
  Currency.khr => money.amount.toDouble(),
  Currency.usd => money.amount / 100,
};

Currency? parseCurrency(Object? value) => switch (normalizeName('$value')) {
  'khr' || 'riel' || 'រៀល' || '៛' => Currency.khr,
  'usd' || 'dollar' || 'dollars' || r'$' || 'ដុល្លារ' || 'ដុល្លា' => Currency.usd,
  _ => null,
};

double? parseNumber(Object? value) {
  if (value is num) return value.toDouble();
  if (value == null) return null;
  return double.tryParse('$value'.replaceAll(RegExp('[^0-9.]'), ''));
}
