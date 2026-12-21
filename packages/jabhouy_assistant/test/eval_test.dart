import 'package:jabhouy_assistant/jabhouy_assistant.dart';
import 'package:test/test.dart';

/// Answers each case with exactly what its expectation names, written the
/// way a model would (names, not ids), so the grader must accept all 50.
class _AnswerKeyModel implements AssistantModel {
  _AnswerKeyModel(this.cases, this.shop);

  final List<EvalCase> cases;
  final FixtureShopData shop;

  @override
  Future<ModelReply> ask(AssistantPrompt prompt) async {
    final c = cases.firstWhere((c) => c.input == prompt.userText);
    final e = c.expected;
    if (e.tool == 'none') return const TextReply('Not offered.');
    final items = {for (final i in await shop.items()) i.id: i.name};
    final customers = {for (final c in await shop.customers()) c.id: '${c.name} ${c.note ?? ''}'.trim()};
    const hints = {'cr2': '', 'cr3': 'ស្រាបៀរ', 'cr5': '12000', 'all': 'all'};
    final args = <String, Object?>{
      for (final MapEntry(:key, :value) in e.args.entries)
        key: switch (key) {
          'item' => items[value] ?? 'ការ៉េម',
          'customer' => customers[value] ?? value,
          'which' => hints[value],
          'lines' => [
            for (final l in value! as List<Object?>)
              if (l case final Map<String, Object?> m) {...m, 'item': items[m['item']]},
          ],
          _ => value,
        },
    };
    return ToolCallReply(e.tool, args);
  }
}

void main() {
  final cases = loadEvalCases();
  final shop = FixtureShopData.fromJson();

  test('the set has 40 Khmer and 10 English commands', () {
    expect(cases, hasLength(50));
    expect(cases.where((c) => c.lang == 'km'), hasLength(40));
    expect({for (final c in cases) c.id}, hasLength(50));
  });

  test('the answer key scores 50 of 50', () async {
    final report = await runEval(_AnswerKeyModel(cases, shop), cases: cases, shop: shop);
    final failed = [for (final r in report.results) if (!r.passed) '${r.testCase.id}: ${r.why}'];
    expect(failed, isEmpty);
    expect(report.passesMark, isTrue);
  });

  test('a wrong tool or a wrong amount fails', () async {
    final km36 = cases.firstWhere((c) => c.id == 'km-36');
    final all = await gradeReply(km36, const ToolCallReply('mark_paid', {'customer': 'មីងហេង', 'which': 'all'}), shop);
    expect(all.passed, isFalse);

    final km01 = cases.firstWhere((c) => c.id == 'km-01');
    final selling = await gradeReply(
      km01,
      const ToolCallReply('item_price', {'item': 'Kulen', 'tier': 'selling', 'unit': 'case'}),
      shop,
    );
    expect(selling.passed, isFalse);
    final wholesale = await gradeReply(
      km01,
      const ToolCallReply('item_price', {'item': 'Kulen', 'tier': 'wholesale', 'unit': 'case'}),
      shop,
    );
    expect(wholesale.passed, isTrue);
  });

  test('a text answer passes only where no tool is expected', () async {
    final km39 = cases.firstWhere((c) => c.id == 'km-39');
    final km11 = cases.firstWhere((c) => c.id == 'km-11');
    expect((await gradeReply(km39, const TextReply('No.'), shop)).passed, isTrue);
    expect((await gradeReply(km11, const TextReply('No.'), shop)).passed, isFalse);
  });

  test('a model error fails that case and the run goes on', () async {
    final report = await runEval(_ThrowingModel(), cases: cases.take(3).toList(), shop: shop);
    expect(report.results, hasLength(3));
    expect(report.passedIn(null), 0);
  });
}

class _ThrowingModel implements AssistantModel {
  @override
  Future<ModelReply> ask(AssistantPrompt prompt) => throw const ModelException('offline');
}
