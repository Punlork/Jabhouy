/// Turns the number words of an offline Khmer model (Kiri, TinyASR) into
/// digits.
///
/// Such a model writes every number as words and sometimes hears a similar
/// word instead. So this does what `normalizeSpokenNumbers` does for Google,
/// and more:
/// * it finds a number inside words that are not separated by spaces, when a
///   size word (`ពាន់`, `ម៉ឺន`…) shows that it is one;
/// * it repairs what the model mishears where nothing else makes sense:
///   `មួយ មិន ប្រាំ ពាន់` is 15000;
/// * it leaves an amount as words when it can be read in two ways:
///   `ពី ម៉ឺន` is "from 10000", or a badly heard 20000;
/// * it joins a ten in digits and the one after it: `២០ ប្រាំបី` is 28.
///
/// * it repairs the digits TinyASR writes itself: `15,00` is 15000 (not
///   before dollars, where it may be 15.00), and no
///   price ends in single riels, so `702 រៀល` and `70 2 រៀល` are 72.
///
/// * `4,200លាន` is 4,200 riel: it writes `លាន` for `រៀល`, and no shop counts
///   in hundreds of millions.
///
/// Number words that belong to one amount join up over spaces. Text without
/// numbers comes back as it was, apart from its spaces.
String writeHeardNumbers(String text) {
  var line = text
      .replaceAll('\u200B', ' ')
      .replaceAllMapped(
        RegExp('[០-៩]'),
        (m) => '${m[0]!.codeUnitAt(0) - 0x17E0}',
      );
  line = line
      .replaceAllMapped(
        RegExp(r'(?<![\d,.]|\$ ?)(\d{1,3}),00(?![\d,]|\s*(?:\$|ដុល្លា))'),
        (m) => '${m[1]},000',
      )
      .replaceAllMapped(
        RegExp(r'(?<![\d,.])([2-9])0 ?([1-9])(?=\s?រៀល)'),
        (m) => '${m[1]}${m[2]}',
      );
  line = line.replaceAllMapped(_notMillions, (m) => '${m[1]} រៀល');
  for (final (heard, meant) in _repairs) {
    line = line.replaceAllMapped(heard, meant);
  }
  final out = StringBuffer();
  var at = 0;
  for (final number in _numbers(line)) {
    out
      ..write(line.substring(at, number.start))
      ..write(' ${_format(number.value)} ');
    at = number.end;
  }
  out.write(line.substring(at));
  return out
      .toString()
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(' ,', ',')
      .trim();
}

const _ones = <String, int>{
  'សូន្យ': 0,
  'មួយ': 1,
  'ពីរ': 2,
  'បី': 3,
  'បួន': 4,
  'ប្រាំ': 5,
  'ប្រាំមួយ': 6,
  'ប្រាំពីរ': 7,
  'ប្រាំពិល': 7,
  'ប្រាំបី': 8,
  'ប្រាំបួន': 9,
};

const _tens = <String, int>{
  'ដប់': 10,
  'ម្ភៃ': 20,
  'សាមសិប': 30,
  'សែសិប': 40,
  'ហាសិប': 50,
  'ហុកសិប': 60,
  'ចិតសិប': 70,
  'ប៉ែតសិប': 80,
  'កៅសិប': 90,
};

/// Short for the tens. Alone they are other words (`ហា` is a laugh).
const _shortTens = <String, int>{
  'សាម': 30,
  'សែ': 40,
  'ហា': 50,
  'ហុក': 60,
  'ចិត': 70,
  'ប៉ែត': 80,
  'កៅ': 90,
};

const _sizes = <String, int>{
  'រយ': 100,
  'ពាន់': 1000,
  'ម៉ឺន': 10000,
  'សែន': 100000,
  'លាន': 1000000,
};

const _half = 'កន្លះ';
const _point = 'ចុច';
const _cents = 'សេន';
const _dollars = ['ដុល្លារ', 'ដុល្លា'];

/// Money, counted things and measures: a number right before one is a
/// quantity.
const _units = [
  'រៀល',
  ..._dollars,
  _cents,
  'កេស',
  'កំប៉ុង',
  'ដប',
  'គីឡូ',
  'ក្រាម',
  'លីត្រ',
  'កញ្ចប់',
  'ថង់',
  'ប្រអប់',
  'ដុំ',
  'គ្រាប់',
  'ផ្លែ',
  'បាវ',
  'ភាគរយ',
];

