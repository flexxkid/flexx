enum DiagnosticStage { lexer, parser, compiler, runtime }

class FlexxDiagnostic extends FormatException {
  final String code;
  final DiagnosticStage stage;
  final String description;
  final int line;
  final int column;
  final int length;

  FlexxDiagnostic({
    required this.code,
    required this.stage,
    required this.description,
    required this.line,
    required this.column,
    this.length = 1,
  }) : super('$description Line $line, column $column.');

  Map<String, Object> toJson() => {
    'code': code,
    'stage': stage.name,
    'severity': 'error',
    'message': description,
    'line': line,
    'column': column,
    'length': length,
  };
}
