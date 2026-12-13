enum DiagnosticStage { lexer, parser, compiler, runtime }

class FlexxDiagnostic extends FormatException {
  final String code;
  final DiagnosticStage stage;
  final String description;
  final int line;
  final int column;
  final int length;
  final String? file;
  final int? insertionLine;
  final int? insertionColumn;
  final String? insertionText;

  FlexxDiagnostic({
    required this.code,
    required this.stage,
    required this.description,
    required this.line,
    required this.column,
    this.length = 1,
    this.file,
    this.insertionLine,
    this.insertionColumn,
    this.insertionText,
  }) : super('$description Line $line, column $column.');

  Map<String, Object> toJson() => {
    'code': code,
    'stage': stage.name,
    'severity': 'error',
    'message': description,
    'line': line,
    'column': column,
    'length': length,
    'file': ?file,
    if (insertionLine != null &&
        insertionColumn != null &&
        insertionText != null)
      'fix': {
        'line': insertionLine!,
        'column': insertionColumn!,
        'text': insertionText!,
      },
  };
}
