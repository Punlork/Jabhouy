import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:jabhouy/app/injection/dependency_injection.dart';
import 'package:jabhouy/assistant/data/assistant_server.dart';
import 'package:jabhouy/assistant/data/offline_voice.dart';
import 'package:jabhouy/assistant/data/voice_input.dart';
import 'package:jabhouy/assistant/models/assistant_answer.dart';
import 'package:jabhouy/assistant/ui/assistant_actions.dart';
import 'package:jabhouy/assistant/ui/assistant_chat_cubit.dart';
import 'package:jabhouy/assistant/ui/mark_paid_sheet.dart';
import 'package:jabhouy/assistant/ui/mic_test_page.dart';
import 'package:jabhouy/credit/credit.dart';
import 'package:jabhouy/membership/membership.dart';
import 'package:jabhouy/notebook/notebook.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_net/jabhouy_net.dart';
import 'package:jabhouy_shop/jabhouy_shop.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

/// Opens the chat with the assistant server at [url].
Future<void> openAssistantChat(
  BuildContext context,
  Uri url, {
  bool typing = false,
}) {
  final api = getIt<ApiService>();
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => BlocProvider(
        create: (_) => AssistantChatCubit(
          AssistantServer(
            url: url,
            shopId: () => getIt<CurrentShop>().shopId,
            cookie: () => api.cookies.getCookieHeader(api.uri('')),
          ),
        ),
        child: AssistantChatPage(
          autofocus: typing,
          actions: AssistantActions(
            credits: getIt<CreditRepository>(),
            items: getIt<ItemRepository>(),
            notebook: getIt<NotebookRepository>(),
            noteKinds: getIt<FeatureFlags>().isEnabled(Feature.notebookKinds),
          ),
          offlineVoice: getIt<FeatureFlags>().isEnabled(Feature.offlineVoice)
              ? OfflineVoice.instance
              : null,
        ),
      ),
    ),
  );
}

/// Questions and answers. A lookup is answered here; a change opens the
/// app's own form, filled in, and comes back with what was saved.
class AssistantChatPage extends StatefulWidget {
  const AssistantChatPage({
    required this.actions,
    this.autofocus = false,
    this.offlineVoice,
    super.key,
  });

  final AssistantActions actions;
  final bool autofocus;

  /// Adds the mics that need no internet; null where they are off.
  final OfflineVoice? offlineVoice;

  @override
  State<AssistantChatPage> createState() => _AssistantChatPageState();
}

/// The mics being compared: Google on the phone, the seller's computer
/// (24 Dec), or Kiri (29 Dec) and TinyASR (30 Dec) on the phone without
/// internet.
enum _Mic {
  google,
  computer,
  kiri(OfflineModel.kiri),
  tiny(OfflineModel.tiny);

  const _Mic([this.model]);

  final OfflineModel? model;
}

class _AssistantChatPageState extends State<AssistantChatPage> {
  final _text = TextEditingController();
  late final _cubit = context.read<AssistantChatCubit>();
  bool _formOpen = false;

  /// Kept while the app runs.
  static _Mic? _chosen;

  /// TinyASR, as in every other field, unless another was picked.
  _Mic get _picked =>
      _chosen ??
      (widget.offlineVoice?.state(OfflineModel.tiny) is ModelReady
          ? _Mic.tiny
          : _Mic.google);

  late final Map<_Mic, SpeechService> _services = {
    _Mic.google: GoogleSpeechService(),
    _Mic.computer: RecordedSpeechService(_cubit.transcribe),
    if (widget.offlineVoice case final offline?)
      for (final mic in _Mic.values)
        if (mic.model case final model?)
          mic: LiveSpeechService(
            hear: (sound, {required first}) =>
                offline.hear(model, sound, first: first),
            finish: () => offline.finish(model),
            forget: () => offline.forget(model),
          ),
  };
  Duration? _took;

  /// A question's limit, typed or said.
  static const _maxLength = 500;

