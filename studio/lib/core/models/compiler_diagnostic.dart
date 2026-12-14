import 'dart:convert';

class DiagnosticFix {
  final int line;
  final int column;
  final String text;

  const DiagnosticFix(this.line, this.column, this.text);

  int? offsetIn(String source) {
    final lines = source.split('\n');
    if (line < 1 ||
        line > lines.length ||
        column < 1 ||
        column > lines[line - 1].length + 1) {
      return null;
    }

    var offset = column - 1;
    for (var index = 0; index < line - 1; index++) {
      offset += lines[index].length + 1;
    }
    return offset;
  }
}

class CompilerDiagnostic {
  final String code;
  final String message;
  final String file;
  final String severity;
  final String stage;
  final int line;
  final int column;
  final int length;
  final DiagnosticFix? fix;

  const CompilerDiagnostic({
    required this.code,
    required this.message,
    required this.file,
    required this.severity,
    required this.stage,
    required this.line,
    required this.column,
    required this.length,
    this.fix,
  });

  factory CompilerDiagnostic.fromJson(Map<String, dynamic> json) {
    final fix = switch (json) {
      {
        'code': 'FLX2001',
        'fix': {'line': int line, 'column': int column, 'text': ';'},
      } =>
        DiagnosticFix(line, column, ';'),
      _ => null,
    };
    return CompilerDiagnostic(
      code: json['code']?.toString() ?? 'UNKNOWN',
      message: json['message']?.toString() ?? 'Unknown error',
      file: json['file']?.toString() ?? '',
      severity: json['severity']?.toString() ?? 'error',
      stage: json['stage']?.toString() ?? 'compiler',
      line: (json['line'] as num?)?.toInt() ?? 1,
      column: (json['column'] as num?)?.toInt() ?? 1,
      length: (json['length'] as num?)?.toInt() ?? 1,
      fix: fix,
    );
  }

  static List<CompilerDiagnostic> parse(String source) {
    final document = jsonDecode(source);

    if (document is! Map<String, dynamic>) {
      throw const FormatException('Invalid compiler diagnostic response.');
    }

    final diagnostics = document['diagnostics'];

    if (diagnostics is! List) {
      throw const FormatException('Missing compiler diagnostics.');
    }

    return diagnostics.map((item) {
      return CompilerDiagnostic.fromJson(
        Map<String, dynamic>.from(item as Map),
      );
    }).toList();
  }
}
