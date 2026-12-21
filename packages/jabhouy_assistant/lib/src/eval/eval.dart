import 'dart:convert';

import 'package:jabhouy_assistant/src/eval/eval_data.dart';
import 'package:jabhouy_assistant/src/model.dart';
import 'package:jabhouy_assistant/src/prompt.dart';
import 'package:jabhouy_assistant/src/resolve.dart';
import 'package:jabhouy_assistant/src/shop_data.dart';
import 'package:jabhouy_core/jabhouy_core.dart';

/// One command of the test set and the call it should produce.
class EvalCase {
  const EvalCase({
    required this.id,
    required this.lang,
    required this.category,
    required this.input,
    required this.expected,
    this.acceptAlso = const [],
    this.check,
  });

  factory EvalCase.fromJson(Map<String, Object?> json) => EvalCase(
    id: json['id']! as String,
    lang: json['lang']! as String,
    category: json['category']! as String,
    input: json['input']! as String,
    expected: _expectation(json['expect']! as Map<String, Object?>),
    acceptAlso: [
      for (final e in (json['accept_also'] as List<Object?>?) ?? const <Object?>[])
        _expectation(e! as Map<String, Object?>),
    ],
    check: json['check'] as String?,
  );

  final String id;
  final String lang;
  final String category;
  final String input;
  final Expectation expected;
  final List<Expectation> acceptAlso;
  final String? check;
}

/// A tool name (`none` for no call) and the arguments that must match,
/// with ids standing for items, customers and credits.
class Expectation {
  const Expectation(this.tool, [this.args = const {}]);

  final String tool;
  final Map<String, Object?> args;
}

Expectation _expectation(Map<String, Object?> json) => Expectation(
  json['tool']! as String,
  (json['args'] as Map<String, Object?>?) ?? const {},
);

List<EvalCase> loadEvalCases([String jsonl = evalCasesJsonl]) => [
  for (final line in const LineSplitter().convert(jsonl))
    if (line.trim().isNotEmpty) EvalCase.fromJson(jsonDecode(line) as Map<String, Object?>),
];

/// The made-up shop from `fixtures.json`, read through the same interface
/// the app's real data uses.
class FixtureShopData implements AssistantShopData {
  FixtureShopData._(this.today, this._items, this._customers, this._unpaid);

  factory FixtureShopData.fromJson([String json = evalFixturesJson]) {
    final d = jsonDecode(json) as Map<String, Object?>;
    Currency currency(Object? c) => c == 'USD' ? Currency.usd : Currency.khr;
    int? minor(Object? value, Currency c) =>
        value == null ? null : (c == Currency.usd ? ((value as num) * 100).round() : (value as num).round());
    final items = [
      for (final raw in d['items']! as List<Object?>)
        if (raw case final Map<String, Object?> i)
          AssistantItem(
            id: i['id']! as String,
            name: i['name']! as String,
            nicknames: [for (final n in i['nicknames']! as List<Object?>) n! as String],
            prices: [
              for (final raw in i['prices']! as List<Object?>)
                if (raw case final Map<String, Object?> p)
                  AssistantPrice(
                    unit: p['unit']! as String,
                    packQty: (p['count'] as num?)?.toInt(),
                    currency: currency(p['currency']),
                    selling: minor(p['selling'], currency(p['currency'])),
                    wholesale: minor(p['wholesale'], currency(p['currency'])),
                    cost: minor(p['cost'], currency(p['currency'])),
                  ),
            ],
          ),
    ];
    final customers = [
      for (final raw in d['customers']! as List<Object?>)
        if (raw case final Map<String, Object?> c)
          AssistantCustomer(id: c['id']! as String, name: c['name']! as String, note: c['note'] as String?),
    ];
    final unpaid = [
      for (final raw in d['credits']! as List<Object?>)
        if (raw case final Map<String, Object?> c when c['status'] == 'unpaid')
          AssistantCredit(
            id: c['id']! as String,
            customerId: c['customer']! as String,
            takenAt: DateTime.parse(c['taken']! as String),
            amount: Money(minor(c['amount'], currency(c['currency']))!, currency(c['currency'])),
            itemIds: [
              for (final raw in c['lines']! as List<Object?>)
                if (raw case final Map<String, Object?> l) l['item']! as String,
            ],
          ),
    ]..sort((a, b) => a.takenAt.compareTo(b.takenAt));
    return FixtureShopData._(DateTime.parse(d['today']! as String), items, customers, unpaid);
  }

