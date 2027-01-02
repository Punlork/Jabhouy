import 'package:flutter/material.dart';
import 'package:jabhouy_ui/src/theme/app_tokens.dart';
import 'package:jabhouy_ui/src/theme/text_theme.dart';

/// Lines above a form that something else filled in: what to check, and
/// what could not be filled in.
class FormNotice extends StatelessWidget {
  const FormNotice(this.lines, {super.key});

  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: t.surfaceMuted,
        borderRadius: BorderRadius.circular(AppSizes.radiusCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                line,
                style: AppTextTheme.label.copyWith(
                  color: t.textPrimary,
                  height: 1.5,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
