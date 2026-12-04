import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const engine = FlexxEngine();

  FlexxDiagnostic diagnostic(String source) {
    try {
      engine.compile(source);
    } on FlexxDiagnostic catch (error) {
      return error;
    }

    throw StateError('Expected a structured Flexx diagnostic.');
  }

  test('reports unexpected lexical characters', () {
    final error = diagnostic('''
Flexx {
  print 10;
  @
}
''');

    expect(error.line, 3);
    expect(error.column, 3);
    expect(error.code, 'FLX1001');
  });

  test('reports unterminated strings', () {
    final error = diagnostic('Flexx {\n  print "unfinished');

    expect(error.code, 'FLX1003');
    expect(error.line, 2);
  });

  test('reports unterminated block comments', () {
    final error = diagnostic('Flexx {\n  /* unfinished');

    expect(error.code, 'FLX1002');
    expect(error.line, 2);
  });

  test('reports parser errors with structured codes', () {
    final error = diagnostic('Flexx { print ; }');

    expect(error.code, 'FLX2001');
    expect(error.line, greaterThan(0));
    expect(error.column, greaterThan(0));
  });

  test('tracks positions across multiline comments', () {
    final error = diagnostic('''
Flexx {
  /* first
     second
     third */
  @
}
''');

    expect(error.line, 5);
    expect(error.column, 3);
  });

  test('reports positions with Windows line endings', () {
    final error = diagnostic('Flexx {\r\n  print 10;\r\n  @\r\n}');

    expect(error.line, 3);
    expect(error.column, 3);
  });

  test('diagnostic source positions remain positive', () {
    final error = diagnostic('Flexx {');

    expect(error.line, greaterThanOrEqualTo(1));
    expect(error.column, greaterThanOrEqualTo(1));
  });

  test('structured diagnostics serialize successfully', () {
    final error = diagnostic('Flexx { print ; }');

    final encoded = error.toJson();

    expect(encoded['code'], 'FLX2001');
    expect(encoded['line'], greaterThan(0));
    expect(encoded['column'], greaterThan(0));
  });
}
