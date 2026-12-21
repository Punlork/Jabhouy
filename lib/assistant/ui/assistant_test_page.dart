import 'package:flutter/material.dart';
import 'package:jabhouy/assistant/data/on_device_model.dart';
import 'package:jabhouy_assistant/jabhouy_assistant.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

/// Development builds only: runs the 50-command test set through the
/// on-phone model against the made-up shop, and shows the score and time
/// per command. Nothing from the real shop is read or written.
class AssistantTestPage extends StatefulWidget {
  const AssistantTestPage({this.model, super.key});

  /// Defaults to the on-phone model.
  final AssistantModel? model;

  @override
  State<AssistantTestPage> createState() => _AssistantTestPageState();
}

class _AssistantTestPageState extends State<AssistantTestPage> {
  final _results = <EvalResult>[];
  final _cases = loadEvalCases();
  bool _running = false;

  Future<void> _run() async {
    setState(() {
      _running = true;
      _results.clear();
    });
    await runEval(
      widget.model ?? OnDeviceModel(),
      cases: _cases,
      onResult: (r) {
        if (mounted) setState(() => _results.add(r));
      },
    );
    if (mounted) setState(() => _running = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final report = EvalReport(_results);
    final ms = report.averageTime.inMilliseconds;
    return Scaffold(
      appBar: AppBar(title: Text(context.l10n.assistantTestTitle)),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSizes.screenPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'All ${report.passedIn(null)}/${_results.length} · '
                  'Khmer ${report.passedIn('km')}/${report.countIn('km')} · '
                  'English ${report.passedIn('en')}/${report.countIn('en')}',
                  key: const Key('assistant-test-score'),
                  style: AppTextTheme.title.copyWith(color: t.textPrimary),
                ),
                Text(
                  '${_results.length}/${_cases.length} run · average $ms ms'
                  '${!_running && _results.length == _cases.length ? ' · pass mark ${report.passesMark ? 'PASSED' : 'NOT PASSED'}' : ''}',
                  key: const Key('assistant-test-summary'),
                  style: AppTextTheme.caption.copyWith(color: t.textSecondary),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  key: const Key('assistant-test-run'),
                  onPressed: _running ? null : _run,
                  child: Text(
                    _running
                        ? '${_results.length}/${_cases.length}…'
                        : context.l10n.assistantTestRun,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              itemCount: _results.length,
              itemBuilder: (context, i) {
                final r = _results[i];
                return ListTile(
                  dense: true,
                  leading: Icon(
                    r.passed ? Icons.check_circle : Icons.cancel,
                    color: r.passed ? t.successText : t.dangerText,
                  ),
                  title: Text(
                    '${r.testCase.id}  ${r.testCase.input}',
                    style: AppTextTheme.body,
                  ),
                  subtitle: Text(
                    '${r.elapsed.inMilliseconds} ms · ${r.passed ? r.reply : r.why}',
                    style: AppTextTheme.caption,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
