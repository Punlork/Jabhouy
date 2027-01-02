import 'package:flutter/material.dart';
import 'package:jabhouy/notebook/logic/notebook_pages.dart';
import 'package:jabhouy/notebook/models/notebook_entry.dart';
import 'package:jabhouy/notebook/ui/widgets/notebook_ruler.dart';
import 'package:jabhouy_l10n/jabhouy_l10n.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

// Paper tones from the chosen design (my_self/jabhouy/design/notebook_ch.html).
// Only the Notebook draws paper, so they live here, not in AppTokens.
const _paper = Color(0xFFFBFAF6);
const _edge = Color(0xFFE6E4DC);
const _rule = Color(0xFFECEAE3);
const _headRule = Color(0xFFDCDAD2);
const _margin = Color(0xFFE8C4BC);
const _dayTint = Color(0xFFF3F1EA);

/// Paper is light in dark mode too, so it is drawn with the light theme:
/// dark-theme ink on this paper would be close to invisible.
final ThemeData _paperTheme = AppTheme.lightTheme;

/// The kind as the shop says it.
String notebookKindLabel(AppLocalizations l10n, NotebookKind kind) =>
    switch (kind) {
      NotebookKind.note => l10n.notebookKindNote,
      NotebookKind.debt => l10n.notebookKindDebt,
      NotebookKind.receipt => l10n.notebookKindReceipt,
      NotebookKind.supplier => l10n.notebookKindSupplier,
    };

/// `Today`, `Yesterday`, or the date.
String notebookDayLabel(AppLocalizations l10n, DateTime day, DateTime today) =>
    switch (dateOnly(today).difference(dateOnly(day)).inDays) {
      0 => l10n.creditGroupToday,
      1 => l10n.creditGroupYesterday,
      _ => l10n.formatDate(day),
    };

/// One ruled paper page (layout ច): the date button and page number on top,
/// the lines that fit with a red margin, and ‹ n / total › below.
class NotebookPaper extends StatelessWidget {
  const NotebookPaper({
    required this.page,
    required this.pageCount,
    required this.onPickDay,
    required this.onOpenEntry,
    required this.today,
    required this.ruler,
    this.narrowed = false,
    this.onPrevious,
    this.onNext,
    super.key,
  });

  final NotebookPage page;

  /// Measured [page], so it knows how tall each line is drawn.
  final NotebookRuler ruler;
  final int pageCount;

  /// Null on the first page.
  final VoidCallback? onPrevious;

  /// Null on the newest page.
  final VoidCallback? onNext;
  final VoidCallback onPickDay;
  final ValueChanged<NotebookEntry> onOpenEntry;

  /// For the Today and Yesterday labels.
  final DateTime today;