String _any(Iterable<String> words) => ([
  ...words,
]..sort((a, b) => b.length - a.length)).map(RegExp.escape).join('|');

final _one = '(?:${_any(_ones.keys)})';
final _size = '(?:${_any(_sizes.keys)})';

/// Not inside a word: no vowel sign or subscript follows.
const _wordEnd = '(?![\u17B6-\u17D3])';

/// `650លាន`, `5ពាន់លាន`, unless money or a smaller size follows: then it was
/// said that way.
final _notMillions = RegExp(
  r'(?<![\d,.])(\d{1,3}(?:,\d{3})+|\d{3,}|\d+ *(?:ពាន់|ម៉ឺន|សែន)) *លាន'
  '$_wordEnd(?! *(?:រៀល|ដុល្លា|\\d+ *(?:ពាន់|ម៉ឺន|សែន)))',
);

/// What the model writes, and what was said. Each only where the words
/// around it make no sense otherwise.
final _repairs = <(RegExp, String Function(Match))>[
  // Ten thousand is typed in several ways: `មុឺន`, `មឺុន`, `មឺន`.
  (RegExp('(?<!\u17D2)ម(?:ុឺ|ឺុ|ឺ៉|៊ឺ|ឺ)ន$_wordEnd'), (_) => 'ម៉ឺន'),
  (RegExp('($_one) *ពាន$_wordEnd'), (m) => '${m[1]} ពាន់'),
  // No word, but it sounds like `ពីរ`.
  (RegExp('ប៉ី *(?=$_size)'), (_) => 'ពីរ '),
  // `25 000`, but not a part of a phone number.
  (RegExp(r'(?<![\d.,] ?)([1-9]\d{0,2}) 000(?! ?\d)'), (m) => '${m[1]}000'),
  // `ប៉ុប ម៉ឺន`, `ប៉ឹប មួយ ម៉ឺន`: no words, but they sound like `ដប់`.
  (
    RegExp(
      '(?<![\u1780-\u17D3])(?:ប៉[ាិឹុ]ប|[ពប]ិប|ដឹប) +'
      '(?=(?:$_one|$_size)$_wordEnd)',
    ),
    (_) => 'ដប់ ',
  ),
  // Nobody says សិប without the word before it, so that was a ten.
  (RegExp('(?:ផា|ថា) *សិប'), (_) => ' ហាសិប'),
  (RegExp('(?:[កខផហ]ា?ប់|ផុក|ផឹក) *សិប'), (_) => ' ហុកសិប'),
  (RegExp('(?:ជិត|ចិត្ត|ទឹក) *សិប'), (_) => ' ចិតសិប'),
  // `៧ ប្រាំ ពីរ` is 77: it wrote a 7 for `ចិតសិប`.
  (
    RegExp(
      '(?<![\\d.,] ?)7 +(?=ប្រាំ *(?:មួយ|ពីរ|ពិល|បី|បួន)?'
      '(?: *(?:រៀល|ដុល្លារ?)|\$))',
    ),
    (_) => 'ចិតសិប ',
  ),
  (RegExp('(?<!ប៉)ពែត *សិប'), (_) => 'ប៉ែតសិប'),
  (RegExp('ការ *សិប'), (_) => 'កៅសិប'),
  // `ប៉ែត សិប` is one word.
  (RegExp('(${_any(_shortTens.keys)}) +សិប'), (m) => '${m[1]}សិប'),
  // `មួយ មិន ប្រាំ ពាន់`, `បួន មាន់ ពីរ ពាន់`, `ពីរ មិន រៀល`: a size is
  // missing between the two.
  (
    RegExp('($_one) *(?:មិន|មុន|មាន់) *(?=$_one *(?:ពាន់|រយ)|រៀល)'),
    (m) => '${m[1]} ម៉ឺន ',
  ),
  // `ប្រាំបី យ រៀល`.
  (RegExp('($_one) +យ(?= |\$)'), (m) => '${m[1]} រយ'),
  (RegExp('(?<= |^)មួ *(?=$_size)'), (_) => 'មួយ '),
  // "One ten" is no number: `មួយ ដប់` is one bottle.
  (
    RegExp('($_one) +ដប់(?! *(?:$_one|$_size|$_half|\\d))$_wordEnd'),
    (m) => '${m[1]} ដប',
  ),
];

