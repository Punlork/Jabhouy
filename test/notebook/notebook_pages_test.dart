import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy/notebook/logic/notebook_pages.dart';
import 'package:jabhouy/notebook/models/notebook_entry.dart';

NotebookEntry _e(String id, int day, int hour) => NotebookEntry(
  id: id,
  kind: NotebookKind.note,
  body: id,
  writtenAt: DateTime(2026, 12, day, hour),
);

/// `n` entries on [day], a minute apart from 08:00, ids from [first].
List<NotebookEntry> _day(int day, int n, [String first = 'a']) => [
  for (var i = 0; i < n; i++)
    NotebookEntry(
      id: String.fromCharCode(first.codeUnitAt(0) + i),
      kind: NotebookKind.note,
      body: '',
      writtenAt: DateTime(2026, 12, day, 8, i),
    ),
];

List<String> _render(NotebookPage page) => [
  for (final line in page.lines)
    switch (line) {
      DayLine(:final day) => 'D ${day.day}',
      EntryLine(:final entry) => 'E ${entry.id}',
    },
];

void main() {
  test('no entries still gives a blank page 1', () {
    final pages = paginate(const []);
    expect(pages, hasLength(1));
    expect(pages.single.number, 1);
    expect(pages.single.lines, isEmpty);
    expect(pages.single.firstDay, isNull);
    expect(pages.single.lastDay, isNull);
  });

  test('sorts by time, then by id', () {
    final pages = paginate([_e('b', 8, 10), _e('c', 8, 9), _e('a', 8, 9)]);
    expect(_render(pages.single), ['D 8', 'E a', 'E c', 'E b']);
  });

  test('a day starts with its day line', () {
    expect(_render(paginate(_day(8, 3)).single), ['D 8', 'E a', 'E b', 'E c']);
  });

  test('a day that runs over continues without repeating its date', () {
    final pages = paginate(_day(8, 7));
    expect(_render(pages[0]), [
      'D 8',
      'E a',
      'E b',
      'E c',
      'E d',
      'E e',
      'E f',
    ]);
    expect(_render(pages[1]), ['E g']);
  });

  test('a day line never sits alone at the bottom of a page', () {
    // 1 + 5 = 6 lines: one left, not enough for a day line and an entry.
    final pages = paginate([..._day(8, 5), _e('x', 9, 8)]);
    expect(pages[0].lines, hasLength(6));
    expect(_render(pages[1]), ['D 9', 'E x']);
  });

  test('a new day fits when two lines are left', () {
    final pages = paginate([..._day(8, 4), _e('x', 9, 8)]);
    expect(pages, hasLength(1));
    expect(_render(pages.single), [
      'D 8',
      'E a',
      'E b',
      'E c',
      'E d',
      'D 9',
      'E x',
    ]);
  });

  test('pages are numbered from 1', () {
    final pages = paginate(_day(8, 20));
    expect([for (final p in pages) p.number], [1, 2, 3]);
  });

  test('first and last day of a page over two days', () {
    final page = paginate([..._day(8, 2), _e('x', 9, 8)]).single;
    expect(page.firstDay, DateTime(2026, 12, 8));
    expect(page.lastDay, DateTime(2026, 12, 9));
  });

  group('pageIndexForDay', () {
    // Page 1: 5 Dec; page 2: 7 Dec (6 Dec has nothing); page 3: 9 Dec.
    final pages = paginate([
      ..._day(5, 6),
      ..._day(7, 6, 'm'),
      ..._day(9, 2, 'x'),
    ]);

    test('the page holding that day', () {
      expect(pages, hasLength(3));
      expect(pageIndexForDay(pages, DateTime(2026, 12, 7, 15)), 1);
    });

    test('a day with nothing written goes to the next day written', () {
      expect(pageIndexForDay(pages, DateTime(2026, 12, 6)), 1);
    });

    test('before everything is page 1, after everything the last', () {
      expect(pageIndexForDay(pages, DateTime(2026, 11, 30)), 0);
      expect(pageIndexForDay(pages, DateTime(2027)), 2);
    });
  });

  test('another page size', () {
    final pages = paginate([
      ..._day(8, 4),
      ..._day(9, 2, 'x'),
    ], linesPerPage: 3);
    expect(
      [for (final p in pages) _render(p)],
      [
        ['D 8', 'E a', 'E b'],
        ['E c', 'E d'],
        ['D 9', 'E x', 'E y'],
      ],
    );
  });

  test('a stored kind name reads back, unknown is a note', () {
    expect(NotebookKind.fromName('debt'), NotebookKind.debt);
    expect(NotebookKind.fromName('lunch'), NotebookKind.note);
    expect(NotebookKind.fromName(null), NotebookKind.note);
  });
}
