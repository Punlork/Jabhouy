import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:jabhouy/notebook/logic/notebook_pages.dart';
import 'package:jabhouy/notebook/models/notebook_entry.dart';
import 'package:jabhouy/notebook/ui/bloc/notebook_cubit.dart';
import 'package:jabhouy/notebook/ui/views/note_write_page.dart';
import 'package:jabhouy/notebook/ui/widgets/notebook_paper.dart';
import 'package:jabhouy/notebook/ui/widgets/notebook_ruler.dart';
import 'package:jabhouy_core/jabhouy_core.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

/// The Notebook tab (layout ច, capture ឃ): one paper page at a time (swipe
/// or ‹ › for older pages; it opens on the newest), with kind chips when
/// [kinds] is on. Notes are written on their own page, from the tab's add
/// button. A viewer gets a line saying they can only read.
class NotebookView extends StatelessWidget {
  const NotebookView({
    this.clock = DateTime.now,
    this.kinds = false,
    this.pickCustomer,
    super.key,
  });

  /// For tests.
  final DateTime Function() clock;

  /// `Feature.notebookKinds`: chips, the save sheet and kind labels.
  final bool kinds;

  /// `Feature.notebookCustomer`: lets Edit change the note's customer.
  final PickNotebookCustomer? pickCustomer;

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
                  entries: state.entries,
                  today: dateOnly(clock()),
                  narrowed: state.narrowed,
                  kinds: kinds,
                  pickCustomer: pickCustomer,
                ),
              ),
              // Writing is the tab's add button (openNoteWritePage).
              if (!state.canWrite)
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

/// The paper pages side by side, each holding what fits the screen. Opens on
/// the newest; when a new page is added while the newest is showing, it
/// follows, like turning the page.
class _Pages extends StatefulWidget {
  const _Pages({
    required this.entries,
    required this.today,
    required this.narrowed,
    required this.kinds,
    this.pickCustomer,
  });

  final List<NotebookEntry> entries;
  final DateTime today;
  final bool narrowed;
  final bool kinds;
  final PickNotebookCustomer? pickCustomer;

  @override
  State<_Pages> createState() => _PagesState();
}

class _PagesState extends State<_Pages> {
  // Room on the left for the stacked page edges.
  static const _around = EdgeInsets.fromLTRB(22, 8, 16, 8);

  /// Made with the first pages, to open on the last of them.
  PageController? _controller;
  List<NotebookPage> _pages = const [];
  List<NotebookEntry>? _laidOut;
  Size? _size;
  NotebookRuler? _ruler;

  int get _last => _pages.length - 1;
  int get _showing => (_controller!.page?.round() ?? _last).clamp(0, _last);

  /// The whole screen's room. The keyboard (search) covers the foot of the
  /// page instead of shrinking it, or every letter would move the notes.
  Size _roomFor(BoxConstraints constraints) {
    final typing = View.of(context).viewInsets.bottom > 0;
    final known = _size;
    if (typing &&
        known != null &&
        known.width == constraints.maxWidth &&
        known.height > constraints.maxHeight) {
      return known;
    }
    return constraints.biggest;
  }

  void _layOut(Size size) {
    final setup = NotebookTextSetup(
      width: size.width - _around.horizontal,
      scaler: MediaQuery.textScalerOf(context),
      bold: MediaQuery.boldTextOf(context),
      kinds: widget.kinds,
      locale: Localizations.maybeLocaleOf(context),
    );
    final resized = size != _size || setup != _ruler?.setup;
    if (!resized && identical(widget.entries, _laidOut)) return;

    final ruler = (setup == _ruler?.setup ? _ruler! : NotebookRuler(setup))
      ..space =
          size.height -
          _around.vertical -
          notebookHeaderHeight(setup.scaler) -
          notebookFooterHeight(setup.scaler);
    final old = _pages;
    _ruler = ruler;
    _size = size;
    _laidOut = widget.entries;
    final pages = paginate(widget.entries, ruler);

    final controller = _controller;
    if (controller == null) {
      _pages = pages;
      _controller = PageController(initialPage: _last);
      return;
    }
    if (!controller.hasClients) {
      _pages = pages;
      return;
    }
    final showing = _showing;
    _pages = pages;
    var target = showing;
    if (showing >= old.length - 1 || showing > _last) {
      // A new page while on the newest, or a search that left fewer pages.
      target = _last;
    } else if (resized) {
      // Another text size or a turned tablet: stay on the same words.
      final first = old[showing].lines.whereType<EntryLine>().first;
      target = pageIndexForEntry(pages, first.entry.id, first.start) ?? showing;
    }
    if (target == showing) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && controller.hasClients) {
        controller.jumpToPage(target.clamp(0, _last));
      }
    });
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _go(int index) => _controller!.animateToPage(
    index,
    duration: const Duration(milliseconds: 280),
    curve: Curves.easeOut,
  );

  Future<void> _pickDay() async {
    final pages = _pages;
    final today = widget.today;
    DateTime notAfter(DateTime a, DateTime b) => a.isAfter(b) ? b : a;
    final current = pages[_showing];
    // A note dated after today (another phone's clock, a wrong time zone)
    // must not open the picker past lastDate, which throws; and firstDate
    // can never be after the day it opens on.
    final initial = notAfter(current.firstDay ?? today, today);
    final first = notAfter(pages.first.firstDay ?? today, initial);
    final day = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: today,
    );
    if (day == null || !mounted) return;
    _go(pageIndexForDay(pages, day));
  }

  void _open(NotebookEntry entry) => showNotebookEntry(
    context,
    entry,
    kinds: widget.kinds,
    pickCustomer: widget.pickCustomer,
  );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final room = _roomFor(constraints);
        _layOut(room);
        final pages = _pages;
        return ClipRect(
          child: OverflowBox(
            alignment: Alignment.topCenter,
            minHeight: room.height,
            maxHeight: room.height,
            child: PageView.builder(
              controller: _controller,
              itemCount: pages.length,
              itemBuilder: (context, i) => Padding(
                padding: _around,
                child: NotebookPaper(
                  page: pages[i],
                  pageCount: pages.length,
                  today: widget.today,
                  narrowed: widget.narrowed,
                  onPrevious: i > 0 ? () => _go(i - 1) : null,
                  onNext: i < pages.length - 1 ? () => _go(i + 1) : null,
                  onPickDay: _pickDay,
                  onOpenEntry: _open,
                  ruler: _ruler!,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The whole entry: every word, when, who, and Delete for owner and editor.
Future<void> showNotebookEntry(
  BuildContext context,
  NotebookEntry entry, {
  bool kinds = false,
  PickNotebookCustomer? pickCustomer,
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
                      // The whole write page, as for a new note: room to
                      // read, the big mic, the calculator and the customer.
                      onPressed: () async {
                        final saved = await openNoteWritePage(
                          sheet,
                          kinds: kinds,
                          pickCustomer: pickCustomer,
                          editing: entry,
                          cubit: cubit,
                        );
                        if ((saved ?? false) && sheet.mounted) {
                          Navigator.pop(sheet);
                        }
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
          if (entry.customerName case final name?) ...[
            Row(
              children: [
                const Icon(Icons.person_outline_rounded, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    name,
                    style: AppTextTheme.body.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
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
