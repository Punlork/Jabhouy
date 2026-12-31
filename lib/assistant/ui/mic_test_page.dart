import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:jabhouy/assistant/data/mic_test.dart';
import 'package:jabhouy/assistant/data/offline_voice.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Says line after line into the real mic and scores what the
/// model writes. A tool for the dev app, so in plain English.
class MicTestPage extends StatefulWidget {
  const MicTestPage({
    required this.offline,
    required this.model,
    this.rounds,
    super.key,
  });

  final OfflineVoice offline;

  /// The one to begin with.
  final OfflineModel model;

  /// For tests; else the ones kept while the app runs.
  final Map<OfflineModel, MicTestRound>? rounds;

  @override
  State<MicTestPage> createState() => _MicTestPageState();
}

class _MicTestPageState extends State<MicTestPage> {
  static final _kept = <OfflineModel, MicTestRound>{};

  late OfflineModel _model = widget.model;
  late final _rounds = widget.rounds ?? _kept;
  MicTestRound get _round => _rounds[_model] ??= MicTestRound();
  late final _mic = WatchedSpeechService(
    hear: (sound, {required first}) =>
        widget.offline.hear(_model, sound, first: first),
    finish: () => widget.offline.finish(_model),
    forget: () => widget.offline.forget(_model),
  );
  final _text = TextEditingController();
  bool _fast = false;
  bool _withSound = false;
  bool _sharing = false;

  /// How many recordings the other model has written down; null when it is
  /// not at it.
  int? _again;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _said(Duration _) {
    final tried = _mic.take();
    if (!mounted || tried == null || _round.at >= MicTestLine.all.length) {
      return;
    }
    setState(() {
      _round.results.add(
        MicTestResult(_round.at, tried, _text.text, fast: _fast),
      );
      _round.at = _next(_round.at);
      _text.clear();
    });
  }

  /// The next line not said yet; after a line said again, back to where the
  /// round was.
  int _next(int from) {
    final count = MicTestLine.all.length;
    for (var i = from + 1; i < count; i++) {
      if (_round.latest(i) == null) return i;
    }
    return count;
  }

  void _goTo(int line) => setState(() {
    _round.at = line;
    _text.clear();
  });

  void _startOver() => setState(() {
    _rounds[_model] = MicTestRound();
    _text.clear();
  });

  void _pick(OfflineModel model) {
    setState(() => _model = model);
    _text.clear();
    unawaited(widget.offline.pick(model));
  }

  /// Said once, written by both: [other] gets the recordings of this round,
  /// in the same pieces as from the mic, and its own round of them.
  Future<void> _tryOther(OfflineModel other) async {
    final said = [..._round.results];
    final round = MicTestRound();
    setState(() => _again = 0);
    try {
      for (final result in said) {
        final sound = result.tried.sound;
        final tried = MicTry.again(sound);
        if (sound.isNotEmpty) {
          for (var at = 0; at < sound.length; at += _piece) {
            await widget.offline.hear(
              other,
              Uint8List.sublistView(
                sound,
                at,
                math.min(at + _piece, sound.length),
              ),
              first: at == 0,
            );
          }
          tried.raw = await widget.offline.finish(other);
        }
        round.results.add(
          MicTestResult(
            result.line,
            tried,
            writeHeardNumbers(tried.raw),
            fast: result.fast,
          ),
        );
        if (!mounted) return;
        setState(() => _again = round.results.length);
      }
      round.at = _round.at;
      _rounds[other] = round;
      if (mounted) setState(() => _model = other);
    } on Exception catch (e) {
      if (mounted) showErrorSnackBar(context, '${other.label} stopped: $e');
    } finally {
      if (mounted) setState(() => _again = null);
    }
  }

  /// 0.2 s.
  static const _piece = 6400;

