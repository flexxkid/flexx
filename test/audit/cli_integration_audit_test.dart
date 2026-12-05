import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

void main() {
  late Directory workspace;

  setUp(() {
    workspace = Directory.systemTemp.createTempSync('flexx-cli-audit-');
  });

  tearDown(() {
    if (workspace.existsSync()) {
      workspace.deleteSync(recursive: true);
    }
  });

  File source(String content, {String name = 'main.flexx'}) {
    return File('${workspace.path}/$name')..writeAsStringSync(content);
  }

  Future<ProcessResult> cli(List<String> arguments) {
    return Process.run(
      Platform.resolvedExecutable,
      ['run', 'bin/flexx.dart', ...arguments],
      workingDirectory: Directory.current.path,
    ).timeout(const Duration(seconds: 30));
  }

  test('reports the compiler version', () async {
    final result = await cli(['--version']);

    expect(result.exitCode, 0);
    expect(result.stdout.toString(), contains('0.8.0-dev'));
  });

  test('displays command help', () async {
    final result = await cli(['--help']);

    expect(result.exitCode, 0);
    expect(result.stdout.toString(), contains('run'));
    expect(result.stdout.toString(), contains('build'));
    expect(result.stdout.toString(), contains('debug'));
    expect(result.stdout.toString(), contains('optimize'));
  });

  test('rejects unknown commands', () async {
    final result = await cli(['unknown-command']);

    expect(result.exitCode, isNot(0));
  });

  test('rejects missing source arguments', () async {
    final result = await cli(['run']);

    expect(result.exitCode, isNot(0));
  });

  test('rejects missing source files', () async {
    final result = await cli(['run', '${workspace.path}/missing.flexx']);

    expect(result.exitCode, isNot(0));
  });

  test('executes valid source', () async {
    final file = source('Flexx { print 42; }');

    final result = await cli(['run', file.path]);

    expect(result.exitCode, 0);
    expect(result.stdout.toString().trim(), '42.0');
  });

  test('rejects invalid source syntax', () async {
    final file = source('Flexx { print ; }');

    final result = await cli(['run', file.path]);

    expect(result.exitCode, isNot(0));
  });

  test('rejects semantic errors', () async {
    final file = source('Flexx { print missing; }');

    final result = await cli(['check', file.path]);

    expect(result.exitCode, isNot(0));
  });

  test('checks valid source successfully', () async {
    final file = source('Flexx { print 42; }');

    final result = await cli(['check', file.path]);

    expect(result.exitCode, 0);
  });

  test('builds executable bytecode artifacts', () async {
    final file = source('Flexx { print 42; }');

    final output = '${workspace.path}/main.fxb';

    final result = await cli(['build', file.path, '-o', output]);

    expect(result.exitCode, 0);
    expect(File(output).existsSync(), isTrue);

    final document = jsonDecode(File(output).readAsStringSync());

    expect(document['magic'], 'FLEXX_BYTECODE');
    expect(document['version'], 4);
  });

  test('executes compiled bytecode artifacts', () async {
    final file = source('Flexx { print 42; }');

    final output = '${workspace.path}/main.fxb';

    final build = await cli(['build', file.path, '-o', output]);

    expect(build.exitCode, 0);

    final result = await cli(['run', output]);

    expect(result.exitCode, 0);
    expect(result.stdout.toString().trim(), '42.0');
  });

  test('inspects compiled artifacts', () async {
    final file = source('Flexx { print 42; }');

    final output = '${workspace.path}/main.fxb';

    final build = await cli(['build', file.path, '-o', output]);

    expect(build.exitCode, 0);

    final result = await cli(['inspect', output]);

    expect(result.exitCode, 0);
    expect(result.stdout.toString(), isNotEmpty);
  });

  test('rejects malformed bytecode artifacts', () async {
    final file = File('${workspace.path}/invalid.fxb');

    file.writeAsStringSync('{"invalid": true}');

    final result = await cli(['run', file.path]);

    expect(result.exitCode, isNot(0));
  });

  test('produces valid optimizer JSON reports', () async {
    final file = source('Flexx { print 10 + 20 + 30; }');

    final result = await cli(['optimize', file.path, '--json']);

    expect(result.exitCode, 0);

    final report = jsonDecode(result.stdout.toString());

    expect(report['originalInstructions'], isA<int>());
    expect(report['optimizedInstructions'], isA<int>());

    expect(
      report['optimizedInstructions'],
      lessThanOrEqualTo(report['originalInstructions']),
    );
  });

  test('creates optimized executable artifacts', () async {
    final file = source('Flexx { print 10 + 20 + 30; }');

    final output = '${workspace.path}/optimized.fxb';

    final result = await cli(['optimize', file.path, '-o', output]);

    expect(result.exitCode, 0);
    expect(File(output).existsSync(), isTrue);

    final execution = await cli(['run', output]);

    expect(execution.exitCode, 0);
    expect(execution.stdout.toString().trim(), '60.0');
  });

  test('supports paths containing spaces', () async {
    final file = source(
      'Flexx { print 42; }',
      name: 'source with spaces.flexx',
    );

    final result = await cli(['run', file.path]);

    expect(result.exitCode, 0);
    expect(result.stdout.toString().trim(), '42.0');
  });

  test('prevents optimizer overwriting its source input', () async {
    final file = source('Flexx { print 42; }');

    final original = file.readAsStringSync();

    final result = await cli(['optimize', file.path, '-o', file.path]);

    expect(result.exitCode, isNot(0));
    expect(file.readAsStringSync(), original);
  });
}
