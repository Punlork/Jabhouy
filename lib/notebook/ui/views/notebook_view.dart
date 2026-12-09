import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:jabhouy/notebook/data/notebook_repository.dart';
import 'package:jabhouy/notebook/logic/notebook_pages.dart';
import 'package:jabhouy/notebook/models/notebook_entry.dart';
import 'package:jabhouy/notebook/ui/bloc/notebook_cubit.dart';
import 'package:jabhouy/notebook/ui/widgets/notebook_paper.dart';
import 'package:jabhouy/notebook/ui/widgets/notebook_save_sheet.dart';
import 'package:jabhouy/notebook/ui/widgets/utf16_length_formatter.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

/// The Notebook tab (layout ច, capture ឃ): one paper page at a time (swipe
/// or ‹ › for older pages; it opens on the newest) and the write bar, with
/// kind chips when [kinds] is on. A viewer gets a line saying they can only
/// read.
class NotebookView extends StatelessWidget {
  const NotebookView({
    this.clock = DateTime.now,
    this.kinds = false,
    super.key,
  });

  /// For tests.
  final DateTime Function() clock;

  /// `Feature.notebookKinds`: chips, the save sheet and kind labels.
  final bool kinds;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<NotebookCubit, NotebookState>(
      builder: (context, state) {
        final cubit = context.read<NotebookCubit>();
        if (state.failed) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: TextButton.icon(
                onPressed: cubit.retry,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(
                  l10n.notebookLoadFailed,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }
        if (state.loading) {
          return const Center(child: CircularProgressIndicator());
        }
        return Padding(
          // The tab sits behind the floating bottom bar.
          padding: EdgeInsets.only(
            bottom: MediaQuery.paddingOf(context).bottom,
          ),
          child: Column(
            children: [
              const SizedBox(height: 4),
              if (kinds)
                FilterChips(
                  items: [
                    FilterChipItem(
                      label: l10n.all,
                      selected: state.kind == null,
                      onTap: () => cubit.filter(null),
                    ),
                    for (final kind in NotebookKind.values)
                      FilterChipItem(
                        label: notebookKindLabel(l10n, kind),
                        selected: state.kind == kind,
                        onTap: () => cubit.filter(kind),
                      ),
                  ],
                ),
              Expanded(
                child: _Pages(
                  pages: state.pages,
                  today: dateOnly(clock()),
                  narrowed: state.narrowed,
                  kinds: kinds,
                ),
              ),
              if (state.canWrite)
                _WriteBar(clock: clock, kinds: kinds)
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Text(
                    l10n.notebookViewerReadOnly,
                    textAlign: TextAlign.center,
                    style: AppTextTheme.hint.copyWith(
                      color: context.tokens.textMuted,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// The paper pages side by side. Opens on the newest; when a new page is
/// added while the newest is showing, it follows, like turning the page.
class _Pages extends StatefulWidget {
  const _Pages({
    required this.pages,
    required this.today,
    required this.narrowed,
    required this.kinds,
  });

  final List<NotebookPage> pages;
  final DateTime today;
  final bool narrowed;
  final bool kinds;

  @override
  State<_Pages> createState() => _PagesState();
}

class _PagesState extends State<_Pages> {
  late final PageController _controller = PageController(initialPage: _last);

  int get _last => widget.pages.length - 1;

  @override
  void didUpdateWidget(_Pages old) {
    super.didUpdateWidget(old);
    if (!_controller.hasClients) return;
    final showing = _controller.page?.round() ?? 0;
    final wasOnNewest = showing >= old.pages.length - 1;
    // A new page while on the newest, or a chip that left fewer pages.
    if ((widget.pages.length != old.pages.length && wasOnNewest) ||
        showing > _last) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_controller.hasClients) _controller.jumpToPage(_last);
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _go(int index) => _controller.animateToPage(
    index,
    duration: const Duration(milliseconds: 280),
    curve: Curves.easeOut,
  );

  Future<void> _pickDay() async {
    final pages = widget.pages;
    final first = pages.first.firstDay ?? widget.today;
    final current = pages[_controller.page?.round() ?? _last];
    final day = await showDatePicker(
      context: context,
      initialDate: current.firstDay ?? widget.today,
      firstDate: first.isBefore(widget.today) ? first : widget.today,
      lastDate: widget.today,
    );
    if (day == null || !mounted) return;
    _go(pageIndexForDay(pages, day));
  }

  void _open(NotebookEntry entry) =>
      showNotebookEntry(context, entry, kinds: widget.kinds);

  @override
  Widget build(BuildContext context) {
    final pages = widget.pages;
    return PageView.builder(
      controller: _controller,
      itemCount: pages.length,
      itemBuilder: (context, i) => Padding(
        // Room on the left for the stacked page edges.
        padding: const EdgeInsets.fromLTRB(22, 8, 16, 8),
        child: NotebookPaper(
          page: pages[i],
          pageCount: pages.length,
          today: widget.today,
          narrowed: widget.narrowed,
          onPrevious: i > 0 ? () => _go(i - 1) : null,
          onNext: i < pages.length - 1 ? () => _go(i + 1) : null,
          onPickDay: _pickDay,
          onOpenEntry: _open,
          kinds: widget.kinds,
        ),
      ),
    );
  }
}

/// Type (or dictate), tap ✓. With kinds on, the save sheet then asks the
/// kind (capture ឃ); off, ✓ saves a plain note written now. What is typed
/// lives in the cubit too, so leaving the tab does not lose it.
class _WriteBar extends StatefulWidget {
  const _WriteBar({required this.clock, required this.kinds});

  final DateTime Function() clock;
  final bool kinds;

  @override
  State<_WriteBar> createState() => _WriteBarState();
}

class _WriteBarState extends State<_WriteBar> {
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

  Future<void> _save() async {
    final text = _text.text.trim();
    // Set before the sheet opens, so a second tap cannot open another.
    if (text.isEmpty || _saving) return;
    setState(() => _saving = true);
    // Closed now, the keyboard does not come back when the sheet closes.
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
        case Err(:final error):
          showErrorSnackBar(context, error.message);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.surface,
        border: Border(top: BorderSide(color: t.dividerStrong)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: ValueListenableBuilder<TextEditingValue>(
          valueListenable: _text,
          builder: (context, value, _) {
            final empty = value.text.trim().isEmpty;
            final length = value.text.length;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: _text,
                    focusNode: _focus,
                    minLines: 1,
                    maxLines: 4,
                    // UTF-16 units, as the repository counts (not
                    // maxLength, which counts letters).
                    inputFormatters: const [
                      Utf16LengthLimitingFormatter(notebookMaxLength),
                    ],
                    // Count only near the limit, in the same units.
                    buildCounter:
                        (
                          _, {
                          required currentLength,
                          required isFocused,
                          maxLength,
                        }) => length > notebookMaxLength - 200
                        ? Text('$length/$notebookMaxLength')
                        : null,
                    textInputAction: TextInputAction.newline,
                    style: AppTextTheme.body,
                    decoration: InputDecoration(
                      hintText: context.l10n.notebookWriteHint,
                      // Draws nothing when Feature.voiceInput is off.
                      suffixIcon: MicButton(
                        fieldLabel: context.l10n.notebookWriteHint,
                        controller: _text,
                      ),
                      filled: true,
                      fillColor: t.bg,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 13,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _saving || empty ? null : _save,
                  tooltip: context.l10n.save,
                  icon: const Icon(Icons.check_rounded),
                  style: IconButton.styleFrom(
                    fixedSize: const Size.square(48),
                    backgroundColor: t.textPrimary,
                    foregroundColor: t.onPrimary,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The whole entry: every word, when, who, and Delete for owner and editor.
Future<void> showNotebookEntry(
  BuildContext context,
  NotebookEntry entry, {
  bool kinds = false,
}) {
  final cubit = context.read<NotebookCubit>();
  final l10n = context.l10n;
  final t = context.tokens;
  final writer = entry.authorName;
  return showFitSheet<void>(
    context,
    builder: (sheet) => AppSheet(
      fit: true,
      title: notebookKindLabel(l10n, kinds ? entry.kind : NotebookKind.note),
      footer: cubit.state.canWrite
          ? SizedBox(
              height: AppSizes.buttonHeight,
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final words = await _editWords(sheet, entry.body);
                        if (words == null || !sheet.mounted) return;
                        final result = await cubit.edit(entry.id, words);
                        if (!sheet.mounted) return;
                        if (result case Err(:final error)) {
                          showErrorSnackBar(sheet, error.message);
                          return;
                        }
                        Navigator.pop(sheet);
                      },
                      icon: const Icon(Icons.edit_outlined),
                      label: Text(l10n.edit),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        if (!await _confirmDelete(sheet)) return;
                        if (!sheet.mounted || !context.mounted) return;
                        Navigator.pop(sheet);
                        await _deleteWithUndo(context, cubit, entry.id);
                      },
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        color: t.dangerText,
                      ),
                      label: Text(
                        l10n.delete,
                        style: TextStyle(color: t.dangerText),
                      ),
                    ),
                  ),
                ],
              ),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (entry.failed) ...[
            _NotSaved(entry: entry, cubit: cubit, sheet: sheet),
            const SizedBox(height: 12),
          ],
          SelectableText(entry.body, style: AppTextTheme.body),
          const SizedBox(height: 12),
          Text(
            [
              '${l10n.formatDate(entry.writtenAt)} ${l10n.formatTime(entry.writtenAt)}',
              if (writer != null && writer.isNotEmpty) writer,
            ].join(' · '),
            style: AppTextTheme.hint.copyWith(color: t.textMuted),
          ),
          // A record of who changed someone else's note.
          if (entry.changedByOther && entry.updatedAt != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                [
                  l10n.notebookChangedBy(
                    entry.editorName ?? l10n.notebookKindNote,
                  ),
                  '${l10n.formatDate(entry.updatedAt!)} ${l10n.formatTime(entry.updatedAt!)}',
                ].join(' · '),
                style: AppTextTheme.hint.copyWith(color: t.textMuted),
              ),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

/// "Not saved yet", why, and Try again (closes the sheet; the row turns
/// back to normal once the shop takes it).
class _NotSaved extends StatelessWidget {
  const _NotSaved({
    required this.entry,
    required this.cubit,
    required this.sheet,
  });

  final NotebookEntry entry;
  final NotebookCubit cubit;
  final BuildContext sheet;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = context.tokens;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        child: Row(
          children: [
            Icon(Icons.error_outline_rounded, color: t.dangerText, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.notebookNotSaved,
                    style: AppTextTheme.body.copyWith(
                      color: t.dangerText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    l10n.notebookNotSavedHint,
                    style: AppTextTheme.hint.copyWith(color: t.textMuted),
                  ),
                ],
              ),
            ),
            if (cubit.state.canWrite)
              TextButton(
                onPressed: () async {
                  final result = await cubit.retrySave(entry.id);
                  if (!sheet.mounted) return;
                  if (result case Err(:final error)) {
                    showErrorSnackBar(sheet, error.message);
                    return;
                  }
                  Navigator.pop(sheet);
                },
                child: Text(l10n.notebookRetry),
              ),
          ],
        ),
      ),
    );
  }
}

/// The note's words to change, with the same limit and mic as the write
/// bar; null for Cancel.
Future<String?> _editWords(BuildContext context, String body) =>
    showDialog<String>(
      context: context,
      builder: (dialog) => _EditDialog(body: body),
    );

class _EditDialog extends StatefulWidget {
  const _EditDialog({required this.body});

  final String body;

  @override
  State<_EditDialog> createState() => _EditDialogState();
}

class _EditDialogState extends State<_EditDialog> {
  late final _text = TextEditingController(text: widget.body);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.notebookEditTitle),
      content: TextField(
        controller: _text,
        autofocus: true,
        minLines: 3,
        maxLines: 8,
        inputFormatters: const [
          Utf16LengthLimitingFormatter(notebookMaxLength),
        ],
        textInputAction: TextInputAction.newline,
        style: AppTextTheme.body,
        decoration: InputDecoration(
          suffixIcon: MicButton(
            fieldLabel: l10n.notebookEditTitle,
            controller: _text,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _text,
          builder: (context, value, _) => TextButton(
            onPressed: value.text.trim().isEmpty
                ? null
                : () => Navigator.pop(context, value.text),
            child: Text(l10n.save),
          ),
        ),
      ],
    );
  }
}

/// "Delete this note?" with Cancel and Delete; true only for Delete.
Future<bool> _confirmDelete(BuildContext context) async {
  final l10n = context.l10n;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(l10n.notebookDeleteConfirm),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialog, true),
          child: Text(
            l10n.delete,
            style: TextStyle(color: dialog.tokens.dangerText),
          ),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// Deletes, then offers Undo for a while; either failing says so.
Future<void> _deleteWithUndo(
  BuildContext context,
  NotebookCubit cubit,
  String id,
) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  final result = await cubit.delete(id);
  if (!context.mounted) return;
  if (result case Err(:final error)) {
    showErrorSnackBar(context, error.message);
    return;
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(l10n.notebookDeleted),
        behavior: SnackBarBehavior.floating,
        // Longer than the default: time to read it and reach Undo.
        duration: const Duration(seconds: 8),
        persist: false,
        action: SnackBarAction(
          label: l10n.notebookUndo,
          onPressed: () async {
            final undone = await cubit.restore(id);
            if (undone case Err(:final error) when context.mounted) {
              showErrorSnackBar(context, error.message);
            }
          },
        ),
      ),
    );
}
