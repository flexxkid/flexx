import 'dart:convert';

class CompilerDiagnostic {
  final String code;
  final String message;
  final String file;
  final String severity;
  final String stage;
  final int line;
  final int column;
  final int length;

  const CompilerDiagnostic({
    required this.code,
    required this.message,
    required this.file,
    required this.severity,
    required this.stage,
    required this.line,
    required this.column,
    required this.length,
  });

  factory CompilerDiagnostic.fromJson(Map<String, dynamic> json) {
    return CompilerDiagnostic(
      code: json['code']?.toString() ?? 'UNKNOWN',
      message: json['message']?.toString() ?? 'Unknown error',
      file: json['file']?.toString() ?? '',
      severity: json['severity']?.toString() ?? 'error',
      stage: json['stage']?.toString() ?? 'compiler',
      line: (json['line'] as num?)?.toInt() ?? 1,
      column: (json['column'] as num?)?.toInt() ?? 1,
      length: (json['length'] as num?)?.toInt() ?? 1,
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