  @override
  final DateTime today;
  final List<AssistantItem> _items;
  final List<AssistantCustomer> _customers;
  final List<AssistantCredit> _unpaid;

  @override
  Future<List<AssistantItem>> items() async => _items;

  @override
  Future<List<AssistantCustomer>> customers() async => _customers;

  @override
  Future<List<AssistantCredit>> unpaidCredits() async => _unpaid;
}

class EvalResult {
  const EvalResult({
    required this.testCase,
    required this.passed,
    required this.why,
    required this.reply,
    this.elapsed = Duration.zero,
    this.checkByEye = false,
  });

  final EvalCase testCase;
  final bool passed;
  final String why;
  final ModelReply? reply;
  final Duration elapsed;

  /// A note's text passed on the tool and customer; its wording needs a
  /// person to read it.
  final bool checkByEye;
}

/// Grades the model's first reply as `README.md` in the test set says:
/// same tool, and the arguments resolve to the same items, customers,
/// credits, numbers and units through the app's own matching.
Future<EvalResult> gradeReply(
  EvalCase testCase,
  ModelReply reply,
  FixtureShopData shop, {
  Duration elapsed = Duration.zero,
}) async {
  final (tool, args) = switch (reply) {
    ToolCallReply(:final name, :final args) => (name, args),
    TextReply() => ('none', const <String, Object?>{}),
  };
  var why = 'wrong tool: expected ${testCase.expected.tool}, got $tool';
  for (final exp in [testCase.expected, ...testCase.acceptAlso]) {
    if (exp.tool != tool) continue;
    if (tool == 'none') {
      return EvalResult(testCase: testCase, passed: true, why: 'ok', reply: reply, elapsed: elapsed);
    }
    final want = _expectedValues(exp.args);
    final have = await _resolved(tool, args, shop);
    if (want['customer'] case final String c when c.startsWith('new:')) {
      want['customer'] = 'new';
      if (have['customer'] case final String h when h.startsWith('new:')) have['customer'] = 'new';
    }
    final bad = [
      for (final MapEntry(:key, :value) in want.entries)
        if (key != 'text' && '${have[key]}' != '$value') '$key: want $value, got ${have[key]}',
    ];
    if (bad.isEmpty) {
      return EvalResult(
        testCase: testCase,
        passed: true,
        why: 'ok',
        reply: reply,
        elapsed: elapsed,
        checkByEye: tool == 'add_note',
      );
    }
    why = 'arguments differ: ${bad.join('; ')}';
  }
  return EvalResult(testCase: testCase, passed: false, why: why, reply: reply, elapsed: elapsed);
}

Map<String, Object?> _expectedValues(Map<String, Object?> args) => {
  for (final MapEntry(:key, :value) in args.entries)
    key: switch (key) {
      'lines' => _lineKeys([
        for (final raw in value! as List<Object?>)
          if (raw case final Map<String, Object?> l)
            (l['item'] as String?, parseNumber(l['qty']), canonicalUnit(l['unit'] as String?)),
      ]),
      'amount' || 'min_amount' => parseNumber(value),
      'unit' => canonicalUnit(value as String?),
      _ => value,
    },
};

