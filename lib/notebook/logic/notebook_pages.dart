import 'package:equatable/equatable.dart';
import 'package:jabhouy/notebook/models/notebook_entry.dart';

/// Lines on one paper page (layout ច): a day line and an entry each take one.
const notebookLinesPerPage = 7;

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

final class EntryLine extends NotebookLine {
  const EntryLine(this.entry);

  final NotebookEntry entry;

  @override
  List<Object?> get props => [entry];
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

/// Fills pages like paper: oldest first, top to bottom. A new day writes a
/// [DayLine] first, and never as a page's last line; a day that runs over
/// continues on the next page without repeating its date. No entries still
/// gives page 1, blank.
List<NotebookPage> paginate(
  Iterable<NotebookEntry> entries, {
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
  void turnPage() {
    pages.add(NotebookPage(number: pages.length + 1, lines: lines));
    lines = <NotebookLine>[];
  }

  DateTime? previousDay;
  for (final entry in sorted) {
    final day = dateOnly(entry.writtenAt);
    if (day != previousDay) {
      if (lines.length + 2 > linesPerPage) turnPage();
      lines.add(DayLine(day));
    } else if (lines.length >= linesPerPage) {
      turnPage();
    }
    lines.add(EntryLine(entry));
    previousDay = day;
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