enum _Kind { digits, one, ten, shortTen, teen, size, half }

class _Word {
  const _Word(this.kind, this.value, this.start, this.end);

  final _Kind kind;
  final num value;
  final int start;
  final int end;
}

typedef _Number = ({num value, int start, int end});

final _written = RegExp(r'(?:\d{1,3}(?:,\d{3})+(?!\d)|\d+)(?:\.\d+)?');

final _words = <String, (_Kind, int)>{
  for (final e in _ones.entries) e.key: (_Kind.one, e.value),
  for (final e in _tens.entries) e.key: (_Kind.ten, e.value),
  for (final e in _shortTens.entries) e.key: (_Kind.shortTen, e.value),
  for (final e in _sizes.entries) e.key: (_Kind.size, e.value),
  // `ប្រាំដណ្ដប់` is 15; the subscript is typed in two ways.
  'ដណ្ដប់': (_Kind.teen, 10),
  'ដណ្តប់': (_Kind.teen, 10),
  _half: (_Kind.half, 0),
};

final _byLength = _words.keys.toList()..sort((a, b) => b.length - a.length);

final _sign = RegExp('[\u17B6-\u17D3]');

List<_Word> _find(String line) {
  final found = <_Word>[];
  var i = 0;
  while (i < line.length) {
    if (_written.matchAsPrefix(line, i) case final m?) {
      final value = num.parse(m[0]!.replaceAll(',', ''));
      found.add(_Word(_Kind.digits, value, i, m.end));
      i = m.end;
      continue;
    }
    String? word;
    // After a subscript mark it is the middle of a word.
    if (i == 0 || line[i - 1] != '\u17D2') {
      for (final it in _byLength) {
        final end = i + it.length;
        if (line.startsWith(it, i) &&
            (end == line.length || !_sign.hasMatch(line[end]))) {
          word = it;
          break;
        }
      }
    }
    if (word == null) {
      i++;
      continue;
    }
    final (kind, value) = _words[word]!;
    found.add(_Word(kind, value, i, i + word.length));
    i += word.length;
  }
  return found;
}

List<_Number> _numbers(String line) {
  final result = <_Number>[];
  final run = <_Word>[];

  void close() {
    for (final part in _parts(line, run)) {
      if (!_isNumber(line, part)) continue;
      result.add((
        value: _value(part),
        start: part.first.start,
        end: part.last.end,
      ));
    }
    run.clear();
  }

  final words = _find(line);
  for (var i = 0; i < words.length; i++) {
    final word = words[i];
    if (run.isNotEmpty) {
      final last = run.last;
      final gap = line.substring(last.end, word.start).trim();
      if (gap == _point &&
          word.kind == _Kind.one &&
          run.every((it) => it.kind != _Kind.size)) {
        // `មួយ ចុច ប្រាំ` is 1.5.
        final value = _value(run) + word.value / 10;
        final start = run.first.start;
        run
          ..clear()
          ..add(_Word(_Kind.digits, value, start, word.end));
        continue;
      }
      if (_dollars.contains(gap) &&
          word.kind == _Kind.half &&
          !_unclear(line.substring(0, run.first.start), run.first)) {
        // `ដប់បី ដុល្លារ កន្លះ` is 13.5 dollars.
        result.add((
          value: _value(run) + 0.5,
          start: run.first.start,
          end: last.end,
        ));
        run.clear();
        // Leaves the word half out, but keeps the dollars.
        result.add((value: double.nan, start: word.start, end: word.end));
        continue;
      }
      if (gap.isNotEmpty || !_joins(line, run, word, words, i)) close();
    }
    run.add(word);
  }
  close();
  return _withCents(line, result);
}

