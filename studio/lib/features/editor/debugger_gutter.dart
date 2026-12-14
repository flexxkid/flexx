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
  final Set<int> unresolvedBreakpoints;

  final ValueChanged<int>? onToggleBreakpoint;
  final double Function(int)? lineTop;
  final double? visualLineHeight;

  const DebuggerGutter({
    super.key,
    required this.lineCount,
    required this.currentLine,
    required this.scrollController,
    this.onToggleBreakpoint,
    this.lineTop,
    this.visualLineHeight,
    this.executionLine,
    this.breakpoints = const <int>{},
    this.errorLines = const <int>{},
    this.unresolvedBreakpoints = const <int>{},
    this.fontSize = 14,
    this.topPadding = 12,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final lineHeight = visualLineHeight ?? fontSize * 1.5;
    double top(int index) =>
        topPadding + (lineTop?.call(index + 1) ?? index * lineHeight);
    int firstAtOrAfter(double position) {
      var low = 0;
      var high = lineCount;
      while (low < high) {
        final middle = (low + high) ~/ 2;
        if (top(middle) < position) {
          low = middle + 1;
        } else {
          high = middle;
        }
      }
      return low;
    }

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

              final firstLine = (firstAtOrAfter(offset) - 1).clamp(
                0,
                lineCount,
              );
              final lastLine = firstAtOrAfter(offset + constraints.maxHeight);

              return ClipRect(
                child: Stack(
                  children: [
                    for (var index = firstLine; index < lastLine; index++)
                      Positioned(
                        top: top(index) - offset,
                        left: 0,
                        right: 0,
                        height: index + 1 == lineCount
                            ? lineHeight
                            : top(index + 1) - top(index),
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
    final unresolved = unresolvedBreakpoints.contains(line);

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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (onToggleBreakpoint != null)
            Tooltip(
              message: unresolved
                  ? 'Remove unverified breakpoint at line $line (no executable location)'
                  : marked
                  ? 'Remove breakpoint at line $line'
                  : 'Add breakpoint at line $line',
              child: InkWell(
                onTap: () => onToggleBreakpoint!(line),
                child: SizedBox(
                  width: 25,
                  height: visualLineHeight ?? fontSize * 1.5,
                  child: Icon(
                    executing
                        ? Icons.arrow_right
                        : marked && !unresolved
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
