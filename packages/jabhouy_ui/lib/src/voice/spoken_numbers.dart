/// Makes dictated numbers consistent: the speech engine sometimes writes
/// `២០០` or `200`, sometimes `ពីររយ` or "two hundred", and sometimes a mix
/// (`២ម៉ឺន`, "25 thousand"). Everything becomes Arabic digits, the way the
/// app shows amounts.
///
/// Conservative on purpose: a chunk (text between spaces) is turned into a
/// number only when all of it is number words, or number words followed by
/// a money or shop unit (`ពីរម៉ឺនរៀល` → `20000 រៀល`). So `ពីរនាក់` and every
/// ordinary word stay as spoken. A lone `មួយ` or "one" also stays: it is
/// mostly "a/an" in a sentence, not a quantity. Written digits stay as
/// written (a phone number's leading zero) unless a size word follows.
///
/// Shop speech is understood too: `ពីរម៉ឺនប្រាំ` is 25000 (the last digit
/// counts in the next size down), `ពីរម៉ឺនកន្លះ` is 25000, and the short
/// tens `សាម`, `សែ`, `ហា`, `ហុក`, `ចិត`, `ប៉ែត`, `កៅ` count as 30 to 90.
String normalizeSpokenNumbers(String text) {
  final withDigits = _khmerDigits(text);
  // Khmer engines may put a zero-width space between words instead of a
  // space: it separates chunks too, and is kept outside numbers.
  final parts = RegExp('[^\\s$_zwsp]+|[\\s$_zwsp]+')
      .allMatches(withDigits)
      .map((m) => m[0]!)
      .toList();

  final out = StringBuffer();
  final run = <_Token>[];
  var pendingSpace = '';
  var gap = '';

  void flush() {
    if (run.isEmpty) return;
    out.write(pendingSpace);
    final hasMagnitude = run.any((t) => t.magnitude);
    final keep =
        (run.length == 1 && run.single.lone) ||
        (!hasMagnitude && run.every((t) => t.digits));
    out.write(keep ? run.map((t) => t.source).join() : _format(_value(run)));
    pendingSpace = '';
    run.clear();
  }

  for (var i = 0; i < parts.length; i++) {
    final part = parts[i];
    if (_isGap(part)) {
      gap = part;
      continue;
    }
    // "two thousand and five": the "and" belongs to the number.
    if (part.toLowerCase() == 'and' && _andJoins(run, parts, i)) {
      gap = '';
      continue;
    }
    final parsed = _parse(part);
    if (parsed == null) {
      flush();
      out
        ..write(gap)
        ..write(part);
      gap = '';
      continue;
    }
    final first = parsed.tokens.first;
    // Written digits start their own number, and only a size word may
    // follow them ("5 6" is two numbers; "5 ពាន់" is 5000).
    if (run.isNotEmpty &&
        (first.digits || (run.last.digits && !first.magnitude))) {
      flush();
    }
    if (run.isEmpty) pendingSpace = gap;
    gap = '';
    run.addAll(parsed.tokens);
    if (parsed.unit case final unit?) {
      // With a unit it is a quantity: `មួយរៀល` is 1 រៀល.
      if (run.length == 1 && run.single.lone) {
        run[0] = _Token(run.single.value, run.single.source);
      }
      flush();
      out
        ..write(' ')
        ..write(unit);
    }
  }
  flush();
  out.write(gap);
  return out.toString();
}

/// An English "and" inside a number: after number words, before a small
/// number word ("two thousand and five").
bool _andJoins(List<_Token> run, List<String> parts, int i) {
  if (run.isEmpty || run.last.digits || i + 2 >= parts.length) return false;
  final next = _parse(parts[i + 2]);
  if (next == null) return false;
  final first = next.tokens.first;
  return !first.magnitude && !first.digits;
}

const _zwsp = '​';

bool _isGap(String part) => part.replaceAll(_zwsp, '').trim().isEmpty;

String _khmerDigits(String s) => s.replaceAllMapped(
  RegExp('[០-៩]'),
  (m) => '${m[0]!.codeUnitAt(0) - 0x17E0}',
);

class _Token {
  const _Token(
    this.value,
    this.source, {
    this.magnitude = false,
    this.lone = false,
    this.digits = false,
    this.half = false,
    this.point = false,
    this.decimal = false,
  });

  final num value;
  final String source;

  /// True for ១០០, ១០០០… words that multiply what came before.
  final bool magnitude;

  /// A word that is not a number on its own (`មួយ`, "one", `ហា`).
  final bool lone;

  /// Written as digits (`5`, `1.5`, `60,000`).
  final bool digits;

