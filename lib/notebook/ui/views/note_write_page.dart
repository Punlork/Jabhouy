import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:jabhouy/notebook/data/notebook_repository.dart';
import 'package:jabhouy/notebook/models/notebook_entry.dart';
import 'package:jabhouy/notebook/ui/bloc/notebook_cubit.dart';
import 'package:jabhouy/notebook/ui/widgets/notebook_save_sheet.dart';
import 'package:jabhouy/notebook/ui/widgets/utf16_length_formatter.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

/// Picks a customer for a note (Add Debt's picker); null when closed.
typedef PickNotebookCustomer = Future<NotebookCustomer?> Function(
  BuildContext context,
  String? selectedId,
);

/// Opens the write page over the Notebook tab, sharing its cubit; with
/// [editing], the same page changes that note. True once a note was saved.
/// Pass [cubit] from a sheet or dialog, whose route has no NotebookCubit.
Future<bool?> openNoteWritePage(
  BuildContext context, {
  DateTime Function() clock = DateTime.now,
  bool kinds = false,
  PickNotebookCustomer? pickCustomer,
  NotebookEntry? editing,
  NotebookCubit? cubit,
}) {
  final notebook = cubit ?? context.read<NotebookCubit>();
  return Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => BlocProvider.value(
        value: notebook,
        child: NoteWritePage(
          clock: clock,
          kinds: kinds,
          pickCustomer: pickCustomer,
          editing: editing,
        ),
      ),
    ),
  );
}

/// The whole screen for one note, opened by the Notebook tab's add button
/// (like Add Debt): the words, the mic, a calculator, and Save. Capture ឃ
/// stays: with [kinds] on, Save asks the kind and time first. Leaving
/// without saving keeps the words as the cubit's draft.
///
/// With [editing], the page opens on that note's words and customer, and
/// Save changes the note in place (no kind sheet, no draft).
class NoteWritePage extends StatefulWidget {
  const NoteWritePage({
    this.clock = DateTime.now,
    this.kinds = false,
    this.pickCustomer,
    this.editing,
    this.words,
    super.key,
  });

  /// For tests.
  final DateTime Function() clock;

  /// `Feature.notebookKinds`: the save sheet with kind and time.
  final bool kinds;

  /// `Feature.notebookCustomer`: null hides the customer button.
  final PickNotebookCustomer? pickCustomer;

  /// The note being changed; null writes a new one.
  final NotebookEntry? editing;

  /// New words for [editing], filled in but not saved.
  final String? words;

  @override
  State<NoteWritePage> createState() => _NoteWritePageState();
}

class _NoteWritePageState extends State<NoteWritePage> {
  late final NotebookCubit _cubit = context.read<NotebookCubit>();
  late final NotebookEntry? _editing = widget.editing;
  late final _text = TextEditingController(
    text: _editing == null ? _cubit.draft : widget.words ?? _editing.body,
  );
  final _focus = FocusNode();
  bool _saving = false;
  late NotebookCustomer? _customer = _startCustomer();

  NotebookCustomer? _startCustomer() {
    final editing = _editing;
    if (editing == null) return _cubit.draftCustomer;
    final id = editing.customerId;
    if (id == null) return null;
    // A customer this phone hasn't synced yet still shows, by id.
    return (id: id, name: editing.customerName ?? '…');
  }

  void _setCustomer(NotebookCustomer? customer) {
    _customer = customer;
    // The draft is for new notes only.
    if (_editing == null) _cubit.draftCustomer = customer;
  }

  Future<void> _pickCustomer() async {
    _focus.unfocus();
    final picked = await widget.pickCustomer!(context, _customer?.id);
    if (picked == null || !mounted) return;
    setState(() => _setCustomer(picked));
  }

  void _clearCustomer() => setState(() => _setCustomer(null));

  @override
  void initState() {
    super.initState();
    if (_editing == null) _text.addListener(_keepDraft);
  }

  @override
  void dispose() {
    _text
      ..removeListener(_keepDraft)
      ..dispose();
    _focus.dispose();
    super.dispose();
  }

  void _keepDraft() => _cubit.draft = _text.text;

  /// The sum goes in at the cursor with its answer, as on paper:
  /// `60,000×2+3,200 = 123,200`; a plain number goes in alone.
  Future<void> _calculate() async {
    _focus.unfocus();
    final result = await showCalculatorSheet(context);
    if (result == null || !mounted) return;
    final answer = formatCalc(result.value);
    final hasSum = result.expression.split('').any(calcOperators.contains);
    _text.value = insertDictation(
      _text.value,
      hasSum ? '${result.expression} = $answer' : answer,
    );
  }