  @override
  void initState() {
    super.initState();
    if (widget.offlineVoice case final offline?) {
      offline.addListener(_offlineChanged);
      if (_picked.model case final model?) unawaited(offline.pick(model));
      unawaited(offline.look());
      unawaited(_learnNames(offline));
    } else if (_chosen?.model != null) {
      _chosen = null;
    }
  }

  Future<void> _learnNames(OfflineVoice offline) async {
    try {
      offline.names = await widget.actions.names();
    } on Exception {
      // It writes without them too.
    }
  }

  void _offlineChanged() {
    if (mounted) setState(() {});
  }

  void _pick(_Mic mic) {
    setState(() {
      _chosen = mic;
      _took = null;
    });
    if (mic.model case final model?) {
      unawaited(widget.offlineVoice?.pick(model));
    }
  }

  @override
  void dispose() {
    widget.offlineVoice?.removeListener(_offlineChanged);
    _text.dispose();
    super.dispose();
  }

  Future<void> _ask(String text, {String? customerId, String? itemId}) async {
    if (text.trim().isEmpty || _cubit.busy) return;
    _text.clear();
    final at = _cubit.state.length;
    await _cubit.ask(text, customerId: customerId, itemId: itemId);
    if (!mounted) return;
    if (_cubit.state[at].answer case ProposalAnswer(:final action)) {
      await _open(at, action);
    }
  }