Future<Map<String, Object?>> _resolved(String tool, Map<String, Object?> args, FixtureShopData shop) async {
  final items = await shop.items();
  final customers = await shop.customers();
  String itemId(Object? said) => switch (resolveItem(said?.toString(), items)) {
    OneMatch(:final value) => value.id,
    ManyMatches(:final values) => values.first.id,
    NoMatch() => 'none',
  };
  final out = <String, Object?>{};
  if (args.containsKey('item')) out['item'] = itemId(args['item']);
  if (tool == 'item_price') out['tier'] = '${args['tier'] ?? 'selling'}'.toLowerCase();
  if (args['unit'] case final Object unit when '$unit'.trim().isNotEmpty) out['unit'] = canonicalUnit('$unit');
  if (args.containsKey('customer')) {
    out['customer'] = switch (resolveCustomer(args['customer']?.toString(), customers)) {
      OneMatch(:final value) => value.id,
      ManyMatches() => 'ambiguous',
      NoMatch() => 'new:${args['customer']}',
    };
  }
  if (args['lines'] case final List<Object?> lines) {
    out['lines'] = _lineKeys([
      for (final raw in lines)
        if (raw case final Map<String, Object?> l)
          (itemId(l['item']), parseNumber(l['qty']), canonicalUnit(l['unit']?.toString())),
    ]);
  }
  for (final key in ['amount', 'min_amount']) {
    if (args[key] != null) out[key] = parseNumber(args[key]);
  }
  if (args['currency'] != null) {
    out['currency'] = switch (parseCurrency(args['currency'])) {
      Currency.khr => 'KHR',
      Currency.usd => 'USD',
      null => '${args['currency']}',
    };
  }
  if (args['older_than_days'] != null) out['older_than_days'] = parseNumber(args['older_than_days'])?.toInt();
  if (args['due_date'] != null) out['due_date'] = '${args['due_date']}';
  if (tool == 'mark_paid') {
    final customerId = out['customer'];
    final which = args['which']?.toString();
    out['which'] = allWords.contains(normalizeName(which))
        ? 'all'
        : switch (customerId is String ? resolveCredits(which, customerId, await shop.unpaidCredits(), items) : null) {
            [final one] => one.id,
            _ => 'unclear',
          };
  }
  if (args['reason'] != null) out['reason'] = '${args['reason']}'.toLowerCase();
  if (args['text'] != null) out['text'] = args['text'];
  return out;
}

String _lineKeys(List<(String?, double?, String)> lines) =>
    ([for (final (item, qty, unit) in lines) '$item×$qty $unit']..sort()).join(', ');

/// How a model did on the whole set.
class EvalReport {
  const EvalReport(this.results);

  final List<EvalResult> results;

  int passedIn(String? lang) =>
      results.where((r) => r.passed && (lang == null || r.testCase.lang == lang)).length;

  int countIn(String? lang) => results.where((r) => lang == null || r.testCase.lang == lang).length;

  /// 45 of 50 overall and 36 of 40 in Khmer, scaled when only part ran.
  bool get passesMark {
    final all = countIn(null);
    final km = countIn('km');
    if (all == 0) return false;
    return passedIn(null) >= (all * 0.9).ceil() && (km == 0 || passedIn('km') >= (km * 0.9).ceil());
  }

  Duration get averageTime => results.isEmpty
      ? Duration.zero
      : Duration(microseconds: results.fold<int>(0, (s, r) => s + r.elapsed.inMicroseconds) ~/ results.length);
}

/// Runs [cases] through [model] against the made-up shop, one turn each,
/// with the same prompt the app uses for an owner. A case whose call
/// throws counts as failed and the run goes on.
Future<EvalReport> runEval(
  AssistantModel model, {
  List<EvalCase>? cases,
  FixtureShopData? shop,
  void Function(EvalResult result)? onResult,
}) async {
  final data = shop ?? FixtureShopData.fromJson();
  final results = <EvalResult>[];
  for (final c in cases ?? loadEvalCases()) {
    final watch = Stopwatch()..start();
    EvalResult result;
    try {
      final prompt = await buildPrompt(data, c.input, canWrite: true);
      final reply = await model.ask(prompt);
      result = await gradeReply(c, reply, data, elapsed: watch.elapsed);
    } on Exception catch (e) {
      result = EvalResult(testCase: c, passed: false, why: 'error: $e', reply: null, elapsed: watch.elapsed);
    }
    results.add(result);
    onResult?.call(result);
  }
  return EvalReport(results);
}
