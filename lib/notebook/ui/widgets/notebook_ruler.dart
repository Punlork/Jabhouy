import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:jabhouy/notebook/logic/notebook_pages.dart';
import 'package:jabhouy/notebook/models/notebook_entry.dart';
import 'package:jabhouy_ui/jabhouy_ui.dart';

/// The red margin's width.
const notebookMarginWidth = 52.0;

/// Left and right of the words on a line.
const notebookLinePadding = EdgeInsets.only(left: 12, right: 14);

/// Above and below a note's words.
const notebookNoteAir = 6.0;

/// Between the words and the "Not in Credit yet" badge.
const notebookBadgeGap = 8.0;

/// A ruled line's height at text scale 1; large text makes it taller.
const _lineHeight = 52.0;

/// A note's words. Complete (`inherit: false`), so they measure the same here
/// as they draw on the paper.
final notebookNoteStyle = AppTextTheme.body.copyWith(
  inherit: false,
  fontSize: 15,
  // Room for Khmer vowels above and subscripts below.
  height: 1.5,
  letterSpacing: 0.25,
  color: AppTokens.light.textPrimary,
  textBaseline: TextBaseline.alphabetic,
);

/// The kind, writer or "Not saved yet" under a note.
final notebookMetaStyle = AppTextTheme.hint.copyWith(fontSize: 12);

/// Every line equally tall, whatever mix of Khmer, Latin and emoji is on it.
final notebookNoteStrut = StrutStyle.fromTextStyle(
  notebookNoteStyle,
  forceStrutHeight: true,
);
final notebookMetaStrut = StrutStyle.fromTextStyle(
  notebookMetaStyle,
  forceStrutHeight: true,
);

/// What a note says on the page: its customer first, then its words.
extension NotebookPageText on NotebookEntry {
  String get _head => switch (customerName) {
    final name? => '$name · ',
    null => '',
  };

  String get pageText => '$_head$body';

  /// [pageText] from [start] to [end], the customer in bold as written at the
  /// head of a line on paper.
  TextSpan pageSpan([int start = 0, int? end]) {
    final text = pageText;
    var stop = end ?? text.length;
    // The line break the page was turned at would draw an empty line.
    if (end != null && stop > start && text[stop - 1] == '\n') stop--;
    final head = _head.length.clamp(start, stop);
    return TextSpan(
      children: [
        if (head > start)
          TextSpan(
            text: text.substring(start, head),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        TextSpan(text: text.substring(head, stop)),
      ],
    );
  }

  /// Shown with a "Not in Credit yet" badge, when kinds are on.
  bool showsNotTracked({required bool kinds}) =>
      kinds && kind == NotebookKind.debt && creditId == null;
}

/// What a note's height depends on besides its words.
@immutable
class NotebookTextSetup {
  const NotebookTextSetup({
    required this.width,
    required this.scaler,
    required this.bold,
    required this.kinds,
    this.locale,
  });

  /// The paper's width.
  final double width;
  final TextScaler scaler;

  /// The phone's Bold text setting.
  final bool bold;
  final bool kinds;
  final Locale? locale;

  @override
  bool operator ==(Object other) =>
      other is NotebookTextSetup &&
      other.width == width &&
      other.scaler == scaler &&
      other.bold == bold &&
      other.kinds == kinds &&
      other.locale == locale;

  @override
  int get hashCode => Object.hash(width, scaler, bold, kinds, locale);
}

/// The header (date, page number) and footer (‹ n / total ›) heights. Fixed
/// for a text size, so the room for lines is known before a page is built.
double notebookHeaderHeight(TextScaler scaler) =>
    math.max(56, _labelHeight(scaler) + 9).ceilToDouble();
double notebookFooterHeight(TextScaler scaler) =>
    math.max(48, _labelHeight(scaler)).ceilToDouble() + 13;
double _labelHeight(TextScaler scaler) => scaler.scale(15) * 1.5 + 2;

/// Measures notes with the style they are drawn in. Remembers each one, so
/// laying the pages out again costs only the notes that changed.
class NotebookRuler implements PageRuler {
  NotebookRuler(this.setup);

  final NotebookTextSetup setup;

  final _lines = <String, (String, double, int)>{};

  /// The room for lines on the paper.
  double space = 0;

  /// At least a day line and a few words, even where the screen has no room
  /// for them (the page then scrolls, as the last resort).
  @override
  double get pageHeight =>
      math.max(space, dayHeight + _padding + _textLine + _metaLine);

  /// A ruled line: the fixed height, or taller when the two lines of an entry
  /// need it (Android's non-linear text scale grows small text faster).
  late final double ruledHeight = math.max(
    setup.scaler.scale(_lineHeight),
    _textLine + _metaLine + _padding,
  );

  /// As tall as a ruled line, but only as tall as its words on a page too
  /// short to spare that.
  @override
  double get dayHeight => space >= ruledHeight * 3
      ? ruledHeight
      : math.min(ruledHeight, _labelHeight(setup.scaler) + _padding);

  // One over for the rule under the line and rounding.
  static const _padding = notebookNoteAir * 2 + 1;

  late final double _textLine = _measure(
    const TextSpan(text: 'x'),
    notebookNoteStyle,
    notebookNoteStrut,
    double.infinity,
    (painter) => painter.height,
  );
  late final double _metaLine = _measure(
    const TextSpan(text: 'x'),
    notebookMetaStyle,
    notebookMetaStrut,
    double.infinity,
    (painter) => painter.height,
  );

  double _textWidth(NotebookEntry entry) {
    final line =
        setup.width - notebookMarginWidth - notebookLinePadding.horizontal;
    final width = entry.showsNotTracked(kinds: setup.kinds)
        ? (line - notebookBadgeGap) * 2 / 3
        : line;
    return math.max(0, width);
  }

  bool _hasMeta(NotebookEntry entry) =>
      entry.failed || setup.kinds || (entry.authorName?.isNotEmpty ?? false);

  T _measure<T>(
    TextSpan span,
    TextStyle style,
    StrutStyle strut,
    double width,
    T Function(TextPainter painter) read,
  ) {
    final painter = TextPainter(
      // As Text builds it.
      text: TextSpan(
        style: setup.bold ? style.copyWith(fontWeight: FontWeight.bold) : style,
        children: [span],
      ),
      textDirection: TextDirection.ltr,
      textScaler: setup.scaler,
      strutStyle: strut,
      locale: setup.locale,
    )..layout(maxWidth: width);
    final result = read(painter);
    painter.dispose();
    return result;
  }

  T _measureNote<T>(NotebookEntry entry, T Function(TextPainter) read) =>
      _measure(
        entry.pageSpan(),
        notebookNoteStyle,
        notebookNoteStrut,
        _textWidth(entry),
        read,
      );

  @override
  int textLines(NotebookEntry entry) {
    final text = entry.pageText;
    final width = _textWidth(entry);
    if (_lines[entry.id] case (final t, final w, final lines)
        when t == text && w == width) {
      return lines;
    }
    final lines = math.max(
      1,
      _measureNote(entry, (painter) => (painter.height / _textLine).round()),
    );
    _lines[entry.id] = (text, width, lines);
    return lines;
  }

  @override
  double rowHeight(NotebookEntry entry, int lines, {required bool continues}) =>
      math.max(
        ruledHeight,
        _padding +
            lines * _textLine +
            (continues || _hasMeta(entry) ? _metaLine : 0),
      );

  @override
  int lineStart(NotebookEntry entry, int line) => _measureNote(
    entry,
    (painter) => painter
        .getPositionForOffset(Offset(0, (line + 0.5) * _textLine))
        .offset,
  );
}
