import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_ui/src/calculator/calculator_math.dart';
import 'package:jabhouy_ui/src/theme/app_tokens.dart';
import 'package:jabhouy_ui/src/theme/text_theme.dart';
import 'package:jabhouy_ui/src/widget/app_sheet.dart';

/// What the calculator hands back: the result and the sum that made it,
/// for a note that wants both (`60,000×2 + 3,200 = 123,200`).
typedef CalcResult = ({double value, String expression});

/// A shop calculator in a sheet, so nobody leaves the app to add up a debt.
/// Starts from [initial] (the amount already typed). Returns null when
/// closed without `ប្រើលេខនេះ`.
Future<CalcResult?> showCalculatorSheet(
  BuildContext context, {
  double? initial,
}) => showFitSheet<CalcResult>(
  context,
  builder: (_) => CalculatorSheet(initial: initial),
);

class CalculatorSheet extends StatefulWidget {
  const CalculatorSheet({this.initial, super.key});

  final double? initial;

  @override
  State<CalculatorSheet> createState() => _CalculatorSheetState();
}

class _CalculatorSheetState extends State<CalculatorSheet> {
  late String _expr = calcStart(widget.initial);

  static const _keys = [
    ['C', '⌫', '÷', '×'],
    ['7', '8', '9', '−'],
    ['4', '5', '6', '+'],
    ['1', '2', '3', '.'],
    ['0', '000'],
  ];

  void _press(String key) {
    HapticFeedback.selectionClick();
    setState(() => _expr = pressCalcKey(_expr, key));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = context.tokens;
    final result = evaluateCalc(_expr);
    return AppSheet(
      fit: true,
      title: l10n.calculator,
      footer: SizedBox(
        height: AppSizes.buttonHeight,
        child: FilledButton(
          onPressed: result == null
              ? null
              : () => Navigator.pop(context, (
                  value: result,
                  expression: groupCalcDigits(_expr),
                )),
          child: Text(l10n.calculatorUse),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 8),
          // The sum so far, small; the answer, big. Both live.
          Text(
            _expr.isEmpty ? ' ' : groupCalcDigits(_expr),
            key: const ValueKey('calc-expression'),
            textAlign: TextAlign.end,
            style: AppTextTheme.body.copyWith(color: t.textMuted),
          ),
          const SizedBox(height: 4),
          Text(
            result == null ? ' ' : '= ${formatCalc(result)}',
            key: const ValueKey('calc-result'),
            textAlign: TextAlign.end,
            style: AppTextTheme.body.copyWith(
              fontSize: 32,
              fontWeight: FontWeight.w700,
              color: t.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          for (final row in _keys)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  for (final (i, key) in row.indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    Expanded(
                      // 0 and 000 share the last row: 000 is wide.
                      flex: row.length == 2 && key == '000' ? 3 : 1,
                      child: _Key(label: key, onTap: () => _press(key)),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final op = calcOperators.contains(label) || label == 'C' || label == '⌫';
    return Material(
      color: op ? t.surfaceMuted : t.bg,
      borderRadius: BorderRadius.circular(AppSizes.radiusInput),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppSizes.radiusInput),
        onTap: onTap,
        child: SizedBox(
          height: 52,
          child: Center(
            child: label == '⌫'
                ? Icon(Icons.backspace_outlined, color: t.textPrimary)
                : Text(
                    label,
                    style: AppTextTheme.body.copyWith(
                      fontSize: 22,
                      fontWeight: FontWeight.w600,
                      color: t.textPrimary,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// The calculator icon button for a field's row.
class CalculatorButton extends StatelessWidget {
  const CalculatorButton({required this.onPressed, super.key});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: onPressed,
    tooltip: context.l10n.calculator,
    icon: Icon(Icons.calculate_outlined, color: context.tokens.textMuted),
  );
}
