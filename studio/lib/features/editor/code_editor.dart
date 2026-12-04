import 'debugger_gutter.dart';
import '../../core/models/compiler_diagnostic.dart';
import 'flexx_input_formatter.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models/editor_document.dart';
import '../../core/theme/studio_theme.dart';

class CodeEditor extends StatelessWidget {
  final bool readOnly;
  final Set<int> breakpoints;
  final int? executionLine;
  final ValueChanged<int>? onToggleBreakpoint;

  final EditorDocument document;
  final double fontSize;
  final List<CompilerDiagnostic> diagnostics;

  const CodeEditor({
    super.key,
    required this.document,
    this.readOnly = false,
    this.breakpoints = const <int>{},
    this.executionLine,
    this.onToggleBreakpoint,

    this.fontSize = 14,
    this.diagnostics = const [],
  });

  @override
  Widget build(BuildContext context) {
    final lineHeight = fontSize * 1.5;

    final errorLines = diagnostics
        .where((item) {
          return item.file == document.path && item.severity == 'error';
        })
        .map((item) => item.line)
        .toSet();

    return ColoredBox(
      color: StudioTheme.editor(context),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (onToggleBreakpoint != null)
                DebuggerGutter(
                  lineCount: document.lineCount,
                  currentLine: document.line,
                  scrollController: document.scrollController,
                  fontSize: fontSize,
                  executionLine: executionLine,
                  breakpoints: breakpoints,
                  errorLines: {
                    for (final diagnostic in diagnostics)
                      if (diagnostic.file == document.path &&
                          diagnostic.severity == 'error')
                        diagnostic.line,
                  },
                  onToggleBreakpoint: onToggleBreakpoint!,
                )
              else
                SizedBox(
                  width: 54,
                  child: ClipRect(
                    child: AnimatedBuilder(
                      animation: Listenable.merge([
                        document.controller,
                        document.scrollController,
                      ]),
                      builder: (context, child) {
                        final offset = document.scrollController.hasClients
                            ? document.scrollController.offset
                            : 0.0;

                        return CustomPaint(
                          painter: _LineNumberPainter(
                            lineCount: document.lineCount,
                            currentLine: document.line,
                            scrollOffset: offset,
                            lineHeight: lineHeight,
                            color: StudioTheme.muted(context),
                            activeColor: StudioTheme.accent,
                            errorLines: errorLines,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              VerticalDivider(width: 1, color: Theme.of(context).dividerColor),
              Expanded(
                child: CallbackShortcuts(
                  bindings: {
                    const SingleActivator(LogicalKeyboardKey.tab): () {
                      final controller = document.controller;
                      final selection = controller.selection;

                      if (!selection.isValid) return;

                      final updated = controller.text.replaceRange(
                        selection.start,
                        selection.end,
                        '    ',
                      );

                      controller.value = TextEditingValue(
                        text: updated,
                        selection: TextSelection.collapsed(
                          offset: selection.start + 4,
                        ),
                      );
                    },
                  },
                  child: TextField(
                    readOnly: readOnly,
                    key: ValueKey('editor:${document.path}'),
                    controller: document.controller,
                    scrollController: document.scrollController,
                    expands: true,
                    maxLines: null,
                    minLines: null,
                    keyboardType: TextInputType.multiline,
                    textAlignVertical: TextAlignVertical.top,
                    inputFormatters: [
                      if (document.name.endsWith('.flexx'))
                        FlexxInputFormatter(),
                    ],
                    autocorrect: false,
                    enableSuggestions: false,
                    smartQuotesType: SmartQuotesType.disabled,
                    smartDashesType: SmartDashesType.disabled,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: fontSize,
                      height: 1.5,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    strutStyle: StrutStyle(
                      fontFamily: 'monospace',
                      fontSize: fontSize,
                      height: 1.5,
                      forceStrutHeight: true,
                    ),
                    decoration: const InputDecoration(
                      isCollapsed: true,
                      contentPadding: EdgeInsets.fromLTRB(14, 12, 14, 12),
                      border: InputBorder.none,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _LineNumberPainter extends CustomPainter {
  final int lineCount;
  final int currentLine;
  final double scrollOffset;
  final double lineHeight;
  final Color color;
  final Color activeColor;
  final Set<int> errorLines;

  const _LineNumberPainter({
    required this.lineCount,
    required this.currentLine,
    required this.scrollOffset,
    required this.lineHeight,
    required this.color,
    required this.activeColor,
    required this.errorLines,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final first = (scrollOffset / lineHeight)
        .floor()
        .clamp(0, lineCount)
        .toInt();

    final last = (first + size.height / lineHeight + 2)
        .ceil()
        .clamp(0, lineCount)
        .toInt();

    for (var index = first; index < last; index++) {
      final number = index + 1;

      if (number == currentLine) {
        canvas.drawRect(
          Rect.fromLTWH(
            0,
            12 + index * lineHeight - scrollOffset,
            size.width,
            lineHeight,
          ),
          Paint()..color = activeColor.withValues(alpha: 0.10),
        );
      }

      final painter = TextPainter(
        text: TextSpan(
          text: '$number',
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 12,
            color: errorLines.contains(number)
                ? Colors.redAccent
                : number == currentLine
                ? activeColor
                : color,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      painter.paint(
        canvas,
        Offset(
          size.width - painter.width - 12,
          12 + index * lineHeight - scrollOffset,
        ),
      );

      painter.dispose();
    }
  }

  @override
  bool shouldRepaint(covariant _LineNumberPainter oldDelegate) {
    return oldDelegate.errorLines != errorLines ||
        oldDelegate.lineHeight != lineHeight ||
        oldDelegate.lineCount != lineCount ||
        oldDelegate.currentLine != currentLine ||
        oldDelegate.scrollOffset != scrollOffset ||
        oldDelegate.color != color ||
        oldDelegate.activeColor != activeColor;
  }
}
