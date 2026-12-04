import 'package:flexx_studio/core/models/compiler_diagnostic.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses successful compiler validation', () {
    final diagnostics = CompilerDiagnostic.parse(
      '{"success":true,"diagnostics":[]}',
    );

    expect(diagnostics, isEmpty);
  });

  test('parses structured compiler errors', () {
    const response = '''
    {
      "success": false,
      "diagnostics": [
        {
          "code": "FLX4001",
          "stage": "compiler",
          "severity": "error",
          "message": "Undefined identifier.",
          "line": 3,
          "column": 10,
          "length": 7,
          "file": "/workspace/main.flexx"
        }
      ]
    }
    ''';

    final diagnostics = CompilerDiagnostic.parse(response);

    expect(diagnostics.length, 1);
    expect(diagnostics.first.code, 'FLX4001');
    expect(diagnostics.first.stage, 'compiler');
    expect(diagnostics.first.line, 3);
    expect(diagnostics.first.column, 10);
    expect(diagnostics.first.length, 7);
    expect(diagnostics.first.file, '/workspace/main.flexx');
  });

  test('rejects malformed JSON', () {
    expect(
      () => CompilerDiagnostic.parse('invalid JSON'),
      throwsFormatException,
    );
  });

  test('rejects invalid diagnostic structures', () {
    expect(
      () => CompilerDiagnostic.parse('{"success":true}'),
      throwsFormatException,
    );
  });

  test('provides defaults for optional diagnostic fields', () {
    final diagnostic = CompilerDiagnostic.fromJson({
      'message': 'Compiler error',
    });

    expect(diagnostic.line, 1);
    expect(diagnostic.column, 1);
    expect(diagnostic.severity, 'error');
  });
}
