import 'package:flutter/material.dart';
import 'package:jabhouy/assistant/ui/assistant_chat_page.dart';
import 'package:jabhouy/assistant/ui/assistant_controller.dart';
import 'package:jabhouy/assistant/ui/assistant_setup_sheet.dart';
import 'package:jabhouy/assistant/ui/assistant_sheet.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

/// The big round mic in the middle of the tab bar. Tap to talk, hold to
/// type. Before the model is on the phone it opens the setup sheet, and
/// while it downloads it shows the progress round its edge.
class AssistantButton extends StatelessWidget {
  const AssistantButton({required this.controller, super.key});

  final AssistantController controller;

  static const size = 56.0;

  Future<void> _open(BuildContext context, {required bool typing}) async {
    if (controller.serverUrl case final url?) {
      return openAssistantChat(context, url, typing: typing);
    }
    switch (controller.status) {
      case AssistantModelStatus.ready:
        await showAssistantSheet(
          context,
          controller: controller,
          typing: typing,
        );
      case AssistantModelStatus.notInstalled ||
          AssistantModelStatus.failed ||
          AssistantModelStatus.downloading:
        await showAssistantSetupSheet(context, controller: controller);
      case AssistantModelStatus.unsupported:
        showErrorSnackBar(context, context.l10n.assistantNotSupported);
      case AssistantModelStatus.checking:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final downloading =
            controller.status == AssistantModelStatus.downloading;
        return Semantics(
          button: true,
          label: context.l10n.assistantTitle,
          child: SizedBox.square(
            dimension: size + 8,
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (downloading)
                  SizedBox.square(
                    dimension: size + 8,
                    child: CircularProgressIndicator(
                      value: controller.percent / 100,
                      strokeWidth: 3,
                      color: t.textPrimary,
                      backgroundColor: t.border,
                    ),
                  ),
                Material(
                  color: t.textPrimary,
                  shape: const CircleBorder(),
                  elevation: 3,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => _open(context, typing: false),
                    onLongPress: () => _open(context, typing: true),
                    child: SizedBox.square(
                      dimension: size,
                      child: Icon(
                        Icons.mic_rounded,
                        color: t.onPrimary,
                        size: 28,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
