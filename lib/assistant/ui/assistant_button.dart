import 'package:flutter/material.dart';
import 'package:jabhouy/assistant/ui/assistant_chat_page.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

/// The big round mic in the middle of the tab bar. Tap to talk, hold to
/// type.
class AssistantButton extends StatelessWidget {
  const AssistantButton({required this.serverUrl, super.key});

  final Uri serverUrl;

  static const size = 56.0;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      label: context.l10n.assistantTitle,
      child: SizedBox.square(
        dimension: size + 8,
        child: Center(
          child: Material(
            color: t.textPrimary,
            shape: const CircleBorder(),
            elevation: 3,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => openAssistantChat(context, serverUrl),
              onLongPress: () =>
                  openAssistantChat(context, serverUrl, typing: true),
              child: SizedBox.square(
                dimension: size,
                child: Icon(Icons.mic_rounded, color: t.onPrimary, size: 28),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
