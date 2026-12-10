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

/// Opens the write page over the Notebook tab, sharing its cubit. True once
/// a note was saved.
Future<bool?> openNoteWritePage(
  BuildContext context, {
  DateTime Function() clock = DateTime.now,
  bool kinds = false,
}) {
  final cubit = context.read<NotebookCubit>();
  return Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: NoteWritePage(clock: clock, kinds: kinds),
      ),
    ),
  );
}

/// The whole screen for one note, opened by the Notebook tab's add button
/// (like Add Debt): the words, the mic, a calculator, and Save. Capture ឃ
/// stays: with [kinds] on, Save asks the kind and time first. Leaving
/// without saving keeps the words as the cubit's draft.
class NoteWritePage extends StatefulWidget {
  const NoteWritePage({
    this.clock = DateTime.now,
    this.kinds = false,
    super.key,
  });

  /// For tests.
  final DateTime Function() clock;

  /// `Feature.notebookKinds`: the save sheet with kind and time.
  final bool kinds;

  @override
  State<NoteWritePage> createState() => _NoteWritePageState();
}

class _NoteWritePageState extends State<NoteWritePage> {
  late final NotebookCubit _cubit = context.read<NotebookCubit>();
  late final _text = TextEditingController(text: _cubit.draft);
  final _focus = FocusNode();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(_keepDraft);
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
      );
      if (!mounted) return;
      switch (result) {
        case Ok():
          _text.clear();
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
        title: Text(l10n.notebookWriteTitle),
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
                          fieldLabel: l10n.notebookWriteTitle,
                          controller: _text,
                        ),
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