  Future<void> _save() async {
    final text = _text.text.trim();
    // Set before the sheet opens, so a second tap cannot open another.
    if (text.isEmpty || _saving) return;
    setState(() => _saving = true);
    _focus.unfocus();
    try {
      if (_editing case final entry?) {
        final result = await _cubit.edit(
          entry.id,
          text,
          // Only when the button is shown: otherwise the customer stays.
          changeCustomer: widget.pickCustomer != null,
          customerId: _customer?.id,
        );
        if (!mounted) return;
        switch (result) {
          case Ok():
            Navigator.of(context).pop(true);
          case Err(:final error):
            showErrorSnackBar(context, error.message);
        }
        return;
      }
      final draft = widget.kinds
          ? await showNotebookSaveSheet(
              context,
              text: text,
              now: widget.clock(),
            )
          : (kind: NotebookKind.note, pinned: false, writtenAt: widget.clock());
      if (draft == null || !mounted) return;
      final result = await _cubit.write(
        body: text,
        kind: draft.kind,
        pinned: draft.pinned,
        writtenAt: draft.writtenAt,
        customerId: _customer?.id,
      );
      if (!mounted) return;
      switch (result) {
        case Ok():
          _text.clear();
          _cubit.draftCustomer = null;
          Navigator.of(context).pop(true);
        case Err(:final error):
          showErrorSnackBar(context, error.message);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = context.tokens;
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        centerTitle: false,
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Text(
          _editing == null ? l10n.notebookWriteTitle : l10n.notebookEditTitle,
        ),
      ),
      // In the body, not bottomNavigationBar: the keyboard would hide Save.
      body: SafeArea(
        top: false,
        child: ContentWidth.form(
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: _text,
            builder: (context, value, _) {
              final empty = value.text.trim().isEmpty;
              final length = value.text.length;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.pickCustomer != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                      child: _CustomerButton(
                        customer: _customer,
                        onPick: _saving ? null : _pickCustomer,
                        onClear: _saving ? null : _clearCustomer,
                      ),
                    ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                      child: TextField(
                        controller: _text,
                        focusNode: _focus,
                        autofocus: true,
                        expands: true,
                        maxLines: null,
                        textAlignVertical: TextAlignVertical.top,
                        // UTF-16 units, as the repository counts (not
                        // maxLength, which counts letters).
                        inputFormatters: const [
                          Utf16LengthLimitingFormatter(notebookMaxLength),
                        ],
                        textInputAction: TextInputAction.newline,
                        style: AppTextTheme.body,
                        decoration: InputDecoration(
                          hintText: l10n.notebookWriteHint,
                        ),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.fromLTRB(12, 8, 20, 12),
                    decoration: BoxDecoration(
                      color: t.bg,
                      border: Border(top: BorderSide(color: t.dividerStrong)),
                    ),
                    child: Row(
                      children: [
                        // Draws nothing when Feature.voiceInput is off.
                        MicButton(
                          fieldLabel: _editing == null
                              ? l10n.notebookWriteTitle
                              : l10n.notebookEditTitle,
                          controller: _text,
                          big: true,
                          maxLength: notebookMaxLength,
                        ),
                        const SizedBox(width: 4),
                        CalculatorButton(
                          onPressed: _saving ? null : _calculate,
                        ),
                        const SizedBox(width: 8),
                        // Save and the counter shrink before they overflow
                        // (320 px wide, Khmer, text at 2x).
                        Expanded(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              // Count only near the limit, in the same units.
                              if (length > notebookMaxLength - 200)
                                Flexible(
                                  child: Text(
                                    '$length/$notebookMaxLength',
                                    maxLines: 1,
                                    overflow: TextOverflow.fade,
                                    softWrap: false,
                                    style: AppTextTheme.hint.copyWith(
                                      color: t.textMuted,
                                    ),
                                  ),
                                ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: SizedBox(
                                  height: AppSizes.buttonHeight,
                                  child: FilledButton(
                                    onPressed: _saving || empty ? null : _save,
                                    child: Text(
                                      l10n.save,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// "Customer (optional)" until one is picked, then their name with ✕.
class _CustomerButton extends StatelessWidget {
  const _CustomerButton({
    required this.customer,
    required this.onPick,
    required this.onClear,
  });

  final NotebookCustomer? customer;
  final VoidCallback? onPick;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = context.tokens;
    final picked = customer;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Material(
        color: picked == null ? t.surface : t.surfaceMuted,
        shape: StadiumBorder(side: BorderSide(color: t.border)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onPick,
          child: ConstrainedBox(
            // A thumb-sized target, also at large text.
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                start: 14,
                end: picked == null ? 16 : 4,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.person_outline_rounded,
                    size: 20,
                    color: t.textPrimary,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      picked?.name ?? l10n.notebookCustomer,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextTheme.body.copyWith(
                        fontWeight: picked == null
                            ? FontWeight.w400
                            : FontWeight.w700,
                        color: picked == null ? t.textMuted : t.textPrimary,
                      ),
                    ),
                  ),
                  if (picked != null)
                    IconButton(
                      onPressed: onClear,
                      tooltip: MaterialLocalizations.of(context)
                          .deleteButtonTooltip,
                      icon: Icon(Icons.close_rounded, color: t.textMuted),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
