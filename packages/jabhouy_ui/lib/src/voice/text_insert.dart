import 'package:flutter/services.dart';

/// [value] with [spoken] in place of its selection (the end when the field
/// was never focused), spaced from the words around it.
TextEditingValue insertDictation(TextEditingValue value, String spoken) {
  final text = value.text;
  final sel = value.selection.isValid
      ? value.selection
      : TextSelection.collapsed(offset: text.length);
  final before = text.substring(0, sel.start);
  final after = text.substring(sel.end);
  final lead = before.isEmpty || before.trimRight() != before ? '' : ' ';
  final trail = after.isEmpty || after.trimLeft() != after ? '' : ' ';
  final inserted = '$lead$spoken$trail';
  return TextEditingValue(
    text: '$before$inserted$after',
    selection: TextSelection.collapsed(offset: sel.start + inserted.length),
  );
}
