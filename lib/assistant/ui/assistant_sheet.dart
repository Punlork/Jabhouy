import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:jabhouy/app/injection/dependency_injection.dart';
import 'package:jabhouy/assistant/data/app_shop_data.dart';
import 'package:jabhouy/assistant/data/on_device_model.dart';
import 'package:jabhouy/assistant/ui/assistant_controller.dart';
import 'package:jabhouy/assistant/ui/assistant_cubit.dart';
import 'package:jabhouy/credit/credit.dart';
import 'package:jabhouy/membership/membership.dart';
import 'package:jabhouy_assistant/jabhouy_assistant.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_shop/jabhouy_shop.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

/// The assistant: a field with the mic, example questions, and the answer
/// built from the shop's own data.
Future<void> showAssistantSheet(
  BuildContext context, {
  required AssistantController controller,
  bool typing = false,
}) => showAppSheet<void>(
  context,
  initialSize: 0.7,
  builder: (context, scroll) => BlocProvider(
    create: (_) => AssistantCubit(
      model: OnDeviceModel(),
      data: AppShopData(getIt<CreditRepository>(), getIt<ItemRepository>()),
      canWrite: canWriteFor(getIt<CurrentShop>()),
    ),
    child: AssistantSheet(scrollController: scroll, autofocus: typing),
  ),
);

class AssistantSheet extends StatefulWidget {
  const AssistantSheet({
    this.scrollController,
    this.autofocus = false,
    super.key,
  });

  final ScrollController? scrollController;
  final bool autofocus;

  @override
  State<AssistantSheet> createState() => _AssistantSheetState();
}

class _AssistantSheetState extends State<AssistantSheet> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _ask([String? text]) {
    final question = text ?? _controller.text;
    _controller.text = question;
    context.read<AssistantCubit>().ask(question);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    return AppSheet(
      title: l10n.assistantTitle,
      scrollController: widget.scrollController,
      footer: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _controller,
              autofocus: widget.autofocus,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _ask(),
              style: AppTextTheme.body.copyWith(color: t.textPrimary),
              decoration: InputDecoration(
                hintText: l10n.assistantHint,
                suffixIcon: MicButton(
                  fieldLabel: l10n.assistantTitle,
                  controller: _controller,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          BlocBuilder<AssistantCubit, AssistantState>(
            builder: (context, state) => IconButton.filled(
              style: IconButton.styleFrom(
                backgroundColor: t.textPrimary,
                foregroundColor: t.onPrimary,
                minimumSize: const Size.square(AppSizes.minTapTarget),
              ),
              tooltip: l10n.assistantAsk,
              onPressed: state.busy ? null : _ask,
              icon: const Icon(Icons.arrow_upward_rounded),
            ),
          ),
        ],
      ),
      child: BlocBuilder<AssistantCubit, AssistantState>(
        builder: (context, state) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            if (state.question.isNotEmpty)
              Align(
                alignment: Alignment.centerRight,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: t.surfaceMuted,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    state.question,
                    style: AppTextTheme.body.copyWith(color: t.textPrimary),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            if (state.busy)
              Row(
                children: [
                  const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    l10n.assistantThinking,
                    style: AppTextTheme.body.copyWith(color: t.textSecondary),
                  ),
                ],
              )
            else if (state.failed)
              _Line(l10n.assistantFailed)
            else if (state.outcome case final outcome?)
              _OutcomeView(
                outcome: outcome,
                question: state.question,
                onAsk: _ask,
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final example in [
                    l10n.assistantExamplePrice,
                    l10n.assistantExampleOwes,
                    l10n.assistantExampleUnpaid,
                  ])
                    ActionChip(
                      label: Text(example, style: AppTextTheme.label),
                      onPressed: () => _ask(example),
                    ),
                ],
              ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.text, {this.big = false});

  final String text;
  final bool big;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Text(
      text,
      style: (big ? AppTextTheme.title : AppTextTheme.body).copyWith(
        color: context.tokens.textPrimary,
        height: 1.5,
      ),
    ),
  );
}

/// Every answer is drawn from the outcome in code, with the app's own
/// wording; the model's words are never shown as fact.
class _OutcomeView extends StatelessWidget {
  const _OutcomeView({
    required this.outcome,
    required this.question,
    required this.onAsk,
  });

  final AssistantOutcome outcome;
  final String question;
  final ValueChanged<String> onAsk;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = context.tokens;
    return switch (outcome) {
      PriceOutcome(:final item, :final tier, :final prices) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Line(item.name, big: true),
          for (final p in prices)
            _Line(
              '${p.packQty != null && p.packQty! > 1 ? '${p.unit} (${p.packQty})' : p.unit} · '
              '${switch (tier) {
                PriceTier.selling => l10n.priceSelling,
                PriceTier.wholesale => l10n.priceWholesale,
                PriceTier.cost => l10n.priceCost,
              }}: '
              '${switch (switch (tier) {
                PriceTier.selling => p.selling,
                PriceTier.wholesale => p.wholesale,
                PriceTier.cost => p.cost,
              }) {
                final int amount => Money(amount, p.currency).format(),
                null => l10n.priceMissing,
              }}',
            ),
        ],
      ),
      BalanceOutcome(:final customer, :final open) =>
        open.isEmpty
            ? _Line(l10n.assistantOwesNothing(customer.name), big: true)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Line(customer.name, big: true),
                  _Line(l10n.creditOwes(_totals(open))),
                  if (open.any((c) => c.amount == null))
                    _Line(l10n.creditNoAmount),
                  _Line(l10n.assistantOldest(open.first.takenAt.toIsoDate())),
                ],
              ),
      UnpaidOutcome(:final rows) =>
        rows.isEmpty
            ? _Line(l10n.assistantNobodyOwes, big: true)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Line(l10n.creditSummaryPeople(rows.length), big: true),
                  for (final row in rows)
                    _Line('${row.customer.name}: ${_totals(row.open)}'),
                ],
              ),
      AskUserOutcome(:final reason, :final choices, :final said) =>
        switch (reason) {
          AskReason.twoMatch when choices.isNotEmpty => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Line(
                l10n.assistantWhichCustomer(said ?? choices.first.name),
                big: true,
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in choices)
                    ActionChip(
                      label: Text(
                        c.note == null ? c.name : '${c.name} · ${c.note}',
                        style: AppTextTheme.label,
                      ),
                      onPressed: () =>
                          onAsk('$question ${c.note ?? ''}'.trim()),
                    ),
                ],
              ),
            ],
          ),
          AskReason.newCustomer => _Line(l10n.assistantNewCustomer(said ?? '')),
          _ => _Line(l10n.assistantDidntCatch),
        },
      NotFoundOutcome(:final kind, :final said) => _Line(
        kind == NotFoundKind.item
            ? l10n.assistantNoItem(said)
            : l10n.assistantNoCustomer(said),
      ),
      ProposalOutcome() => Text(
        l10n.assistantChangesSoon,
        style: AppTextTheme.body.copyWith(color: t.textPrimary),
      ),
      TextOutcome() => _Line(l10n.assistantCantDoThat),
      InvalidOutcome() => _Line(l10n.assistantDidntCatch),
    };
  }

  /// `25,000 ៛` or `25,000 ៛ + $13.50`: each currency summed on its own.
  static String _totals(List<AssistantCredit> credits) {
    final sums = <Currency, int>{};
    for (final c in credits) {
      if (c.amount case final Money m) {
        sums[m.currency] = (sums[m.currency] ?? 0) + m.amount;
      }
    }
    return [
      for (final MapEntry(:key, :value) in sums.entries)
        Money(value, key).format(),
    ].join(' + ');
  }
}
