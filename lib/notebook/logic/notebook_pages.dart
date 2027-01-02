import 'package:equatable/equatable.dart';
import 'package:jabhouy/notebook/models/notebook_entry.dart';

/// The most lines on one paper page (layout ច): a day line and an entry each
/// take one. Fewer when the notes are tall: a page never scrolls.
const notebookLinesPerPage = 7;

/// A note that is too long for one page starts under the notes before it only
/// when this many of its text lines fit there; else it starts a new page.
const _minSplitLines = 3;

/// How tall things are on this phone, for [paginate]. The UI measures; the
/// rules of a page stay here.
abstract interface class PageRuler {
  /// Room for lines on a page.
  double get pageHeight;

  /// A [DayLine].
  double get dayHeight;

  /// How many lines of text the note takes at this width, at least 1.
  int textLines(NotebookEntry entry);

  /// The row holding [lines] lines of the note's text. [continues]: the rest
  /// is on the next page.
  double rowHeight(NotebookEntry entry, int lines, {required bool continues});

  /// Where text line [line] starts in the text the page shows for the note.
  int lineStart(NotebookEntry entry, int line);
}

/// One ruled line of a page.
sealed class NotebookLine extends Equatable {
  const NotebookLine();
}

/// The date written where a new day starts.
final class DayLine extends NotebookLine {
  const DayLine(this.day);

  /// Midnight, local.
  final DateTime day;

  @override
  List<Object?> get props => [day];
}

/// A note, or the part of it on this page when it is longer than a page.
final class EntryLine extends NotebookLine {
  const EntryLine(this.entry, {required this.height, this.start = 0, this.end});

  final NotebookEntry entry;

  /// The row's height, as [PageRuler] measured it.
  final double height;

  /// The part of the note's text on the page shown here; a null [end] is the
  /// end of the note.
  final int start;
  final int? end;

  /// The note began on an earlier page.
  bool get continued => start > 0;

  /// The note goes on on the next page.
  bool get continues => end != null;

  @override
  List<Object?> get props => [entry, height, start, end];
}

/// One paper page, numbered from 1 like the real notebook. Equal by value
/// (number and lines), so the same pages again rebuild nothing.
class NotebookPage extends Equatable {
  const NotebookPage({required this.number, required this.lines});

  final int number;
  final List<NotebookLine> lines;

  @override
  List<Object?> get props => [number, lines];

  /// The day of the first line; null on an empty page.
  DateTime? get firstDay => lines.isEmpty ? null : _dayOf(lines.first);

  /// The day of the last line; null on an empty page.
  DateTime? get lastDay => lines.isEmpty ? null : _dayOf(lines.last);

  static DateTime _dayOf(NotebookLine line) => switch (line) {
    DayLine(:final day) => day,
    EntryLine(:final entry) => dateOnly(entry.writtenAt),
  };
}

DateTime dateOnly(DateTime t) => DateTime(t.year, t.month, t.day);

/// Fills pages like paper: oldest first, top to bottom, turning the page when
/// the next line does not fit. A new day writes a [DayLine] first, and never
/// as a page's last line; a day that runs over continues on the next page
/// without repeating its date. A note stays whole when a page can hold it; a
/// longer one continues on the next page. No entries still gives page 1,
/// blank.
List<NotebookPage> paginate(
  Iterable<NotebookEntry> entries,
  PageRuler ruler, {
  int linesPerPage = notebookLinesPerPage,
}) {
  assert(linesPerPage >= 2, 'a day line needs an entry under it');
  final sorted = entries.toList()
    ..sort((a, b) {
      final byTime = a.writtenAt.compareTo(b.writtenAt);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });

  final pages = <NotebookPage>[];
  var lines = <NotebookLine>[];
  var free = ruler.pageHeight;
  void turnPage() {
    pages.add(NotebookPage(number: pages.length + 1, lines: lines));
    lines = <NotebookLine>[];
    free = ruler.pageHeight;
  }

  /// How many of [left] lines fit in [room] with more to come.
  int linesThatFit(NotebookEntry entry, int left, double room) {
    var fit = 0;
    while (fit < left - 1 &&
        ruler.rowHeight(entry, fit + 1, continues: true) <= room) {
      fit++;
    }
    return fit;
  }

  DateTime? previousDay;
  for (final entry in sorted) {
    final day = dateOnly(entry.writtenAt);
    final newDay = day != previousDay;
    previousDay = day;
    final dayHeight = newDay ? ruler.dayHeight : 0.0;
    final count = ruler.textLines(entry);
    final whole = ruler.rowHeight(entry, count, continues: false);

    if (lines.isNotEmpty) {
      final full = lines.length + (newDay ? 2 : 1) > linesPerPage;
      final room = free - dayHeight;
      final fitsOnePage = dayHeight + whole <= ruler.pageHeight;
      if (full ||
          (whole > room &&
              (fitsOnePage ||
                  linesThatFit(entry, count, room) < _minSplitLines))) {
        turnPage();
      }
    }
    if (newDay) {
      lines.add(DayLine(day));
      free -= dayHeight;
    }

    var from = 0;
    while (true) {
      final left = count - from;
      final start = from == 0 ? 0 : ruler.lineStart(entry, from);
      final rest = ruler.rowHeight(entry, left, continues: false);
      // One line is as short as a note gets: it goes here, fit or not.
      if (rest <= free || left == 1) {
        lines.add(EntryLine(entry, start: start, height: rest));
        free -= rest;
        break;
      }
      final fit = linesThatFit(entry, left, free);
      final take = fit == 0 ? 1 : fit;
      lines.add(
        EntryLine(
          entry,
          start: start,
          end: ruler.lineStart(entry, from + take),
          height: ruler.rowHeight(entry, take, continues: true),
        ),
      );
      turnPage();
      from += take;
    }
  }
  if (lines.isNotEmpty || pages.isEmpty) turnPage();
  return pages;
}

/// For the calendar jump: the first page holding an entry on [day] or
/// later, else the last page. [pages] is never empty.
int pageIndexForDay(List<NotebookPage> pages, DateTime day) {
  final target = dateOnly(day);
  final index = pages.indexWhere(
    (page) => !(page.lastDay?.isBefore(target) ?? true),
  );
  return index == -1 ? pages.length - 1 : index;
}

/// The page showing [position] of the note [entryId], for staying on the same
/// words when the pages are laid out again; null when it is gone.
int? pageIndexForEntry(List<NotebookPage> pages, String entryId, int position) {
  for (final (i, page) in pages.indexed) {
    for (final line in page.lines) {
      if (line is EntryLine &&
          line.entry.id == entryId &&
          position >= line.start &&
          (line.end == null || position < line.end!)) {
        return i;
      }
    }
  }
  return null;
}
