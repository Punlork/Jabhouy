import 'dart:async';

import 'package:flutter/material.dart';
import 'package:jabhouy/assistant/assistant.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

/// Downloads TinyASR's model, or takes it off the phone again.
Future<void> showVoiceModelSheet(BuildContext context, OfflineVoice offline) =>
    showFitSheet<void>(
      context,
      builder: (_) => ListenableBuilder(
        listenable: offline,
        builder: (context, _) => _VoiceModelSheet(offline),
      ),
    );

class _VoiceModelSheet extends StatelessWidget {
  const _VoiceModelSheet(this.offline);

  static const _model = OfflineModel.tiny;

  /// Asked for by the licences; names only, so not translated. The recording
  /// is `first-word.pcm`, see the CREDIT.txt next to it.
  static const _credit =
      'TinyASR: github.com/dkaraush/tinyasr (Apache 2.0)\n'
      'Khmer voice sample, changed: Bopha, '
      'huggingface.co/sethartykun/kh-tts-bopha (CC BY-SA 4.0, '
      'creativecommons.org/licenses/by-sa/4.0)';

  final OfflineVoice offline;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = context.tokens;
    final state = offline.state(_model);
    void close() => Navigator.of(context).pop();
    return AppSheet(
      fit: true,
      title: l10n.voiceModel,
      footer: switch (state) {
        ModelMissing() => Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: close,
                child: Text(l10n.updateLater),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                onPressed: offline.downloading
                    ? null
                    : () => unawaited(offline.download(_model)),
                child: Text(l10n.assistantMicDownload(_model.megabytes)),
              ),
            ),
          ],
        ),
        ModelDownloading() => OutlinedButton(
          onPressed: () => unawaited(offline.cancelDownload(_model)),
          child: Text(l10n.cancel),
        ),
        ModelReady() => OutlinedButton(
          onPressed: () {
            unawaited(offline.remove(_model));
            close();
          },
          child: Text(
            l10n.assistantMicRemove(_model.label, _model.megabytes),
            textAlign: TextAlign.center,
          ),
        ),
        null || ModelUnsupported() => null,
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            state is ModelMissing && state.failed
                ? l10n.assistantMicDownloadFailed
                : l10n.voiceModelAbout,
            style: AppTextTheme.body.copyWith(color: t.textPrimary),
          ),
          if (state case ModelDownloading(:final done)) ...[
            const SizedBox(height: 16),
            LinearProgressIndicator(value: done),
            const SizedBox(height: 4),
            Text(
              '${(done * 100).floor()}%',
              style: AppTextTheme.hint.copyWith(color: t.textMuted),
            ),
          ],
          const SizedBox(height: 16),
          Text(_credit, style: AppTextTheme.hint.copyWith(color: t.textMuted)),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
