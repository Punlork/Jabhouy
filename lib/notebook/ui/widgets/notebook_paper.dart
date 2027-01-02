import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:jabhouy/notebook/logic/notebook_pages.dart';
import 'package:jabhouy/notebook/models/notebook_entry.dart';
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
const _marginWidth = 52.0;

/// A ruled line's height at text scale 1. Fixed, not a share of the space:
/// the keyboard and the save sheet change the space, and the lines must
/// not jump. Large text makes the lines taller and the page scrolls.
const _lineHeight = 52.0;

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
/// [notebookLinesPerPage] lines with a red margin, and ‹ n / total › below.
class NotebookPaper extends StatelessWidget {
  const NotebookPaper({
    required this.page,
    required this.pageCount,
    required this.onPickDay,
    required this.onOpenEntry,
    required this.today,
    this.narrowed = false,
    this.kinds = false,
    this.onPrevious,
    this.onNext,
    super.key,
  });

  final NotebookPage page;

  /// `Feature.notebookKinds`: the kind under each note and the debt badge.
  final bool kinds;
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
                  _Header(page: page, today: today, onPickDay: onPickDay),
                  Expanded(
                    child: _Lines(
                      page: page,
                      today: today,
                      narrowed: narrowed,
                      kinds: kinds,
                      onOpenEntry: onOpenEntry,
                    ),
                  ),
                  // With the keyboard up a small phone has no room for it,
                  // and swiping still turns the page.
                  _HiddenWhileTyping(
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

/// The [notebookLinesPerPage] ruled lines, each at least [_lineHeight] tall
/// (scaled with the text); a note grows to show all its words.
/// They scroll inside the paper when the space is
/// shorter. The page opens on the newest line and goes back to it when the
/// lines change; when only the space changes (the keyboard), it keeps the
/// newest in view if it was, and otherwise stays where the user scrolled.
class _Lines extends StatefulWidget {
  const _Lines({
    required this.page,
    required this.today,
    required this.narrowed,
    required this.onOpenEntry,
    required this.kinds,
  });

  final NotebookPage page;
  final DateTime today;
  final bool narrowed;
  final ValueChanged<NotebookEntry> onOpenEntry;
  final bool kinds;

  @override
  State<_Lines> createState() => _LinesState();
}

class _LinesState extends State<_Lines> {
  final _scroll = ScrollController();

  /// What the last layout used, to tell what changed.
  double? _viewport;
  double? _rowHeight;
  int? _filled;
  int? _words;

  /// Where the newest line ended in the last layout.
  double? _newestBottom;

  /// The newest line and the column it sits in, to find where it ends now
  /// that notes have different heights.
  final _newestKey = GlobalKey();
  final _contentKey = GlobalKey();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// The row height for the text size: the fixed line, or taller when the
  /// two lines of an entry need it (Android's non-linear text scale grows
  /// small text faster than large).
  double _heightFor(TextScaler scaler) => math.max(
    scaler.scale(_lineHeight),
    // Body 15 and kind 12, both at line height 1.5, and a little air.
    (scaler.scale(15) + scaler.scale(12)) * 1.5 + 10,
  );

  /// Whether the newest line was in view in the last layout, a [viewport]
  /// tall; true before the first one, so the page opens on it.
  bool _newestWasShowing(double? viewport) {
    final bottom = _newestBottom;
    if (viewport == null || bottom == null || !_scroll.hasClients) return true;
    return bottom <= _scroll.position.pixels + viewport + 0.5;
  }

  /// Notes where the newest line ends and, when [show] is set, scrolls just
  /// enough to show its bottom.
  void _afterLayout({required bool show}) {
    if (!mounted || !_scroll.hasClients) return;
    final position = _scroll.position;
    final newest = _newestKey.currentContext?.findRenderObject() as RenderBox?;
    final content =
        _contentKey.currentContext?.findRenderObject() as RenderBox?;
    if (newest == null || content == null || !newest.attached) return;
    final newestBottom = newest
        .localToGlobal(Offset(0, newest.size.height), ancestor: content)
        .dy;
    _newestBottom = newestBottom;
    if (!show ||
        newestBottom <= position.pixels + position.viewportDimension + 0.5) {
      return;
    }
    _scroll.jumpTo(
      (newestBottom - position.viewportDimension).clamp(
        0.0,
        position.maxScrollExtent,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    final rowHeight = _heightFor(MediaQuery.textScalerOf(context));
    final rows = <Widget>[
      for (final line in page.lines)
        switch (line) {
          DayLine(:final day) => _DayRow(day: day, today: widget.today),
          EntryLine(:final entry) => _EntryRow(
            entry: entry,
            kinds: widget.kinds,
            onTap: () => widget.onOpenEntry(entry),
          ),
        },
    ];
    final blanks = notebookLinesPerPage - rows.length;
    for (var i = 0; i < blanks; i++) {
      rows.add(
        _Ruled(
          child: page.lines.isEmpty && i == 0
              ? Text(
                  widget.narrowed
                      ? context.l10n.notebookNoMatches
                      : context.l10n.notebookEmpty,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextTheme.body.copyWith(
                    color: context.tokens.placeholder,
                  ),
                )
              : null,
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = constraints.maxHeight;
        // The empty-page hint counts as the newest line.
        final filled = math.max(page.lines.length, 1);
        // An edit that adds or removes words changes a note's height.
        final words = Object.hashAll([
          for (final line in page.lines)
            if (line case EntryLine(:final entry)) entry.body,
        ]);
        final linesChanged =
            rowHeight != _rowHeight || filled != _filled || words != _words;
        if (linesChanged || viewport != _viewport) {
          final show = linesChanged || _newestWasShowing(_viewport);
          _viewport = viewport;
          _rowHeight = rowHeight;
          _filled = filled;
          _words = words;
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _afterLayout(show: show),
          );
        }
        return Scrollbar(
          controller: _scroll,
          // Shown whenever the lines scroll, so it is clear there is more.
          thumbVisibility: true,
          child: SingleChildScrollView(
            controller: _scroll,
            child: ConstrainedBox(
              // Lines from the top; plain paper below them on a tall phone.
              constraints: BoxConstraints(minHeight: viewport),
              child: Column(
                key: _contentKey,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (i, row) in rows.indexed)
                    if (i < page.lines.length && page.lines[i] is EntryLine)
                      // A note is as tall as its words, never shorter
                      // than a ruled line.
                      ConstrainedBox(
                        key: i == filled - 1 ? _newestKey : null,
                        constraints: BoxConstraints(minHeight: rowHeight),
                        child: IntrinsicHeight(child: row),
                      )
                    else
                      SizedBox(
                        key: i == filled - 1 ? _newestKey : null,
                        height: rowHeight,
                        child: row,
                      ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Hides [child] while the on-screen keyboard is up. The Scaffold takes the
/// keyboard out of the body's MediaQuery, so this asks the view itself.
class _HiddenWhileTyping extends StatefulWidget {
  const _HiddenWhileTyping({required this.child});

  final Widget child;

  @override
  State<_HiddenWhileTyping> createState() => _HiddenWhileTypingState();
}

class _HiddenWhileTypingState extends State<_HiddenWhileTyping>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => View.of(context).viewInsets.bottom > 0
      ? const SizedBox.shrink()
      : widget.child;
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
      constraints: const BoxConstraints(minHeight: 56),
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
          width: _marginWidth,
          decoration: const BoxDecoration(
            border: Border(right: BorderSide(color: _margin, width: 1.5)),
          ),
          child: margin,
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsetsDirectional.only(start: 12, end: 14),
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

/// One entry: time in the margin, all its words, then kind · writer.
class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.entry,
    required this.onTap,
    required this.kinds,
  });

  final NotebookEntry entry;
  final VoidCallback onTap;
  final bool kinds;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = context.l10n;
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
                  l10n.formatTime(entry.writtenAt).replaceFirst(' ', '\n'),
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
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            // Who it is about, first and bold, as written
                            // at the head of a line on paper.
                            if (entry.customerName case final name?)
                              TextSpan(
                                text: '$name · ',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            TextSpan(text: entry.body),
                          ],
                        ),
                        style: AppTextTheme.body.copyWith(
                          fontSize: 15,
                          // Room for Khmer vowels above and subscripts below.
                          height: 1.5,
                        ),
                      ),
                      if (entry.failed)
                        Text(
                          l10n.notebookNotSaved,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextTheme.hint.copyWith(
                            fontSize: 12,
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
                          style: AppTextTheme.hint.copyWith(
                            fontSize: 12,
                            color: t.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (kinds &&
                  entry.kind == NotebookKind.debt &&
                  entry.creditId == null) ...[
                const SizedBox(width: 8),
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
