import 'package:flutter/material.dart';
import 'package:jabhouy/credit/credit.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

/// `25,000 ៛ + $13.50`: each currency summed on its own.
String moneyText(Iterable<Money> amounts) {
  final sums = <Currency, int>{};
  for (final m in amounts) {
    sums[m.currency] = (sums[m.currency] ?? 0) + m.amount;
  }
  return [
    for (final MapEntry(:key, :value) in sums.entries)
      Money(value, key).format(),
  ].join(' + ');
}

String totalsOf(List<Credit> credits) => moneyText([
  for (final c in credits)
    if (c.amount case final amount?) Money(amount, c.currency),
]);

/// Lists every credit about to be marked paid, or deleted with [delete].
/// True once confirmed.
Future<bool?> showMarkPaidSheet(
  BuildContext context, {
  required String customerName,
  required List<Credit> credits,
  bool delete = false,
}) => showFitSheet<bool>(
  context,
  builder: (_) => MarkPaidSheet(
    customerName: customerName,
    credits: credits,
    delete: delete,
  ),
);

class MarkPaidSheet extends StatelessWidget {
  const MarkPaidSheet({
    required this.customerName,
    required this.credits,
    this.delete = false,
    super.key,
  });

  final String customerName;
  final List<Credit> credits;
  final bool delete;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = context.tokens;
    final total = totalsOf(credits);
    return AppSheet(
      fit: true,
      title: delete
          ? l10n.assistantDeleteCreditsTitle(customerName)
          : l10n.assistantMarkPaidTitle(customerName),
      footer: SizedBox(
        width: double.infinity,
        height: AppSizes.buttonHeight,
        child: FilledButton(
          style: delete
              ? FilledButton.styleFrom(backgroundColor: t.dangerText)
              : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(delete ? l10n.delete : l10n.creditMarkPaid),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final credit in credits)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.formatDate(credit.takenAt.toPhnomPenh()),
                          style: AppTextTheme.body.copyWith(
                            color: t.textPrimary,
                          ),
                        ),
                        if (credit.lines.isNotEmpty)
                          Text(
                            [
                              for (final l in credit.lines)
                                '${l.name} ${l.unit} ×${l.qty}',
                            ].join(', '),
                            style: AppTextTheme.hint.copyWith(
                              color: t.textSecondary,
                              height: 1.5,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    credit.amount == null
                        ? l10n.creditNoAmount
                        : Money(credit.amount!, credit.currency).format(),
                    style: AppTextTheme.body.copyWith(color: t.textPrimary),
                  ),
                ],
              ),
            ),
          if (total.isNotEmpty) ...[
            Divider(color: t.dividerStrong),
            Text(
              l10n.assistantTotal(total),
              textAlign: TextAlign.end,
              style: AppTextTheme.title.copyWith(color: t.textPrimary),
            ),
          ],
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