  Future<void> _open(int at, ProposedAction action) async {
    if (_formOpen) return;
    _formOpen = true;
    FocusScope.of(context).unfocus();
    try {
      final result = await widget.actions.open(context, action);
      if (mounted) _cubit.finished(at, result);
    } finally {
      _formOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = context.tokens;
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(centerTitle: false, title: Text(l10n.assistantTitle)),
      body: SafeArea(
        top: false,
        child: ContentWidth.form(
          child: BlocBuilder<AssistantChatCubit, List<ChatEntry>>(
            builder: (context, entries) => Column(
              children: [
                Expanded(
                  child: entries.isEmpty
                      ? Align(
                          alignment: Alignment.topLeft,
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: _chips([
                              for (final example in [
                                l10n.assistantExamplePrice,
                                l10n.assistantExampleOwes,
                                l10n.assistantExampleUnpaid,
                              ])
                                (example, () => _ask(example)),
                            ]),
                          ),
                        )
                      // Reversed, so the newest stays in view.
                      : ListView.builder(
                          reverse: true,
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                          itemCount: entries.length,
                          itemBuilder: (_, i) {
                            final at = entries.length - 1 - i;
                            return _entry(at, entries[at]);
                          },
                        ),
                ),
                _voice(busy: entries.isNotEmpty && entries.last.waiting),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Which mic to use, above the field; only where voice input is on.
  Widget _voice({required bool busy}) {
    final scope = VoiceScope.maybeOf(context);
    if (scope == null || defaultTargetPlatform != TargetPlatform.android) {
      return _input(busy: busy);
    }
    final l10n = context.l10n;
    final model = _picked.model;
    final ready =
        model == null || widget.offlineVoice?.state(model) is ModelReady;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(
                Icons.mic_none_rounded,
                size: 18,
                color: context.tokens.textMuted,
              ),
              for (final mic in _services.keys)
                if (mic.model == null ||
                    widget.offlineVoice?.state(mic.model!) is! ModelUnsupported)
                  ChoiceChip(
                    label: Text(switch (mic) {
                      _Mic.google => 'Google',
                      _Mic.computer => l10n.assistantMicComputer,
                      _Mic.kiri || _Mic.tiny => mic.model!.label,
                    }, style: AppTextTheme.label),
                    selected: _picked == mic,
                    onSelected: (_) => _pick(mic),
                  ),
              if (_took case final took?)
                Text(
                  l10n.assistantMicTook(
                    (took.inMilliseconds / 1000).toStringAsFixed(1),
                  ),
                  style: AppTextTheme.hint.copyWith(
                    color: context.tokens.textMuted,
                  ),
                ),
            ],
          ),
        ),
        if (model != null) _offlineModel(model),
        VoiceScope(
          service: _services[_picked]!,
          language: scope.language,
          khmerOnly: _picked != _Mic.google,
          panel: true,
          numbers: model == null ? normalizeSpokenNumbers : writeHeardNumbers,
          notSent: _picked == _Mic.computer
              ? l10n.assistantMicComputerFailed
              : null,
          onWritten: (took) {
            if (mounted) setState(() => _took = took);
          },
          child: _input(busy: busy, mic: ready),
        ),
      ],
    );
  }

  /// Download, how far it is, or take it off the phone again.
  Widget _offlineModel(OfflineModel model) {
    final offline = widget.offlineVoice!;
    final l10n = context.l10n;
    final muted = AppTextTheme.hint.copyWith(color: context.tokens.textMuted);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
      child: switch (offline.state(model)) {
        null || ModelUnsupported() => const SizedBox.shrink(),
        ModelMissing(:final failed) => Row(
          children: [
            Expanded(
              child: Text(
                failed
                    ? l10n.assistantMicDownloadFailed
                    : l10n.assistantMicMissing(model.label),
                style: muted,
              ),
            ),
            TextButton(
              onPressed: offline.downloading
                  ? null
                  : () => offline.download(model),
              child: Text(l10n.assistantMicDownload(model.megabytes)),
            ),
          ],
        ),
        ModelDownloading(:final done) => Row(
          children: [
            Expanded(child: LinearProgressIndicator(value: done)),
            const SizedBox(width: 12),
            Text('${(done * 100).floor()}%', style: muted),
            IconButton(
              tooltip: l10n.cancel,
              onPressed: () => offline.cancelDownload(model),
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
        ModelReady() => Wrap(
          children: [
            TextButton(
              onPressed: () => _removeModel(model),
              child: Text(
                l10n.assistantMicRemove(model.label, model.megabytes),
                style: muted,
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => MicTestPage(offline: offline, model: model),
                ),
              ),
              child: Text('Mic test', style: muted),
            ),
          ],
        ),
      },
    );
  }

  Future<void> _removeModel(OfflineModel model) async {
    final l10n = context.l10n;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l10n.assistantMicRemove(model.label, model.megabytes)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (sure ?? false) await widget.offlineVoice!.remove(model);
  }

  Widget _input({required bool busy, bool mic = true}) {
    final l10n = context.l10n;
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: t.dividerStrong)),
      ),
      child: VoiceBarArea(
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _text,
                autofocus: widget.autofocus,
                // UTF-16 units, as the mic counts.
                inputFormatters: const [
                  Utf16LengthLimitingFormatter(_maxLength),
                ],
                // Long words go on to the next line; Enter still sends.
                minLines: 1,
                maxLines: 5,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.send,
                onSubmitted: _ask,
                style: AppTextTheme.body.copyWith(color: t.textPrimary),
                decoration: InputDecoration(
                  hintText: l10n.assistantHint,
                  suffixIcon: mic
                      ? MicButton(
                          fieldLabel: l10n.assistantTitle,
                          controller: _text,
                          maxLength: _maxLength,
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              style: IconButton.styleFrom(
                backgroundColor: t.textPrimary,
                foregroundColor: t.onPrimary,
                minimumSize: const Size.square(AppSizes.minTapTarget),
              ),
              tooltip: l10n.assistantAsk,
              onPressed: busy ? null : () => _ask(_text.text),
              icon: const Icon(Icons.arrow_upward_rounded),
            ),
          ],
        ),
      ),
    );
  }

  Widget _entry(int at, ChatEntry entry) {
    final l10n = context.l10n;
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: t.surfaceMuted,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              entry.question,
              style: AppTextTheme.body.copyWith(color: t.textPrimary),
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (entry.answer case final answer?)
          _answer(at, entry, answer)
        else
          _line(switch (entry.failure) {
            null => l10n.assistantThinking,
            AssistantFailure.unreachable => l10n.assistantServerOff,
            AssistantFailure.signedOut => l10n.assistantSignInAgain,
            AssistantFailure.tooMany => l10n.assistantTooMany,
            AssistantFailure.failed => l10n.assistantFailed,
          }, muted: true),
      ],
    );
  }

  Widget _answer(int at, ChatEntry entry, AssistantAnswer answer) {
    final l10n = context.l10n;
    final q = entry.question;
    return switch (answer) {
      PriceAnswer() => _price(answer),
      BalanceAnswer(:final customer, :final totals, :final withoutAmount) =>
        _lines([
          if (totals.isEmpty && withoutAmount == 0)
            _line(l10n.assistantOwesNothing(customer.label), big: true)
          else ...[
            _line(customer.label, big: true),
            if (totals.isNotEmpty) _line(l10n.creditOwes(moneyText(totals))),
            if (withoutAmount > 0) _line(l10n.creditNoAmount),
            if (answer.oldest case final oldest?)
              _line(
                l10n.assistantOldest(l10n.formatDate(oldest.toPhnomPenh())),
              ),
          ],
        ]),
      UnpaidAnswer(:final rows, :final totals) => _lines([
        if (rows.isEmpty)
          _line(l10n.assistantNobodyOwes, big: true)
        else ...[
          _line(l10n.creditSummaryPeople(rows.length), big: true),
          for (final row in rows)
            _line(
              '${row.customer.label}: '
              '${row.totals.isEmpty ? l10n.creditNoAmount : moneyText(row.totals)}',
            ),
          if (totals.isNotEmpty && rows.length > 1)
            _line(l10n.assistantTotal(moneyText(totals))),
        ],
      ]),
      ChooseCustomer(:final said, :final customers) => _lines([
        _line(l10n.assistantWhichCustomer(said), big: true),
        _chips([
          for (final c in customers) (c.label, () => _ask(q, customerId: c.id)),
        ]),
      ]),
      ChooseItem(:final items) => _lines([
        _line(l10n.assistantWhichItem, big: true),
        _chips([for (final i in items) (i.name, () => _ask(q, itemId: i.id))]),
      ]),
      ChooseUnit(:final item, :final units) => _lines([
        _line(l10n.assistantWhichUnit(item.name), big: true),
        _chips([
          for (final u in units) (u, () => _ask('$q $u', itemId: item.id)),
        ]),
      ]),
      ChooseCredit(:final customer, :final credits) => _lines([
        _line(l10n.assistantWhichCredit(customer.name), big: true),
        if (entry.step == ChangeStep.none || entry.step == ChangeStep.cancelled)
          _chips([
            for (final c in credits)
              (
                [
                  l10n.formatDate(c.takenAt.toPhnomPenh()),
                  ...c.items.take(2),
                  c.amount?.format() ?? l10n.creditNoAmount,
                ].join(' · '),
                () => _open(at, answer.pick([c.id])),
              ),
            if (answer.allowsAll)
              (
                l10n.assistantAllCredits,
                () => _open(at, answer.pick([for (final c in credits) c.id])),
              ),
          ]),
        ..._step(at, entry),
      ]),
      SayMore(:final reason) => _line(switch (reason) {
        SayMoreReason.newCustomer => l10n.assistantUnknownCustomer,
        SayMoreReason.missingItem => l10n.assistantWhichItem,
        SayMoreReason.missingCustomer => l10n.assistantMissingCustomer,
        SayMoreReason.missingAmount => l10n.assistantMissingAmount,
        SayMoreReason.missingPrice => l10n.assistantMissingPrice,
        SayMoreReason.missingNote => l10n.assistantMissingNote,
        SayMoreReason.unclear => l10n.assistantDidntCatch,
      }),
      NotFoundAnswer(:final said, :final isItem) => _line(
        isItem ? l10n.assistantNoItem(said) : l10n.assistantNoCustomer(said),
      ),
      ChatAnswer(:final kind) => _line(switch (kind) {
        ChatKind.greeting => l10n.assistantGreeting,
        ChatKind.thanks => l10n.assistantThanks,
        ChatKind.bye => l10n.assistantBye,
        ChatKind.help => l10n.assistantHelp,
      }),
      HasCredits(:final customer) => _lines([
        _line(customer.label, big: true),
        _line(l10n.customerHasCredits),
      ]),
      OtherShop() => _line(l10n.assistantOtherShop),
      NotOffered() => _line(l10n.assistantNotOffered),
      NotAllowed() => _line(l10n.assistantViewerOnly),
      ProposalAnswer(:final action) => _lines([
        ..._step(at, entry),
        if (entry.step == ChangeStep.none || entry.step == ChangeStep.cancelled)
          _chips([
            (
              switch (action) {
                DeleteItemAction() ||
                DeleteCustomerAction() ||
                DeleteCreditsAction() ||
                FindNotesAction(use: NoteUse.delete) => l10n.delete,
                FindNotesAction(use: NoteUse.read) => l10n.assistantShowNotes,
                _ => l10n.assistantOpenForm,
              },
              () => _open(at, action),
            ),
          ]),
      ]),
    };
  }

  /// How a proposed change ended.
  List<Widget> _step(int at, ChatEntry entry) {
    final l10n = context.l10n;
    return switch (entry.step) {
      ChangeStep.none => const [],
      ChangeStep.cancelled => [_line(l10n.assistantNothingSaved)],
      ChangeStep.notOnPhone => [_line(l10n.assistantNotOnPhone)],
      ChangeStep.noNote => [_line(l10n.assistantNoNote)],
      ChangeStep.saved => [
        _line(_done(entry.saved!)),
        if (entry.saved!.undo != null)
          _chips([(l10n.notebookUndo, () => _cubit.undo(at))]),
      ],
      ChangeStep.undone => [
        _line(_done(entry.saved!), muted: true),
        _line(l10n.assistantUndone),
      ],
      ChangeStep.undoTooLate => [
        _line(_done(entry.saved!)),
        _line(l10n.assistantUndoTooLate),
      ],
    };
  }

  String _done(SavedChange change) => change.deleted
      ? context.l10n.assistantDeleted(change.what)
      : context.l10n.assistantSaved(change.what);

  Widget _price(PriceAnswer answer) {
    final l10n = context.l10n;
    final tier = switch (answer.tier) {
      AnswerTier.selling => l10n.priceSelling,
      AnswerTier.wholesale => l10n.priceWholesale,
      AnswerTier.cost => l10n.priceCost,
    };
    final qty = answer.qty == answer.qty.roundToDouble()
        ? answer.qty.toInt().toString()
        : answer.qty.toString();
    return _lines([
      _line(answer.item.name, big: true),
      if (!answer.unitFound) _line(l10n.assistantNoUnit),
      if (answer.rows.isEmpty) _line(l10n.priceMissing),
      for (final row in answer.rows)
        _line(
          '${unitLabel(row.unit, row.packQty)} · $tier: '
          '${row.unitPrice?.format() ?? l10n.priceMissing}'
          '${answer.qty != 1 && row.total != null ? ' × $qty = ${row.total!.format()}' : ''}',
        ),
    ]);
  }

  Widget _lines(List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: children,
  );

  Widget _line(String text, {bool big = false, bool muted = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Text(
      text,
      style: (big ? AppTextTheme.title : AppTextTheme.body).copyWith(
        color: muted
            ? context.tokens.textSecondary
            : context.tokens.textPrimary,
        height: 1.5,
      ),
    ),
  );

  Widget _chips(List<(String, VoidCallback)> chips) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final (label, onTap) in chips)
        ActionChip(
          label: Text(label, style: AppTextTheme.label),
          onPressed: onTap,
        ),
    ],
  );
}