/// Sizes only go down within a number, except before `លាន`. Where they do not,
/// the next number starts: `មួយពាន់ ពីរពាន់` is 1000 and 2000. Bare words are
/// a list then: `រយ ដប់ ពាន់ ម៉ឺន`.
List<List<_Word>> _parts(String line, List<_Word> run) {
  if (run.isEmpty) return const [];
  final parts = <List<_Word>>[[]];
  // Where the words of the next size begin in the last part.
  var next = 0;
  num thousands = double.infinity;
  var hasHundred = false;
  for (final word in run) {
    parts.last.add(word);
    if (word.kind != _Kind.size) continue;
    final isHundred = word.value == 100;
    if (isHundred
        ? hasHundred
        : word.value >= thousands && word.value != 1000000) {
      final rest = parts.last.sublist(next);
      parts.last.removeRange(next, parts.last.length);
      parts.add(rest);
    }
    hasHundred = isHundred;
    if (!isHundred) thousands = word.value;
    next = parts.last.length;
  }
  final isList =
      parts.length > 1 &&
      run.every((it) => it.kind == _Kind.size || it.kind == _Kind.ten);
  return isList
      ? [
          for (final word in run) [word],
        ]
      : parts;
}

/// Whether [word], straight after [run], is part of the same number.
bool _joins(String line, List<_Word> run, _Word word, List<_Word> all, int i) {
  final last = run.last;
  if (word.kind == _Kind.digits) {
    // `2 ម៉ឺន 5 ពាន់`: the next size has to be smaller.
    if (last.kind != _Kind.size || i + 1 >= all.length) return false;
    final next = all[i + 1];
    return next.kind == _Kind.size &&
        next.value < last.value &&
        word.value > 0 &&
        word.value < 10 &&
        line.substring(word.end, next.start).trim().isEmpty;
  }
  if (last.kind == _Kind.digits) {
    return word.kind == _Kind.size || _endsTen(line, run, all, i);
  }
  if (word.kind == _Kind.one) {
    if (last.kind == _Kind.one) {
      // `ប្រាំ ពីរ` is 7.
      return last.value == 5 && word.value >= 1 && word.value <= 4;
    }
    // "20000, 5 kilos", not 25000 kilos.
    if (last.kind == _Kind.size && last.value >= 1000 && word.value > 0) {
      final next = i + 1 < all.length ? all[i + 1] : null;
      final goesOn =
          next != null && line.substring(word.end, next.start).trim().isEmpty;
      final after = line.substring(word.end).trimLeft();
      final counts = _units
          .where((it) => it != 'រៀល' && !_dollars.contains(it))
          .any(after.startsWith);
      return goesOn || !counts;
    }
    return true;
  }
  if (word.kind == _Kind.ten || word.kind == _Kind.shortTen) {
    return last.kind == _Kind.size;
  }
  return true;
}

/// Whether the one at [i] belongs to the written ten before it: `20 ប្រាំបី`
/// is 28. Not when it has its own size: `20 ប្រាំពាន់` is 20 and 5000.
bool _endsTen(String line, List<_Word> run, List<_Word> all, int i) {
  final ten = run.last;
  final one = all[i];
  if (run.length > 1 || ten.end - ten.start != 2) return false;
  if (ten.value < 20 || ten.value % 10 != 0) return false;
  if (one.kind != _Kind.one || one.value == 0) return false;
  var end = one.end;
  for (final next in all.skip(i + 1)) {
    if (line.substring(end, next.start).trim().isNotEmpty) break;
    if (next.kind == _Kind.size || next.kind == _Kind.teen) return false;
    // `ប្រាំ ពីរ` is one word, 7: look behind it too.
    if (next.kind != _Kind.one) break;
    end = next.end;
  }
  return true;
}

/// Whether what stands [before] a number makes it unclear. `ពី ម៉ឺន` is
/// "from 10000", or a badly heard 20000; `ពី មុន ប្រាំ ពាន់` is "before,
/// 5000", or 25000. The seller has to say.
bool _unclear(String before, _Word first) =>
    (first.kind == _Kind.size ? _from : _fromMissing).hasMatch(before);

final _from = RegExp(r'ពី *(?:(?:មិន|មុន|មាន់) *)?$');
final _fromMissing = RegExp(r'ពី *(?:មិន|មុន|មាន់) *$');

