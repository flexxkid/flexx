import 'package:flexx_studio/core/models/editor_document.dart';
import 'package:flexx_studio/features/editor/code_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('wrapped lines keep breakpoint and viewport positions aligned', (
    tester,
  ) async {
    final text = '${'long source line ' * 6}\nprint 2;\nprint 3;';
    final document = EditorDocument(path: '/tmp/wrapped.flexx', content: text);
    final selected = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 330,
            height: 450,
            child: Material(
              child: CodeEditor(
                document: document,
                onToggleBreakpoint: selected.add,
              ),
            ),
          ),
        ),
      ),
    );

    final render = tester
        .state<EditableTextState>(find.byType(EditableText))
        .renderEditable;
    final offset = text.indexOf('\n') + 1;
    final caret = render.localToGlobal(
      render.getLocalRectForCaret(TextPosition(offset: offset)).topLeft,
    );
    final marker = find.byTooltip('Add breakpoint at line 2');
    final markerTop = tester.getTopLeft(marker).dy;
    expect(markerTop, greaterThan(40));
    expect((markerTop - caret.dy).abs(), lessThan(6));
    await tester.tap(marker);
    expect(selected, [2]);

    await tester.pumpWidget(const SizedBox());
    document.dispose();
  });

  testWidgets('read-only editors reject Tab and direct controller mutations', (
    tester,
  ) async {
    final document = EditorDocument(
      path: '/tmp/readonly.flexx',
      content: 'Flexx {}',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: CodeEditor(document: document, readOnly: true)),
      ),
    );
    await tester.tap(find.byType(TextField));
    document.controller.selection = const TextSelection.collapsed(offset: 5);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    document.controller.text = 'changed';
    expect(document.controller.text, 'Flexx {}');
    await tester.pumpWidget(const SizedBox());
    document.dispose();
  });
}