  /// `កន្លះ`: half of the size before it.
  final bool half;

  /// `ចុច`: the decimal point (`មួយចុចប្រាំ` = 1.5).
  final bool point;

  /// A number with a decimal part, already worked out.
  final bool decimal;
}

class _Parsed {
  const _Parsed(this.tokens, this.unit);

  final List<_Token> tokens;

  /// A money or shop unit stuck to the number words (`រៀល` in `ពីរម៉ឺនរៀល`).
  final String? unit;
}

const _khmerWords = <String, int>{
  'សូន្យ': 0,
  'មួយ': 1,
  'ពីរ': 2,
  'បី': 3,
  'បួន': 4,
  'ប្រាំ': 5,
  'ប្រាំមួយ': 6,
  'ប្រាំពីរ': 7,
  'ប្រាំបី': 8,
  'ប្រាំបួន': 9,
  // How 7 is often said and written (THA, arXiv 2609.30984).
  'ប្រាំពិល': 7,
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

/// Spoken short tens (`សាមប្រាំ` = 35). Alone they are other words (`ហា`
/// is a laugh), so a lone one stays.
const _khmerShortTens = <String, int>{
  'សាម': 30,
  'សែ': 40,
  'ហា': 50,
  'ហុក': 60,
  'ចិត': 70,
  'ប៉ែត': 80,
  'កៅ': 90,
};

const _khmerMagnitudes = <String, int>{
  'រយ': 100,
  'ពាន់': 1000,
  'ម៉ឺន': 10000,
  'សែន': 100000,
  'លាន': 1000000,
};

const _khmerHalf = 'កន្លះ';

const _khmerPoint = 'ចុច';

/// Spoken teens: `ប្រាំដណ្ដប់` is 15 (Wikipedia, Khmer numerals). Both ways
/// the subscript is typed.
const _khmerTeen = <String>{'ដណ្ដប់', 'ដណ្តប់'};

/// Units that may be stuck to number words; the number is split off them.
/// Not `នាក់` and other words that read badly with a digit.
const _units = <String>{
  'រៀល',
  'ដុល្លារ',
  'ដុល្លា',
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
  'ភាគរយ',
};

const _englishWords = <String, int>{
  'zero': 0,
  'one': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
  'seven': 7,
  'eight': 8,
  'nine': 9,
  'ten': 10,
  'eleven': 11,
  'twelve': 12,
  'thirteen': 13,
  'fourteen': 14,
  'fifteen': 15,
  'sixteen': 16,
  'seventeen': 17,
  'eighteen': 18,
  'nineteen': 19,
  'twenty': 20,
  'thirty': 30,
  'forty': 40,
  'fifty': 50,
  'sixty': 60,
  'seventy': 70,
  'eighty': 80,
  'ninety': 90,
};

const _englishMagnitudes = <String, int>{
  'hundred': 100,
  'thousand': 1000,
  'million': 1000000,
};

/// `5`, `60,000`, `1.5` at the start of a chunk.
final _digitsAtStart = RegExp(r'^(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d+)?');

/// The tokens of [chunk] when all of it is number words (perhaps after
/// written digits, perhaps before a unit), else null.
/// Khmer words have no spaces, so a chunk may hold several (`ពីររយ`).
_Parsed? _parse(String chunk) {
  final lower = chunk.toLowerCase();
  final english = _englishWords[lower];
  if (english != null) {
    return _Parsed([_Token(english, chunk, lone: lower == 'one')], null);
  }
  final englishMag = _englishMagnitudes[lower];
  if (englishMag != null) {
    return _Parsed([_Token(englishMag, chunk, magnitude: true)], null);
  }

  final tokens = <_Token>[];
  var i = 0;
  final digits = _digitsAtStart.firstMatch(chunk);
  if (digits != null) {
    final written = digits[0]!;
    tokens.add(
      _Token(num.parse(written.replaceAll(',', '')), written, digits: true),
    );
    i = written.length;
    if (i == chunk.length) return _Parsed(tokens, null);
  }

  while (i < chunk.length) {
    _Token? best;
    var bestLength = 0;
    void consider(String word, _Token token) {
      if (word.length > bestLength && chunk.startsWith(word, i)) {
        best = token;
        bestLength = word.length;
      }
    }

    for (final e in _khmerWords.entries) {
      consider(e.key, _Token(e.value, e.key, lone: e.key == 'មួយ'));
    }
    for (final e in _khmerShortTens.entries) {
      consider(e.key, _Token(e.value, e.key, lone: true));
    }
    for (final e in _khmerMagnitudes.entries) {
      consider(e.key, _Token(e.value, e.key, magnitude: true));
    }
    for (final teen in _khmerTeen) {
      consider(teen, _Token(10, teen, lone: true));
    }
    if (tokens.isNotEmpty) {
      consider(_khmerHalf, const _Token(0, _khmerHalf, half: true));
      if (!tokens.last.magnitude && !tokens.any((t) => t.point)) {
        consider(_khmerPoint, const _Token(0, _khmerPoint, point: true));
      }
    }

    final found = best;
    if (found == null) {
      final rest = chunk.substring(i);
      final number = _withDecimal(tokens);
      if (number != null && _units.contains(rest) && _valid(number)) {
        return _Parsed(number, rest);
      }
      return null;
    }
    tokens.add(found);
    i += bestLength;
  }
  final number = _withDecimal(tokens);
  return number != null && _valid(number) ? _Parsed(number, null) : null;
}

/// Folds `X ចុច d d…` into one number (`មួយចុចប្រាំ` → 1.5); the sizes
/// after it stay (`មួយចុចប្រាំម៉ឺន` is 15000). Null when a ចុច has no
/// digits after it, so `ចុច` (press) stays a word.
List<_Token>? _withDecimal(List<_Token> tokens) {
  final k = tokens.indexWhere((t) => t.point);
  if (k < 0) return tokens.isEmpty ? null : tokens;
  final whole = tokens.sublist(0, k);
  if (whole.isEmpty || whole.any((t) => t.magnitude || t.digits)) return null;
  var end = k + 1;
  final fraction = StringBuffer();
  while (end < tokens.length &&
      !tokens[end].magnitude &&
      !tokens[end].half &&
      tokens[end].value >= 0 &&
      tokens[end].value <= 9 &&
      tokens[end].value == tokens[end].value.round()) {
    fraction.write(tokens[end].value);
    end++;
  }
  if (fraction.isEmpty) return null;
  final value = _value(whole) + num.parse('0.$fraction');
  return [
    _Token(
      value,
      tokens.sublist(0, end).map((t) => t.source).join(),
      decimal: true,
    ),
    ...tokens.sublist(end),
  ];
}

/// Written digits may only be followed by sizes (`2ម៉ឺន`, not `2ប្រាំ`).
bool _valid(List<_Token> tokens) {
  if (tokens.isEmpty) return false;
  if (tokens.first.digits && tokens.length > 1) return tokens[1].magnitude;
  return true;
}

final _latin = RegExp('[A-Za-z]');

num _value(List<_Token> tokens) {
  var list = tokens;
  num tail = 0;
  // Shop speech: `ពីរម៉ឺនប្រាំ` is 25000, `ពាន់ប្រាំ` 1500: a last single
  // digit right after ពាន់ or more counts in the next size down.
  if (list.length >= 2) {
    final last = list.last;
    final before = list[list.length - 2];
    if (!last.magnitude &&
        !last.digits &&
        // Not English: "two thousand five" is 2005.
        !_latin.hasMatch(last.source) &&
        !last.half &&
        !last.decimal &&
        !_khmerTeen.contains(last.source) &&
        last.value >= 1 &&
        last.value <= 9 &&
        before.magnitude &&
        before.value >= 1000) {
      tail = last.value * before.value / 10;
      list = list.sublist(0, list.length - 1);
    }
  }

  num total = 0;
  num hundreds = 0;
  num current = 0;
  num lastMagnitude = 0;
  for (final t in list) {
    if (t.half) {
      total += lastMagnitude / 2;
    } else if (!t.magnitude) {
      current += t.value;
    } else if (t.value == 100) {
      hundreds += (current == 0 ? 1 : current) * 100;
      current = 0;
      lastMagnitude = 100;
    } else if (lastMagnitude >= 1000 && t.value > lastMagnitude) {
      // A bigger size multiplies everything before it: `មួយពាន់លាន` is
      // 1,000,000,000.
      total = (total + hundreds + (current == 0 ? 0 : current)) * t.value;
      hundreds = 0;
      current = 0;
      lastMagnitude = t.value;
    } else {
      final group = hundreds + current;
      total += (group == 0 ? 1 : group) * t.value;
      hundreds = 0;
      current = 0;
      lastMagnitude = t.value;
    }
  }
  return total + hundreds + current + tail;
}

/// Whole numbers without `.0`; `1.5 ម៉ឺន` is 15000.
String _format(num value) {
  final rounded = value.round();
  if ((value - rounded).abs() < 1e-9) return '$rounded';
  return value.toString();
}
