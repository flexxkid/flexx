import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flexx_studio/core/models/editor_document.dart';
import 'package:flexx_studio/features/editor/flexx_highlighter.dart';
import 'package:flexx_studio/features/editor/flexx_input_formatter.dart';

void main() {
  final formatter = FlexxInputFormatter();

  TextEditingValue editingValue(String text, int offset) {
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: offset),
    );
  }

  group('Editor assistance', () {
    test('automatically closes parentheses', () {
      final result = formatter.formatEditUpdate(
        editingValue('', 0),
        editingValue('(', 1),
      );

      expect(result.text, '()');
      expect(result.selection.extentOffset, 1);
    });

    test('automatically closes braces', () {
      final result = formatter.formatEditUpdate(
        editingValue('', 0),
        editingValue('{', 1),
      );

      expect(result.text, '{}');
    });

    test('automatically closes brackets', () {
      final result = formatter.formatEditUpdate(
        editingValue('', 0),
        editingValue('[', 1),
      );

      expect(result.text, '[]');
    });

    test('automatically closes quotation marks', () {
      final result = formatter.formatEditUpdate(
        editingValue('', 0),
        editingValue('"', 1),
      );

      expect(result.text, '""');
    });

    test('skips existing closing bracket', () {
      final result = formatter.formatEditUpdate(
        editingValue('()', 1),
        editingValue('())', 2),
      );

      expect(result.text, '()');
      expect(result.selection.extentOffset, 2);
    });

    test('retains indentation', () {
      final result = formatter.formatEditUpdate(
        editingValue('    x;', 6),
        editingValue('    x;\n', 7),
      );

      expect(result.text, '    x;\n    ');
    });

    test('increases indentation after opening brace', () {
      final result = formatter.formatEditUpdate(
        editingValue('Flexx {', 7),
        editingValue('Flexx {\n', 8),
      );

      expect(result.text, 'Flexx {\n    ');
    });

    test('indents inside matching braces', () {
      final result = formatter.formatEditUpdate(
        editingValue('Flexx {}', 7),
        editingValue('Flexx {\n}', 8),
      );

      expect(result.text, 'Flexx {\n    \n}');
    });
  });

  group('Syntax recognition', () {
    test('recognizes Flexx control flow keywords', () {
      expect(
        FlexxHighlighter.keywords,
        containsAll(['for', 'while', 'break', 'continue']),
      );
    });

    test('recognizes module keywords', () {
      expect(
        FlexxHighlighter.keywords,
        containsAll(['import', 'export', 'as']),
      );
    });

    test('recognizes standard library functions', () {
      expect(
        FlexxHighlighter.builtins,
        containsAll(['input', 'sqrt', 'mean', 'stddev']),
      );
    });

    test('preserves complete strings during tokenization', () {
      final matches = FlexxHighlighter.pattern
          .allMatches('print "Hello Flexx";')
          .map((match) => match.group(0))
          .toList();

      expect(matches, contains('"Hello Flexx"'));
    });

    test('recognizes comments as complete tokens', () {
      final matches = FlexxHighlighter.pattern
          .allMatches('// let x = 10')
          .map((match) => match.group(0))
          .toList();

      expect(matches, ['// let x = 10']);
    });
  });

  group('Save As', () {
    late Directory directory;

    setUp(() {
      directory = Directory.systemTemp.createTempSync('flexx-save-as-');
    });

    tearDown(() {
      directory.deleteSync(recursive: true);
    });

    test('saves a copy and updates document path', () async {
      final original = File('${directory.path}/original.flexx');

      original.writeAsStringSync('Flexx {}');

      final document = EditorDocument(
        path: original.path,
        content: original.readAsStringSync(),
      );

      addTearDown(document.dispose);

      document.controller.text = 'Flexx { print "Updated"; }';

      final destination = '${directory.path}/updated.flexx';

      await document.saveAs(destination);

      expect(document.path, destination);
      expect(document.isDirty, isFalse);

      expect(File(destination).readAsStringSync(), document.controller.text);

      expect(original.readAsStringSync(), 'Flexx {}');
    });
  });
}
