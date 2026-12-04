import 'package:flutter/services.dart';

class FlexxInputFormatter extends TextInputFormatter {
  static const pairs = {'(': ')', '[': ']', '{': '}', '"': '"'};

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!newValue.composing.isCollapsed ||
        !oldValue.selection.isValid ||
        !newValue.selection.isValid ||
        !newValue.selection.isCollapsed) {
      return newValue;
    }

    final start = oldValue.selection.start;
    final end = oldValue.selection.end;

    final insertedLength =
        newValue.text.length - oldValue.text.length + (end - start);

    if (insertedLength != 1 || newValue.selection.extentOffset != start + 1) {
      return newValue;
    }

    final character = newValue.text[start];

    final before = oldValue.text.substring(0, start);
    final after = oldValue.text.substring(end);

    if (start == end &&
        pairs.values.contains(character) &&
        after.startsWith(character)) {
      return oldValue.copyWith(
        selection: TextSelection.collapsed(offset: start + 1),
      );
    }

    if (pairs.containsKey(character)) {
      final selected = oldValue.text.substring(start, end);
      final closing = pairs[character]!;

      return TextEditingValue(
        text: '$before$character$selected$closing$after',
        selection: TextSelection.collapsed(offset: start + 1 + selected.length),
      );
    }

    if (character == '\n') {
      final currentLine = before.split('\n').last;

      final indentation = RegExp(r'^[ \t]*').firstMatch(currentLine)!.group(0)!;

      final opensBlock = currentLine.trimRight().endsWith('{');

      final innerIndent = opensBlock ? '$indentation    ' : indentation;

      final closesBlock = opensBlock && after.startsWith('}');

      final inserted = closesBlock
          ? '\n$innerIndent\n$indentation'
          : '\n$innerIndent';

      return TextEditingValue(
        text: '$before$inserted$after',
        selection: TextSelection.collapsed(
          offset: start + 1 + innerIndent.length,
        ),
      );
    }

    return newValue;
  }
}
