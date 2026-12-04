import 'flexx_highlighter.dart';

enum CompletionKind { keyword, function, variable, constant, module, builtin }

class CompletionItem {
  final String name;
  final CompletionKind kind;

  const CompletionItem(this.name, this.kind);
}

class CompletionEngine {
  static String prefix(String source, int offset) {
    final safeOffset = offset.clamp(0, source.length).toInt();

    return RegExp(r'[A-Za-z_][A-Za-z0-9_]*$')
            .firstMatch(source.substring(0, safeOffset))
            ?.group(0) ??
        '';
  }

  static List<CompletionItem> suggestions(String source, int offset) {
    final query = prefix(source, offset).toLowerCase();

    final items = <String, CompletionItem>{};

    void add(String name, CompletionKind kind) {
      items[name] = CompletionItem(name, kind);
    }

    for (final name in FlexxHighlighter.keywords) {
      add(name, CompletionKind.keyword);
    }

    for (final name in FlexxHighlighter.builtins) {
      add(name, CompletionKind.builtin);
    }

    for (final name in FlexxHighlighter.literals) {
      add(name, CompletionKind.constant);
    }

    // Remove strings and comments while preserving their positions.
    final sanitized = source.replaceAllMapped(FlexxHighlighter.pattern, (
      match,
    ) {
      final token = match.group(0)!;

      if (token.startsWith('"') ||
          token.startsWith('//') ||
          token.startsWith('/*')) {
        return ' ' * token.length;
      }

      return token;
    });

    final declarations = RegExp(
      r'\b(let|const|fn|as)\s+([A-Za-z_][A-Za-z0-9_]*)',
    );

    for (final match in declarations.allMatches(sanitized)) {
      final name = match.group(2)!;

      final kind = switch (match.group(1)) {
        'fn' => CompletionKind.function,
        'const' => CompletionKind.constant,
        'as' => CompletionKind.module,
        _ => CompletionKind.variable,
      };

      add(name, kind);
    }

    final results = items.values.where((item) {
      return item.name.toLowerCase().startsWith(query);
    }).toList();

    results.sort((a, b) {
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    return results.take(50).toList();
  }
}
