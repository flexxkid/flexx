import 'package:flutter/material.dart';

class FlexxHighlighter extends TextEditingController {
  bool enabled;

  FlexxHighlighter({super.text, this.enabled = true});

  static const keywords = {
    'Flexx',
    'let',
    'const',
    'fn',
    'return',
    'print',
    'if',
    'else',
    'while',
    'for',
    'in',
    'break',
    'continue',
    'import',
    'export',
    'as',
  };

  static const literals = {'true', 'false', 'null', 'PI'};

  static const builtins = {
    'input',
    'number',
    'string',
    'boolean',
    'type',
    'length',
    'append',
    'remove',
    'contains',
    'keys',
    'values',
    'reverse',
    'sort',
    'sqrt',
    'pow',
    'abs',
    'round',
    'floor',
    'ceil',
    'sin',
    'cos',
    'tan',
    'log',
    'log10',
    'exp',
    'sum',
    'mean',
    'min',
    'max',
    'median',
    'variance',
    'stddev',
    'upper',
    'lower',
    'trim',
    'split',
    'join',
    'replace',
    'substring',
    'startsWith',
    'endsWith',
    'repeat',
  };

  static final RegExp pattern = RegExp(
    r'//[^\n]*|/\*[\s\S]*?(?:\*/|$)|'
    r'"(?:\\[\s\S]|[^"\\])*(?:"|$)|'
    r'\b\d+(?:\.\d+)?\b|'
    r'\b[A-Za-z_][A-Za-z0-9_]*\b|'
    r'[+\-*/%=!<>&|?:]+',
  );

  Color? tokenColor(String token, bool dark, bool function) {
    if (token.startsWith('//') || token.startsWith('/*')) {
      return dark ? const Color(0xFF778492) : const Color(0xFF66727F);
    }

    if (token.startsWith('"')) {
      return dark ? const Color(0xFFA6D89B) : const Color(0xFF287D38);
    }

    if (keywords.contains(token)) {
      return dark ? const Color(0xFFC69CF4) : const Color(0xFF773BB3);
    }

    if (literals.contains(token)) {
      return dark ? const Color(0xFF73D8D9) : const Color(0xFF087B85);
    }

    if (builtins.contains(token)) {
      return dark ? const Color(0xFFE5C578) : const Color(0xFF976300);
    }

    if (double.tryParse(token) != null) {
      return dark ? const Color(0xFFF0A875) : const Color(0xFFB65A19);
    }

    if (function) {
      return dark ? const Color(0xFF80BBF9) : const Color(0xFF245EB0);
    }

    if (RegExp(r'^[+\-*/%=!<>&|?:]+$').hasMatch(token)) {
      return dark ? const Color(0xFFF39BC2) : const Color(0xFFAD356F);
    }

    return null;
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (!enabled ||
        (withComposing &&
            value.isComposingRangeValid &&
            !value.composing.isCollapsed)) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }

    final dark = Theme.of(context).brightness == Brightness.dark;

    final spans = <TextSpan>[];

    var offset = 0;

    for (final match in pattern.allMatches(text)) {
      if (match.start > offset) {
        spans.add(TextSpan(text: text.substring(offset, match.start)));
      }

      final token = match.group(0)!;

      final remaining = text.substring(match.end);

      final function =
          RegExp(r'^[A-Za-z_]\w*$').hasMatch(token) &&
          remaining.trimLeft().startsWith('(');

      spans.add(
        TextSpan(
          text: token,
          style: TextStyle(color: tokenColor(token, dark, function)),
        ),
      );

      offset = match.end;
    }

    if (offset < text.length) {
      spans.add(TextSpan(text: text.substring(offset)));
    }

    return TextSpan(style: style, children: spans);
  }
}
