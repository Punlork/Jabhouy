import 'package:flutter_test/flutter_test.dart';
import 'package:jabhouy/notebook/logic/notebook_pages.dart';
import 'package:jabhouy/notebook/logic/notebook_pages.dart' as logic;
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

/// Every note one row, as tall as a day line; [linesPerPage] rows to a page.
class _Rows implements PageRuler {
  const _Rows(this.linesPerPage);
  final int linesPerPage;
  @override
  double get pageHeight => linesPerPage.toDouble();
  @override
  double get dayHeight => 1;
  @override
  int textLines(NotebookEntry entry) => 1;
  @override
  double rowHeight(NotebookEntry entry, int lines, {required bool continues}) =>
      1;
  @override
  int lineStart(NotebookEntry entry, int line) => 0;
}

List<NotebookPage> paginate(
  Iterable<NotebookEntry> entries, {
  int linesPerPage = notebookLinesPerPage,
}) => logic.paginate(entries, _Rows(linesPerPage), linesPerPage: linesPerPage);

/// A note's body is its text lines, one character each ("abc" is 3 lines). A
/// line is 1 tall, a day 1, and the arrow under a part that goes on 1.
class _Tall implements PageRuler {
  const _Tall(this.pageHeight);
  @override
  final double pageHeight;
  @override
  double get dayHeight => 1;
  @override
  int textLines(NotebookEntry entry) => entry.body.length;
  @override
  double rowHeight(NotebookEntry entry, int lines, {required bool continues}) =>
      lines + (continues ? 1 : 0);
  @override
  int lineStart(NotebookEntry entry, int line) => line;
}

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

  group('tall notes', () {
    NotebookEntry tall(String id, String body, {int day = 8, int minute = 0}) =>
        NotebookEntry(
          id: id,
          kind: NotebookKind.note,
          body: body,
          writtenAt: DateTime(2026, 12, day, 8, minute),
        );
    List<List<String>> render(List<NotebookPage> pages) => [
      for (final page in pages)
        [
          for (final line in page.lines)
            switch (line) {
              DayLine(:final day) => 'D${day.day}',
              EntryLine(:final entry, :final start, :final end) =>
                '${entry.body.substring(start, end)}${end == null ? '' : '>'}',
            },
        ],
    ];

    test('a note that does not fit goes whole to the next page', () {
      final pages = logic.paginate([
        tall('1', 'abcd'),
        tall('2', 'efghij', minute: 1),
      ], const _Tall(10));
      expect(render(pages), [
        ['D8', 'abcd'],
        ['efghij'],
      ]);
    });

    test('a new day moves with its first note', () {
      final pages = logic.paginate([
        tall('1', 'abcd'),
        tall('2', 'efghi', day: 9),
      ], const _Tall(10));
      expect(render(pages), [
        ['D8', 'abcd'],
        ['D9', 'efghi'],
      ]);
    });

    test('a note longer than a page goes on, and the next follows it', () {
      final pages = logic.paginate([
        tall('1', 'ab'),
        tall('2', 'cdefghijklmnopq', minute: 1),
        tall('3', 'rs', minute: 2),
      ], const _Tall(10));
      expect(render(pages), [
        ['D8', 'ab', 'cdefgh>'],
        ['ijklmnopq'],
        ['rs'],
      ]);
    });

    test('a long note does not start with a line or two at the foot', () {
      final pages = logic.paginate([
        tall('1', 'abcdef'),
        tall('2', 'ghijklmnopqrs', minute: 1),
      ], const _Tall(10));
      expect(render(pages), [
        ['D8', 'abcdef'],
        ['ghijklmno>'],
        ['pqrs'],
      ]);
    });

    test('nothing is lost and no page is overfull, whatever the sizes', () {
      for (final height in [4.0, 7.0, 10.0, 23.0]) {
        final entries = [
          for (var i = 0; i < 300; i++)
            tall(
              'id${i.toString().padLeft(3, '0')}',
              String.fromCharCodes([
                for (var c = 0; c <= (i * i) % 31; c++) 97 + c % 26,
              ]),
              day: 1 + i ~/ 11,
              minute: i % 11,
            ),
        ];
        final pages = logic.paginate(entries, _Tall(height));
        final text = <String, String>{};
        for (final page in pages) {
          expect(page.lines.last, isA<EntryLine>());
          var used = 0.0;
          for (final line in page.lines) {
            switch (line) {
              case DayLine():
                used += 1;
              case EntryLine(:final entry, :final start, :final end):
                used += line.height;
                text[entry.id] =
                    (text[entry.id] ?? '') + entry.body.substring(start, end);
            }
          }
          expect(used, lessThanOrEqualTo(height));
        }
        expect(text, {for (final e in entries) e.id: e.body});
      }
    });

    test('pageIndexForEntry finds the part with those words', () {
      final pages = logic.paginate([
        tall('1', 'abcdefghijklmnopqrstuvwxyz'),
      ], const _Tall(10));
      expect(pageIndexForEntry(pages, '1', 0), 0);
      expect(pageIndexForEntry(pages, '1', 25), pages.length - 1);
      expect(pageIndexForEntry(pages, 'gone', 0), isNull);
    });
  });

  test('a stored kind name reads back, unknown is a note', () {
    expect(NotebookKind.fromName('debt'), NotebookKind.debt);
    expect(NotebookKind.fromName('lunch'), NotebookKind.note);
    expect(NotebookKind.fromName(null), NotebookKind.note);
  });
}