bool _isNumber(String line, List<_Word> run) {
  final first = run.first;
  // Digits stay as written, unless they were `មួយ ចុច ប្រាំ`.
  final written = _written.matchAsPrefix(line, first.start) != null;
  if (run.length == 1 && written) return false;
  final before = line.substring(0, first.start);
  final after = line.substring(run.last.end);
  final isMoney = ['រៀល', ..._dollars].any(after.trimLeft().startsWith);
  if (_unclear(before, first)) return false;
  final startsWord = before.isEmpty || ' ,'.contains(before[before.length - 1]);
  final endsWord = after.isEmpty || after.startsWith(RegExp('[ ។៕!?.,]'));
  if (run.length == 1 && first.kind != _Kind.digits) {
    // `ភាគ រយ` is percent, `រាប់ ពាន់` is thousands of them.
    if (first.kind == _Kind.size) {
      return isMoney || startsWord && endsWord && !_noAmount.hasMatch(before);
    }
    // A lone `មួយ` is mostly "a", and the others are other words.
    if (first.kind != _Kind.one && first.kind != _Kind.ten) return false;
    if (first.kind == _Kind.one && first.value == 1) {
      return isMoney || _onlyNumbers(line);
    }
  }
  if (run.any((it) => it.kind == _Kind.size)) return true;
  // Without a size word it can be a part of another word, such as ប្រាំង.
  return endsWord && startsWord || _units.any(after.startsWith);
}

final _noAmount = RegExp(r'(?:ភាគ|រាប់) *$');

/// Whether someone only counts: then `មួយ` is 1 too.
bool _onlyNumbers(String line) {
  var end = 0;
  final between = StringBuffer();
  for (final word in _find(line)) {
    between.write(line.substring(end, word.start));
    end = word.end;
  }
  between.write(line.substring(end));
  return RegExp(r'^[ ,.។]*$').hasMatch(between.toString());
}

/// `បួន ដុល្លារ ម្ភៃប្រាំ សេន` is 4.25 dollars. A value that is not a number
/// only takes its words out.
List<_Number> _withCents(String line, List<_Number> numbers) {
  final result = <_Number>[];
  for (final it in numbers) {
    final last = result.lastOrNull;
    final after = line.substring(it.end).trimLeft();
    if (last != null &&
        it.value > 0 &&
        it.value < 100 &&
        last.value == last.value.roundToDouble() &&
        _dollars.contains(line.substring(last.end, it.start).trim()) &&
        after.startsWith(_cents)) {
      result
        ..removeLast()
        ..add((
          value: last.value + it.value / 100,
          start: last.start,
          end: last.end,
        ))
        ..add((
          value: double.nan,
          start: it.start,
          end: line.indexOf(_cents, it.end) + _cents.length,
        ));
    } else {
      result.add(it);
    }
  }
  return result;
}

num _value(List<_Word> run) {
  var words = run;
  num tail = 0;
  // Shop speech: `ពីរម៉ឺនប្រាំ` is 25000.
  if (words.length >= 2) {
    final last = words.last;
    final before = words[words.length - 2];
    if (last.kind == _Kind.one &&
        last.value >= 1 &&
        before.kind == _Kind.size &&
        before.value >= 1000) {
      tail = last.value * before.value / 10;
      words = words.sublist(0, words.length - 1);
    }
  }
  num total = 0;
  num hundreds = 0;
  num current = 0;
  num size = 0;
  for (final word in words) {
    if (word.kind == _Kind.half) {
      // `ប្រាំ កន្លះ` is 5.5, `ពីរម៉ឺន កន្លះ` is 25000.
      total += size == 0 ? 0.5 : size / 2;
    } else if (word.kind != _Kind.size) {
      current += word.value;
    } else if (word.value == 100) {
      hundreds += (current == 0 ? 1 : current) * 100;
      current = 0;
      size = 100;
    } else if (size >= 1000 && word.value > size) {
      // `មួយពាន់លាន` is 1,000,000,000.
      total = (total + hundreds + current) * word.value;
      hundreds = current = 0;
      size = word.value;
    } else {
      final group = hundreds + current;
      total += (group == 0 ? 1 : group) * word.value;
      hundreds = current = 0;
      size = word.value;
    }
  }
  return total + hundreds + current + tail;
}

String _format(num value) {
  if (value.isNaN) return '';
  final rounded = value.round();
  if ((value - rounded).abs() < 1e-9) return '$rounded';
  return double.parse(value.toStringAsFixed(2)).toString();
}
