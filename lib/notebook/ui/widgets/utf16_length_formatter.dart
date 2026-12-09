import 'dart:math' as math;

import 'package:flutter/services.dart';

/// Caps a field at [maxLength] UTF-16 code units, the count Dart and
/// JavaScript `.length` give, so the field, the repository and the API
/// agree. Flutter's own `maxLength` counts user-visible characters, which
/// lets Khmer clusters and emoji go past what the repository takes.
///
/// It never cuts between the two halves of a surrogate pair.
class Utf16LengthLimitingFormatter extends TextInputFormatter {
  const Utf16LengthLimitingFormatter(this.maxLength);

  final int maxLength;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.length <= maxLength) return newValue;
    // Already full and typing more: keep what was there, caret included.
    if (oldValue.text.length == maxLength && oldValue.selection.isCollapsed) {
      return oldValue;
    }
    final text = truncateUtf16(newValue.text, maxLength);
    int clamp(int offset) => math.min(math.max(offset, -1), text.length);
    return TextEditingValue(
      text: text,
      selection: newValue.selection.copyWith(
        baseOffset: clamp(newValue.selection.baseOffset),
        extentOffset: clamp(newValue.selection.extentOffset),
      ),
    );
  }
}

/// [text] cut to at most [maxLength] UTF-16 units, one less when the cut
/// would leave half of a surrogate pair.
String truncateUtf16(String text, int maxLength) {
  if (text.length <= maxLength) return text;
  var end = maxLength;
  if (end > 0 && _isHighSurrogate(text.codeUnitAt(end - 1))) end--;
  return text.substring(0, end);
}

bool _isHighSurrogate(int unit) => unit >= 0xD800 && unit <= 0xDBFF;
