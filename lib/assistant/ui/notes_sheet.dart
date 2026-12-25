import 'package:flutter/material.dart';
import 'package:jabhouy/notebook/notebook.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_shop/jabhouy_shop.dart' show normalizeSearch;
import 'package:jabhouy_ui/jabhouy_ui.dart';

/// The notes about a customer and with [words] in them, newest first. When
/// none has both, those with either; with nothing said, all of them.
List<NotebookEntry> findNotes(
  List<NotebookEntry> all,
  String words, {
  String? customerId,
}) {
  // Khmer is typed with and without spaces between words.
  String plain(String s) => normalizeSearch(s).replaceAll(RegExp(r'\s'), '');
  final find = plain(words);
  bool says(NotebookEntry e) =>
      plain(e.body).contains(find) || plain(e.customerName ?? '') == find;
  bool about(NotebookEntry e) => e.customerId == customerId;
  final newest = [...all]..sort((a, b) => b.writtenAt.compareTo(a.writtenAt));
  if (find.isEmpty && customerId == null) return newest;
  final both = [
    for (final e in newest)
      if ((find.isEmpty || says(e)) && (customerId == null || about(e))) e,
  ];
  if (both.isNotEmpty || find.isEmpty || customerId == null) return both;
  return [
    for (final e in newest)
      if (says(e) || about(e)) e,
  ];
}

/// Shows [notes]; with [choose], a tap returns one.
Future<NotebookEntry?> showNotesSheet(
  BuildContext context, {
  required String title,
  required List<NotebookEntry> notes,
  bool choose = false,
}) => showAppSheet<NotebookEntry>(
  context,
  builder: (_, controller) => NotesSheet(
    title: title,
    notes: notes,
    choose: choose,
    scrollController: controller,
  ),
);

class NotesSheet extends StatelessWidget {
  const NotesSheet({
    required this.title,
    required this.notes,
    this.choose = false,
    this.scrollController,
    super.key,
  });

  final String title;
  final List<NotebookEntry> notes;
  final bool choose;
  final ScrollController? scrollController;

  /// Enough to find one; the Notebook tab has the search.
  static const _most = 50;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final t = context.tokens;
    return AppSheet(
      scrollController: scrollController,
      title: title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final note in notes.take(_most))
            InkWell(
              onTap: choose ? () => Navigator.pop(context, note) : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      note.body,
                      style: AppTextTheme.body.copyWith(
                        color: t.textPrimary,
                        height: 1.5,
                      ),
                    ),
                    Text(
                      [
                        l10n.formatDate(note.writtenAt),
                        ?note.customerName,
                      ].join(' · '),
                      style: AppTextTheme.hint.copyWith(color: t.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
