/// The keypad's operators, as shown on the keys.
const calcOperators = {'+', '−', '×', '÷'};

/// Works out what the calculator keypad builds: numbers with + − × ÷,
/// × and ÷ before + and −, as a shop calculator does. Commas and spaces are
/// ignored. Null while it is not finished (empty, or ending in an operator)
/// or when it divides by zero.
double? evaluateCalc(String input) {
  final numbers = <double>[];
  final ops = <String>[];
  final digits = StringBuffer();
  var negative = false;

  bool flush() {
    final value = double.tryParse(digits.toString());
    if (value == null) return false;
    numbers.add(negative ? -value : value);
    digits.clear();
    negative = false;
    return true;
  }

  for (final ch in input.split('')) {
    if (calcOperators.contains(ch)) {
      if (digits.isEmpty) {
        // A minus sign only at the very start: −500 + 2000.
        if (ch == '−' && numbers.isEmpty && !negative) {
          negative = true;
          continue;
        }
        return null;
      }
      if (!flush()) return null;
      ops.add(ch);
    } else if (ch != ',' && ch != ' ') {
      digits.write(ch);
    }
  }
  if (!flush()) return null;

  // × and ÷ first, into terms; then + and − left to right.
  final terms = <double>[numbers.first];
  final sums = <String>[];
  for (var i = 0; i < ops.length; i++) {
    final next = numbers[i + 1];
    switch (ops[i]) {
      case '×':
        terms.last *= next;
      case '÷':
        if (next == 0) return null;
        terms.last /= next;
      default:
        sums.add(ops[i]);
        terms.add(next);
    }
  }
  var result = terms.first;
  for (var i = 0; i < sums.length; i++) {
    result = sums[i] == '+' ? result + terms[i + 1] : result - terms[i + 1];
  }
  // 0.1 + 0.2 shows 0.3, not 0.30000000000000004.
  return double.parse(result.toStringAsFixed(6));
}

/// A result for people: 11,000 or 2.5 or 1,234.57 (at most 2 decimals).
String formatCalc(double value) {
  final fixed = value.toStringAsFixed(2);
  final dot = fixed.indexOf('.');
  final whole = fixed.substring(0, dot);
  var cents = fixed.substring(dot + 1);
  while (cents.endsWith('0')) {
    cents = cents.substring(0, cents.length - 1);
  }
  final grouped = groupCalcDigits(whole);
  return cents.isEmpty ? grouped : '$grouped.$cents';
}

/// Puts commas in every whole number of [text]: 60000×2 → 60,000×2.
String groupCalcDigits(String text) =>
    text.replaceAllMapped(RegExp(r'(\d+)(\.\d*)?'), (m) {
      final whole = m[1]!;
      final out = StringBuffer();
      for (var i = 0; i < whole.length; i++) {
        if (i > 0 && (whole.length - i) % 3 == 0) out.write(',');
        out.write(whole[i]);
      }
      return '$out${m[2] ?? ''}';
    });

/// The keypad's rules, kept apart from the widget so they are easy to test.
/// Returns [expr] after pressing [key]: a digit, `000`, `.`, an operator,
/// `⌫` or `C`.
String pressCalcKey(String expr, String key) {
  // The number being typed: everything after the last operator.
  final lastOp = expr.split('').lastIndexWhere(calcOperators.contains);
  final current = expr.substring(lastOp + 1);
  final endsInOp = expr.isNotEmpty && lastOp == expr.length - 1;
  switch (key) {
    case 'C':
      return '';
    case '⌫':
      return expr.isEmpty ? expr : expr.substring(0, expr.length - 1);
    case '.':
      if (current.contains('.')) return expr;
      return current.isEmpty ? '${expr}0.' : '$expr.';
    case '000':
      // Only after a digit that is not a lone 0.
      if (current.isEmpty || current == '0') return expr;
      return '$expr$key';
    case final op when calcOperators.contains(op):
      if (expr.isEmpty) return op == '−' ? op : expr;
      if (expr == '−') return expr;
      // A second operator replaces the first: 5 + × 2 is 5 × 2.
      if (endsInOp) return '${expr.substring(0, expr.length - 1)}$op';
      if (expr.endsWith('.')) return '${expr.substring(0, expr.length - 1)}$op';
      return '$expr$op';
    default:
      // A digit. 0 then 5 is 5, not 05.
      if (current == '0') return '${expr.substring(0, expr.length - 1)}$key';
      return '$expr$key';
  }
}

/// [value] as keypad text to start from: 60000, 2.5. Empty for null or 0.
String calcStart(double? value) {
  if (value == null || value == 0) return '';
  final text = value.toStringAsFixed(2);
  final trimmed = text.replaceFirst(RegExp(r'\.?0+$'), '');
  return trimmed.startsWith('-') ? '−${trimmed.substring(1)}' : trimmed;
}