  Future<void> _share() async {
    setState(() => _sharing = true);
    try {
      if (!_withSound) {
        await SharePlus.instance.share(
          ShareParams(text: _round.report(model: _model.label)),
        );
        return;
      }
      final folder = await getTemporaryDirectory();
      final file = File('${folder.path}/jabhouy-mic-test-${_model.name}.zip');
      await file.writeAsBytes(_round.zip(model: _model.label));
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path, mimeType: 'application/zip')]),
      );
    } on Exception catch (e) {
      if (mounted) showErrorSnackBar(context, 'Not shared: $e');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final said = _round.results.reversed.toList();
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        centerTitle: false,
        title: const Text('Mic test'),
        actions: [
          TextButton(
            onPressed: said.isEmpty || _again != null ? null : _startOver,
            child: const Text('Start over'),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ContentWidth.form(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              if (_ready.length > 1)
                Wrap(
                  spacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final model in _ready)
                      ChoiceChip(
                        label: Text(model.label, style: AppTextTheme.label),
                        selected: _model == model,
                        onSelected: _again != null ? null : (_) => _pick(model),
                      ),
                  ],
                ),
              if (_again case final done?)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: LinearProgressIndicator(
                    value: done / _round.results.length,
                  ),
                )
              else if (_round.at < MicTestLine.all.length)
                _line()
              else
                _allSaid(),
              if (said.isNotEmpty) ...[
                const SizedBox(height: 24),
                _score(),
                for (final result in said) _result(result),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// The models on this phone.
  List<OfflineModel> get _ready => [
    for (final model in OfflineModel.values)
      if (model == widget.model || widget.offline.state(model) is ModelReady)
        model,
  ];

  Widget _allSaid() => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Text(
      'All lines said. Tap one below to say it again, or share.',
      style: AppTextTheme.body.copyWith(color: context.tokens.textPrimary),
    ),
  );

  Widget _line() {
    final t = context.tokens;
    final line = MicTestLine.all[_round.at];
    final muted = AppTextTheme.hint.copyWith(color: t.textMuted);
    return Column(
      children: [
        Text(
          '${_round.at + 1} of ${MicTestLine.all.length} · ${line.kind.label}',
          style: muted,
        ),
        const SizedBox(height: 16),
        Text(
          line.say,
          textAlign: TextAlign.center,
          style: AppTextTheme.body.copyWith(
            color: t.textPrimary,
            fontSize: 28,
            height: 1.6,
            fontWeight: FontWeight.w600,
          ),
        ),
        Text(line.amounts.join(' · '), style: muted),
        const SizedBox(height: 12),
        // Always there, so the button does not move when words come.
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: ValueListenableBuilder(
            valueListenable: _text,
            builder: (_, value, _) => Text(
              value.text,
              textAlign: TextAlign.center,
              style: AppTextTheme.body.copyWith(color: t.textMuted),
            ),
          ),
        ),
        const SizedBox(height: 12),
        VoiceScope(
          service: _mic,
          khmerOnly: true,
          panel: true,
          // No words is a result too.
          keepEmpty: false,
          numbers: writeHeardNumbers,
          notSent: '${_model.label} could not write it. Say it again.',
          onWritten: _said,
          child: MicButton(
            key: ValueKey((_model, _round)),
            fieldLabel: 'Say it',
            controller: _text,
            big: true,
          ),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 8,
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final fast in [false, true])
              ChoiceChip(
                label: Text(
                  fast ? 'I talk fast' : 'I talk normally',
                  style: AppTextTheme.label,
                ),
                selected: _fast == fast,
                onSelected: (_) => setState(() => _fast = fast),
              ),
            TextButton(
              onPressed: () => _goTo(_next(_round.at)),
              child: const Text('Skip'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _score() {
    final t = context.tokens;
    final style = AppTextTheme.body.copyWith(color: t.textPrimary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final kind in MicTestKind.values)
          if (_round.score(kind) case (final right, final said) when said > 0)
            Text('${kind.label}: $right of $said', style: style),
        if (_round.letters case final part?)
          Text('Letters right: ${(part * 100).round()}%', style: style),
        if (_round.hears case final ms?)
          Text('Mic hears after ${ms / 1000} s', style: style),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Include my recordings', style: style),
          subtitle: Text(
            'On: a zip with your voice and the results. '
            'Off: only the results, and your voice stays on the phone.',
            style: AppTextTheme.hint.copyWith(color: t.textMuted),
          ),
          value: _withSound,
          onChanged: (on) => setState(() => _withSound = on),
        ),
        FilledButton.icon(
          onPressed: _sharing ? null : () => unawaited(_share()),
          icon: const Icon(Icons.share_rounded),
          label: const Text('Share'),
        ),
        for (final other in _ready)
          if (other != _model)
            OutlinedButton(
              onPressed: _again != null
                  ? null
                  : () => unawaited(_tryOther(other)),
              child: Text('Same recordings with ${other.label}'),
            ),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _result(MicTestResult result) {
    final t = context.tokens;
    final tried = result.tried;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        result.right ? Icons.check_rounded : Icons.close_rounded,
        color: result.right ? t.textPrimary : t.dangerText,
        semanticLabel: result.right ? 'Right' : 'Wrong',
      ),
      title: Text(
        result.text.isEmpty ? '(nothing)' : result.text,
        style: AppTextTheme.body.copyWith(color: t.textPrimary),
      ),
      subtitle: Text(
        '${result.asked.say}\n${_model.label}: ${tried.raw}'
        '${tried.hears == null ? '' : ' · ${tried.hears} ms'}',
        style: AppTextTheme.hint.copyWith(color: t.textMuted),
      ),
      trailing: TextButton(
        onPressed: () => _goTo(result.line),
        child: const Text('Again'),
      ),
    );
  }
}
