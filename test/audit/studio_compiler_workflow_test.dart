import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

void main() {
  late Directory workspace;

  setUp(() async {
    workspace = await Directory.systemTemp.createTemp('Flexx Café ');
  });

  tearDown(() => workspace.delete(recursive: true));

  Future<File> write(String name, String source) =>
      File('${workspace.path}/$name').writeAsString(source);

  Future<ProcessResult> cli(List<String> arguments) => Process.run(
    Platform.resolvedExecutable,
    ['bin/flexx.dart', ...arguments],
  );

  Map<String, dynamic> report(ProcessResult result) =>
      jsonDecode(result.stdout as String) as Map<String, dynamic>;

  test(
    'Check attributes imported errors and locates the semicolon insertion',
    () async {
      final module = await write('score.flexx', '''
Flexx {
    export let score = 9 // a comment must remain a comment
}
''');
      final entry = await write('main.flexx', '''
Flexx { import "score.flexx" as scoring; print scoring.score; }
''');

      final invalid = await cli(['check', entry.path, '--json']);
      expect(invalid.exitCode, 1);
      final diagnostic = (report(invalid)['diagnostics'] as List).single as Map;
      expect(diagnostic['file'], await module.resolveSymbolicLinks());
      expect(diagnostic['line'], 3);
      expect(diagnostic['fix'], {'line': 2, 'column': 25, 'text': ';'});

      await module.writeAsString('Flexx { export let score = absent; }');
      final semantic = report(await cli(['check', entry.path, '--json']));
      expect(
        (semantic['diagnostics'] as List).single,
        containsPair('file', module.path),
      );
      expect(
        (semantic['diagnostics'] as List).single,
        containsPair('code', 'FLX4001'),
      );

      await module.writeAsString('Flexx { # }');
      final lexical = report(await cli(['check', entry.path, '--json']));
      expect(
        (lexical['diagnostics'] as List).single,
        containsPair('file', module.path),
      );
      expect(
        (lexical['diagnostics'] as List).single,
        containsPair('stage', 'lexer'),
      );

      await module.writeAsString('Flexx { export let score = 9; }');
      expect(
        report(await cli(['check', entry.path, '--json']))['success'],
        isTrue,
      );
      expect((await cli(['run', entry.path])).stdout, '9.0\n');
    },
  );

  test('does not offer an insertion before a stray expression', () async {
    final entry = await write('main.flexx', 'Flexx { print 1 2; }');
    final invalid = report(await cli(['check', entry.path, '--json']));
    final diagnostic = (invalid['diagnostics'] as List).single as Map;
    expect(diagnostic['code'], 'FLX2001');
    expect(diagnostic['fix'], isNull);
  });

  test('optimization preview rejects changed module bytecode', () async {
    final module = await write(
      'score.flexx',
      'Flexx { export let score = 2 + 3; }',
    );
    final entry = await write(
      'main.flexx',
      'Flexx { import "score.flexx" as scoring; print scoring.score; }',
    );
    final destination = '${workspace.path}/café artifact.fxb';
    final preview = report(await cli(['optimize', entry.path, '--json']));
    final version = preview['inputVersion'] as String;
    expect(version, isNotEmpty);

    final built = await cli([
      'optimize',
      entry.path,
      '-o',
      destination,
      '--expect-input',
      version,
    ]);
    expect(built.exitCode, 0, reason: built.stderr.toString());
    expect((await cli(['run', destination])).stdout, '5.0\n');
    expect((await cli(['inspect', destination])).stdout, contains(module.path));

    await module.writeAsString('Flexx { export let score = 7 + 3; }');
    final stale = await cli([
      'optimize',
      entry.path,
      '-o',
      destination,
      '--expect-input',
      version,
    ]);
    expect(stale.exitCode, 1);
    expect(stale.stderr, contains('Analyze again'));
    expect((await cli(['run', destination])).stdout, '5.0\n');
  });

  for (final stop in [false, true]) {
    test(
      'debugger ${stop ? 'stops' : 'reads Unicode input'} at a pending input prompt',
      () async {
        final source = await write('input.flexx', '''
Flexx {
    let value = input("Name? ");
    print "Hello " + value;
}
''');
        final process = await Process.start(Platform.resolvedExecutable, [
          'bin/flexx.dart',
          'debug',
          source.path,
        ]);
        final errors = process.stderr.transform(utf8.decoder).join();
        final events = StreamIterator(
          process.stdout
              .transform(utf8.decoder)
              .transform(const LineSplitter())
              .map((line) => jsonDecode(line) as Map),
        );

        Future<Map> next(String type) async {
          while (await events.moveNext().timeout(const Duration(seconds: 10))) {
            if (events.current['event'] == type) return events.current;
          }
          throw StateError('Debugger ended before $type: ${await errors}');
        }

        try {
          await next('ready');
          await next('paused');
          process.stdin.writeln('{"command":"continue"}');
          final prompt = await next('inputPrompt');
          expect(prompt['text'], 'Name? ');
          expect(prompt['waiting'], true);
          if (stop) {
            process.stdin.writeln('{"command":"stop"}');
          } else {
            process.stdin.writeln('{"command":"input","text":"Zoë"}');
            expect((await next('output'))['text'], 'Hello Zoë');
          }
          expect(
            (await next('terminated'))['state'],
            stop ? 'stopped' : 'completed',
          );
          expect(await process.exitCode, stop ? 130 : 0);
        } finally {
          process.kill();
          await events.cancel();
          await process.stdin.close();
        }
      },
    );
  }
}
