import 'package:flexx_studio/features/editor/debugger_gutter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('displays registered breakpoints', (tester) async {
    final controller = ScrollController();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DebuggerGutter(
            lineCount: 10,
            currentLine: 1,
            scrollController: controller,
            breakpoints: const {3, 5},
            onToggleBreakpoint: (_) {},
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.circle), findsNWidgets(2));

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('displays the suspended execution marker', (tester) async {
    final controller = ScrollController();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DebuggerGutter(
            lineCount: 10,
            currentLine: 1,
            executionLine: 4,
            scrollController: controller,
            onToggleBreakpoint: (_) {},
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.arrow_right), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('toggles a breakpoint through gutter interaction', (
    tester,
  ) async {
    final controller = ScrollController();

    int? selected;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DebuggerGutter(
            lineCount: 10,
            currentLine: 1,
            scrollController: controller,
            onToggleBreakpoint: (line) {
              selected = line;
            },
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Add breakpoint at line 3'));

    expect(selected, 3);

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('supports breakpoint removal', (tester) async {
    final controller = ScrollController();

    int? selected;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DebuggerGutter(
            lineCount: 10,
            currentLine: 1,
            breakpoints: const {5},
            scrollController: controller,
            onToggleBreakpoint: (line) {
              selected = line;
            },
          ),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Remove breakpoint at line 5'));

    expect(selected, 5);

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
}
