import 'package:flutter/material.dart';

class DebuggerGutter extends StatelessWidget {
  final int lineCount;
  final int currentLine;
  final int? executionLine;

  final double fontSize;
  final double topPadding;

  final ScrollController scrollController;

  final Set<int> breakpoints;
  final Set<int> errorLines;

  final ValueChanged<int> onToggleBreakpoint;

  const DebuggerGutter({
    super.key,
    required this.lineCount,
    required this.currentLine,
    required this.scrollController,
    required this.onToggleBreakpoint,
    this.executionLine,
    this.breakpoints = const <int>{},
    this.errorLines = const <int>{},
    this.fontSize = 14,
    this.topPadding = 12,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final lineHeight = fontSize * 1.5;

    return SizedBox(
      width: 76,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return AnimatedBuilder(
            animation: scrollController,
            builder: (context, _) {
              final offset = scrollController.hasClients
                  ? scrollController.offset
                  : 0.0;

              final firstLine = ((offset - topPadding) / lineHeight)
                  .floor()
                  .clamp(0, lineCount)
                  .toInt();

              final visibleCount =
                  (constraints.maxHeight / lineHeight).ceil() + 2;

              final lastLine = (firstLine + visibleCount)
                  .clamp(0, lineCount)
                  .toInt();

              return ClipRect(
                child: Stack(
                  children: [
                    for (var index = firstLine; index < lastLine; index++)
                      Positioned(
                        top: topPadding + index * lineHeight - offset,
                        left: 0,
                        right: 0,
                        height: lineHeight,
                        child: _line(theme, index + 1),
                      ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _line(ThemeData theme, int line) {
    final marked = breakpoints.contains(line);

    final executing = executionLine == line;

    final selected = currentLine == line;

    final hasError = errorLines.contains(line);

    final numberColor = executing
        ? Colors.amber
        : hasError
        ? theme.colorScheme.error
        : selected
        ? theme.colorScheme.primary
        : theme.colorScheme.onSurface.withValues(alpha: 0.55);

    return ColoredBox(
      color: executing
          ? Colors.amber.withValues(alpha: 0.13)
          : Colors.transparent,
      child: Row(
        children: [
          Tooltip(
            message: marked
                ? 'Remove breakpoint at line $line'
                : 'Add breakpoint at line $line',
            child: InkWell(
              onTap: () => onToggleBreakpoint(line),
              child: SizedBox(
                width: 25,
                height: double.infinity,
                child: Icon(
                  executing
                      ? Icons.arrow_right
                      : marked
                      ? Icons.circle
                      : Icons.circle_outlined,
                  size: executing ? 21 : 12,
                  color: executing
                      ? Colors.amber
                      : marked
                      ? Colors.redAccent
                      : theme.colorScheme.onSurface.withValues(alpha: 0.14),
                ),
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                '$line',
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: numberColor,
                  fontFamily: 'monospace',
                  fontSize: fontSize,
                  height: 1.5,
                  fontWeight: executing || selected
                      ? FontWeight.bold
                      : FontWeight.normal,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
