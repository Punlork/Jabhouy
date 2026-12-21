import 'package:flutter/material.dart';
import 'package:jabhouy/assistant/ui/assistant_controller.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

/// Explains the one-time download before it starts, then shows it going.
Future<void> showAssistantSetupSheet(
  BuildContext context, {
  required AssistantController controller,
}) => showFitSheet<void>(
  context,
  builder: (_) => _SetupSheet(controller: controller),
);

class _SetupSheet extends StatelessWidget {
  const _SetupSheet({required this.controller});

  final AssistantController controller;

  Future<void> _download(BuildContext context) async {
    final l10n = context.l10n;
    final started = await controller.download();
    if (!context.mounted) return;
    if (!started) {
      showErrorSnackBar(context, l10n.assistantNeedsWifi);
    } else if (controller.status == AssistantModelStatus.failed) {
      showErrorSnackBar(context, l10n.assistantDownloadFailed);
    } else if (controller.status == AssistantModelStatus.ready) {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    return AppSheet(
      fit: true,
      title: l10n.assistantTitle,
      footer: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final downloading = controller.status == AssistantModelStatus.downloading;
          return FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: t.textPrimary,
              foregroundColor: t.onPrimary,
              minimumSize: const Size.fromHeight(AppSizes.minTapTarget + 4),
              shape: const StadiumBorder(),
            ),
            onPressed: downloading ? null : () => _download(context),
            child: Text(
              downloading ? l10n.assistantDownloading(controller.percent) : l10n.assistantDownload,
              style: AppTextTheme.label,
            ),
          );
        },
      ),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.mic_rounded, size: 40, color: t.textPrimary),
            const SizedBox(height: 12),
            Text(l10n.assistantSetupBody, style: AppTextTheme.body.copyWith(color: t.textPrimary, height: 1.6)),
            const SizedBox(height: 12),
            ListenableBuilder(
              listenable: controller,
              builder: (context, _) => controller.status == AssistantModelStatus.downloading
                  ? LinearProgressIndicator(value: controller.percent / 100, color: t.textPrimary, backgroundColor: t.border)
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}
