import 'debugger_gutter.dart';
import '../../core/models/compiler_diagnostic.dart';
import 'flexx_input_formatter.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models/editor_document.dart';
import '../../core/theme/studio_theme.dart';

class CodeEditor extends StatefulWidget {
  final bool readOnly;
  final Set<int> breakpoints;
  final Set<int> unresolvedBreakpoints;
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
    this.unresolvedBreakpoints = const <int>{},
    this.executionLine,
    this.onToggleBreakpoint,

    this.fontSize = 14,
    this.diagnostics = const [],
  });

  @override
  State<CodeEditor> createState() => _CodeEditorState();
}

class _CodeEditorState extends State<CodeEditor> {
  TextPainter? _layout;
  (String, double, TextStyle, TextScaler, TextDirection)? _layoutKey;
  List<int> _starts = const [0];

  double _lineTop(int line) {
    final layout = _layout!;
    final offset = _starts[(line - 1).clamp(0, _starts.length - 1)];
    return layout.getOffsetForCaret(TextPosition(offset: offset), Rect.zero).dy;
  }

  @override
  Widget build(BuildContext context) {
    final document = widget.document;
    document.controller.readOnly = widget.readOnly;
    final style = TextStyle(
      fontFamily: 'monospace',
      fontSize: widget.fontSize,
      height: 1.5,
      color: Theme.of(context).colorScheme.onSurface,
    );
    final strut = StrutStyle.fromTextStyle(style, forceStrutHeight: true);
    final errorLines = {
      for (final diagnostic in widget.diagnostics)
        if (diagnostic.file == document.path && diagnostic.severity == 'error')
          diagnostic.line,
    };

    return ColoredBox(
      color: StudioTheme.editor(context),
      child: LayoutBuilder(
        builder: (context, constraints) {
          const gutterWidth = 76.0;
          const padding = EdgeInsets.fromLTRB(14, 12, 14, 12);
          // RenderEditable reserves room for the cursor and its margin.
          final width =
              (constraints.maxWidth - gutterWidth - 1 - padding.horizontal - 3)
                  .clamp(1.0, double.infinity);
          final text = document.controller.text;
          final scaler = MediaQuery.textScalerOf(context);
          final direction = Directionality.of(context);
          final key = (text, width, style, scaler, direction);
          if (_layoutKey != key) {
            if (_layoutKey?.$1 != text) {
              _starts = [
                0,
                for (final match in '\n'.allMatches(text)) match.end,
              ];
            }
            _layout?.dispose();
            _layout = TextPainter(
              text: TextSpan(text: text, style: style),
              strutStyle: strut,
              textDirection: direction,
              textScaler: scaler,
            )..layout(maxWidth: width);
            _layoutKey = key;
          }
          document.lineTop = _lineTop;

          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DebuggerGutter(
                lineCount: _starts.length,
                currentLine: document.line,
                scrollController: document.scrollController,
                fontSize: widget.fontSize,
                lineTop: _lineTop,
                visualLineHeight: _layout!.preferredLineHeight,
                executionLine: widget.executionLine,
                breakpoints: widget.breakpoints,
                unresolvedBreakpoints: widget.unresolvedBreakpoints,
                errorLines: errorLines,
                onToggleBreakpoint: widget.onToggleBreakpoint,
              ),
              VerticalDivider(width: 1, color: Theme.of(context).dividerColor),
              Expanded(
                child: CallbackShortcuts(
                  bindings: {
                    if (!widget.readOnly)
                      const SingleActivator(LogicalKeyboardKey.tab): () {
                        final controller = document.controller;
                        final selection = controller.selection;
                        if (!selection.isValid) return;
                        controller.value = TextEditingValue(
                          text: controller.text.replaceRange(
                            selection.start,
                            selection.end,
                            '    ',
                          ),
                          selection: TextSelection.collapsed(
                            offset: selection.start + 4,
                          ),
                        );
                      },
                  },
                  child: TextField(
                    readOnly: widget.readOnly,
                    key: ValueKey('editor:${document.path}'),
                    controller: document.controller,
                    scrollController: document.scrollController,
                    expands: true,
                    maxLines: null,
                    minLines: null,
                    keyboardType: TextInputType.multiline,
                    textAlignVertical: TextAlignVertical.top,
                    inputFormatters: [
                      if (document.isSource) FlexxInputFormatter(),
                    ],
                    autocorrect: false,
                    enableSuggestions: false,
                    smartQuotesType: SmartQuotesType.disabled,
                    smartDashesType: SmartDashesType.disabled,
                    style: style,
                    strutStyle: strut,
                    decoration: const InputDecoration(
                      isCollapsed: true,
                      contentPadding: padding,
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

  @override
  void dispose() {
    widget.document.lineTop = null;
    _layout?.dispose();
    super.dispose();
  }
}