  /// A search or kind chip is on: an empty page means no match, not a
  /// new notebook.
  final bool narrowed;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: _paperTheme,
      child: DefaultTextStyle.merge(
        style: TextStyle(color: AppTokens.light.textPrimary),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: _paper,
            border: Border.all(color: _edge),
            borderRadius: BorderRadius.circular(18),
            // The older pages stacked behind, at the left edge.
            boxShadow: const [
              BoxShadow(color: Color(0xFFEEEDE7), offset: Offset(-3, 0)),
              BoxShadow(color: _edge, offset: Offset(-6, 0)),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(17),
            // Ink for the rows' taps, drawn above the paper colour.
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  SizedBox(
                    height: notebookHeaderHeight(ruler.setup.scaler),
                    child: _Header(
                      page: page,
                      today: today,
                      onPickDay: onPickDay,
                    ),
                  ),
                  Expanded(
                    child: _Lines(
                      page: page,
                      today: today,
                      narrowed: narrowed,
                      ruler: ruler,
                      onOpenEntry: onOpenEntry,
                    ),
                  ),
                  SizedBox(
                    height: notebookFooterHeight(ruler.setup.scaler),
                    child: _Footer(
                      page: page,
                      pageCount: pageCount,
                      onPrevious: onPrevious,
                      onNext: onNext,
                    ),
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

/// The page's lines, then blank ruled ones down to the foot of the paper.
/// [paginate] gave the page only what fits, so nothing scrolls, except on a
/// screen too short for even one note.
class _Lines extends StatelessWidget {
  const _Lines({
    required this.page,
    required this.today,
    required this.narrowed,
    required this.onOpenEntry,
    required this.ruler,
  });

  final NotebookPage page;
  final DateTime today;
  final bool narrowed;
  final ValueChanged<NotebookEntry> onOpenEntry;
  final NotebookRuler ruler;

  @override
  Widget build(BuildContext context) {
    final empty = page.lines.isEmpty;
    return LayoutBuilder(
      builder: (context, constraints) {
        var used = 0.0;
        final rows = <Widget>[];
        void add(double height, Widget row) {
          used += height;
          rows.add(SizedBox(height: height, child: row));
        }

        if (empty) {
          add(
            ruler.ruledHeight,
            _Ruled(
              child: Text(
                narrowed
                    ? context.l10n.notebookNoMatches
                    : context.l10n.notebookEmpty,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextTheme.body.copyWith(
                  color: context.tokens.placeholder,
                ),
              ),
            ),
          );
        }
        for (final line in page.lines) {
          switch (line) {
            case DayLine(:final day):
              add(ruler.dayHeight, _DayRow(day: day, today: today));
            case EntryLine(:final entry, :final height):
              add(
                height,
                _EntryRow(
                  line: line,
                  kinds: ruler.setup.kinds,
                  onTap: () => onOpenEntry(entry),
                ),
              );
          }
        }
        while (used + ruler.ruledHeight <= constraints.maxHeight) {
          add(ruler.ruledHeight, const _Ruled());
        }
        return SingleChildScrollView(
          physics: used <= constraints.maxHeight
              ? const NeverScrollableScrollPhysics()
              : null,
          child: Column(children: rows),
        );
      },
    );
  }
}

/// The date button (opens the calendar) and the page number.
class _Header extends StatelessWidget {
  const _Header({
    required this.page,
    required this.today,
    required this.onPickDay,
  });

  final NotebookPage page;
  final DateTime today;
  final VoidCallback onPickDay;

  String _range(AppLocalizations l10n) {
    final first = page.firstDay;
    final last = page.lastDay;
    if (first == null || last == null) return l10n.formatDate(today);
    if (first == last) return l10n.formatDate(first);
    if (first.year == last.year && first.month == last.month) {
      return '${first.day} – ${l10n.formatDate(last)}';
    }
    return '${l10n.formatDate(first)} – ${l10n.formatDate(last)}';
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsetsDirectional.only(start: 8, end: 18),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _headRule)),
      ),
      child: Row(
        children: [
          // 48 to tap, a 40 pill to look at; both grow with the text.
          // Two thirds of the row at most, so the page number still fits.
          Expanded(
            flex: 2,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Semantics(
                hint: l10n.creditPickDate,
                child: InkWell(
                  onTap: onPickDay,
                  borderRadius: BorderRadius.circular(24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Center(
                      widthFactor: 1,
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 40),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: t.surfaceMuted,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.calendar_today_outlined,
                              size: 16,
                              color: t.textPrimary,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                _range(l10n),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextTheme.label.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              l10n.notebookPage(page.number),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: AppTextTheme.hint.copyWith(color: t.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}

/// A ruled line: the red margin on the left, [margin] inside it.
class _Ruled extends StatelessWidget {
  const _Ruled({this.child, this.margin, this.color});

  final Widget? child;
  final Widget? margin;
  final Color? color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      border: const Border(bottom: BorderSide(color: _rule)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: notebookMarginWidth,
          decoration: const BoxDecoration(
            border: Border(right: BorderSide(color: _margin, width: 1.5)),
          ),
          child: margin,
        ),
        Expanded(
          child: Padding(
            padding: notebookLinePadding,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: child,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Where a new day starts: tinted, like the date written on paper.
class _DayRow extends StatelessWidget {
  const _DayRow({required this.day, required this.today});

  final DateTime day;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final label = notebookDayLabel(l10n, day, today);
    final named = label != l10n.formatDate(day);
    return _Ruled(
      color: _dayTint,
      child: Row(
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextTheme.label.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (named) ...[
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                l10n.formatDate(day),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextTheme.hint.copyWith(
                  color: context.tokens.textMuted,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One entry, or its part on this page: time in the margin, the words, then
/// kind · writer, or an arrow when it goes on on the next page.
class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.line,
    required this.onTap,
    required this.kinds,
  });

  final EntryLine line;
  final VoidCallback onTap;
  final bool kinds;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
    final entry = line.entry;
    final writer = entry.authorName;
    // One announcement: time, words, kind and writer.
    return MergeSemantics(
      child: InkWell(
        onTap: onTap,
        child: _Ruled(
          margin: Padding(
            padding: const EdgeInsets.only(top: 7, left: 2, right: 2),
            child: Align(
              alignment: Alignment.topCenter,
              // Large text shrinks the time to the margin, not past it.
              // 12-hour like the rest of the app: 7:25 over PM (or យប់),
              // two lines so it fits the narrow margin.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  line.continued
                      ? '…'
                      : l10n
                            .formatTime(entry.writtenAt)
                            .replaceFirst(' ', '\n'),
                  textAlign: TextAlign.center,
                  style: AppTextTheme.hint.copyWith(
                    fontSize: 12.5,
                    height: 1.15,
                    color: t.textMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                flex: 2,
                child: Padding(
                  // Air above and below a note that runs to several lines.
                  padding: const EdgeInsets.symmetric(
                    vertical: notebookNoteAir,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        entry.pageSpan(line.start, line.end),
                        style: notebookNoteStyle,
                        strutStyle: notebookNoteStrut,
                      ),
                      if (line.continues)
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: Icon(
                            Icons.arrow_forward_rounded,
                            size: 16,
                            color: t.textMuted,
                            semanticLabel: l10n.notebookNextPage,
                          ),
                        )
                      else if (entry.failed)
                        Text(
                          l10n.notebookNotSaved,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          strutStyle: notebookMetaStrut,
                          style: notebookMetaStyle.copyWith(
                            color: t.dangerText,
                            fontWeight: FontWeight.w600,
                          ),
                        )
                      else if (kinds || (writer != null && writer.isNotEmpty))
                        Text(
                          [
                            if (kinds) notebookKindLabel(l10n, entry.kind),
                            if (writer != null && writer.isNotEmpty) writer,
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          strutStyle: notebookMetaStrut,
                          style: notebookMetaStyle.copyWith(color: t.textMuted),
                        ),
                    ],
                  ),
                ),
              ),
              if (entry.showsNotTracked(kinds: kinds)) ...[
                const SizedBox(width: notebookBadgeGap),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: t.surfaceMuted,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      l10n.notebookNotTracked,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextTheme.hint.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: t.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// ‹ n / total ›: for anyone who does not swipe.
class _Footer extends StatelessWidget {
  const _Footer({
    required this.page,
    required this.pageCount,
    required this.onPrevious,
    required this.onNext,
  });

  final NotebookPage page;
  final int pageCount;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: _headRule)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _Arrow(
            icon: Icons.chevron_left_rounded,
            tooltip: l10n.notebookPreviousPage,
            onTap: onPrevious,
          ),
          Flexible(
            child: Semantics(
              // "Page 3", not "3 slash 9".
              label: l10n.notebookPage(page.number),
              excludeSemantics: true,
              child: Text(
                '${page.number} / $pageCount',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextTheme.label.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ),
          _Arrow(
            icon: Icons.chevron_right_rounded,
            tooltip: l10n.notebookNextPage,
            onTap: onNext,
          ),
        ],
      ),
    );
  }
}

/// A 48 round button; faded and inert when [onTap] is null.
class _Arrow extends StatelessWidget {
  const _Arrow({required this.icon, required this.tooltip, this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final enabled = onTap != null;
    return IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      icon: Icon(icon),
      iconSize: 26,
      style: IconButton.styleFrom(
        fixedSize: const Size.square(48),
        backgroundColor: enabled ? t.surfaceMuted : Colors.transparent,
        foregroundColor: t.textPrimary,
        disabledForegroundColor: t.textMuted.withValues(alpha: 0.5),
      ),
    );
  }
}
