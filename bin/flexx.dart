import 'package:flexx/src/optimizer/optimizer_cli.dart';
import 'package:flexx/src/debugger/debug_console.dart';
import 'package:flexx/src/repl/repl_console.dart';

import 'dart:convert';
import 'dart:io';

import 'package:flexx/flexx.dart';

const version = '0.8.0-dev';

const usage = '''
Flexx Programming Language

Usage:
  flexx <file.flexx|file.fxb>
  flexx run <file.flexx|file.fxb>
  flexx build <file.flexx> [-o output.fxb]
  flexx check <file.flexx|file.fxb> [--json]
  flexx inspect <file.flexx|file.fxb>
  flexx repl
  flexx optimize <file.flexx|file.fxb> [-o output.fxb]
  flexx optimize <file.flexx|file.fxb> --report
  flexx optimize <file.flexx|file.fxb> --json
  flexx debug <file.flexx|file.fxb>
  flexx --version
  flexx --help

Commands:
  optimize  Optimize source or compiled bytecode.
  debug     Start a JSON debugger session.
  repl      Start the interactive Flexx console.
  run       Execute source or compiled bytecode.
  build     Compile source into a bytecode artifact.
  check     Validate source or compiled bytecode.
  inspect   Display bytecode instructions and constants.
  version   Display the Flexx version.
  help      Display command documentation.
''';

Future<void> main(List<String> args) async {
  if (args.isNotEmpty && args.first == 'optimize') {
    exitCode = await const OptimizerCli().run(args.skip(1).toList());

    return;
  }

  if (args.isNotEmpty && args.first == 'debug') {
    if (args.length != 2) {
      stderr.writeln('Usage: flexx debug <file.flexx|file.fxb>');
      exitCode = 64;
      return;
    }

    exitCode = await DebugConsole().run(args[1]);
    return;
  }

  if (args.length == 1 && args.first == 'repl') {
    ReplConsole().run();
    return;
  }

  if (args.isEmpty) {
    stderr.writeln(usage);
    exitCode = 64;
    return;
  }

  if (args.length == 1 && ['--help', '-h', 'help'].contains(args.first)) {
    stdout.writeln(usage);
    return;
  }

  if (args.length == 1 && ['--version', '-v', 'version'].contains(args.first)) {
    stdout.writeln('Flexx $version');
    return;
  }

  const commands = ['run', 'build', 'check', 'inspect'];

  String command;
  String filename;
  String? outputPath;
  bool jsonOutput = false;

  if (args.length == 1 &&
      !args.first.startsWith('-') &&
      !commands.contains(args.first)) {
    command = 'run';
    filename = args.first;
  } else if (args.length >= 2 && commands.contains(args.first)) {
    command = args.first;
    filename = args[1];

    if (command == 'check' && args.length == 3 && args[2] == '--json') {
      jsonOutput = true;
    } else if (command == 'build' && args.length == 4 && args[2] == '-o') {
      outputPath = args[3];
    } else if (args.length != 2) {
      stderr.writeln(usage);
      exitCode = 64;
      return;
    }
  } else {
    stderr.writeln(usage);
    exitCode = 64;
    return;
  }

  final file = File(filename);

  String source = '';

  void reportError(String code, String message, {int status = 1}) {
    if (jsonOutput) {
      stdout.writeln(
        jsonEncode({
          'success': false,
          'diagnostics': [
            {
              'code': code,
              'severity': 'error',
              'message': message,
              'file': filename,
            },
          ],
        }),
      );
    } else {
      stderr.writeln('Flexx error: $message');
    }

    exitCode = status;
  }

  if (!await file.exists()) {
    reportError('FLX9002', 'File not found: $filename', status: 66);
    return;
  }

  final isArtifact = filename.toLowerCase().endsWith('.fxb');

  try {
    source = await file.readAsString();

    const engine = FlexxEngine();

    switch (command) {
      case 'run':
        if (isArtifact) {
          engine.runArtifact(source);
        } else {
          engine.run(source, filename: filename, strict: true);
        }
        break;

      case 'build':
        if (isArtifact) {
          throw const FormatException('Build requires a Flexx source file.');
        }

        final destination =
            outputPath ??
            '${filename.replaceFirst(RegExp(r'\.flexx$', caseSensitive: false), '')}.fxb';

        final output = File(destination);

        if (output.absolute.path == file.absolute.path ||
            (await output.exists() &&
                await FileSystemEntity.identical(file.path, output.path))) {
          throw const FormatException(
            'Build output cannot overwrite the source file.',
          );
        }

        final artifact = engine.build(source, filename: filename, strict: true);

        await output.parent.create(recursive: true);

        final temporaryDirectory = await output.absolute.parent.createTemp(
          '.flexx-build-',
        );

        try {
          final temporary = File('${temporaryDirectory.path}/artifact.fxb');

          await temporary.writeAsString(artifact, flush: true);

          await temporary.rename(output.absolute.path);
        } finally {
          if (await temporaryDirectory.exists()) {
            await temporaryDirectory.delete(recursive: true);
          }
        }

        stdout.writeln('Build successful: ${output.path}');
        break;

      case 'check':
        if (isArtifact) {
          engine.load(source);
        } else {
          engine.check(source, filename: filename, strict: true);
        }

        if (jsonOutput) {
          stdout.writeln(jsonEncode({'success': true, 'diagnostics': []}));
        } else {
          stdout.writeln('Check successful: $filename');
        }
        break;

      case 'inspect':
        stdout.writeln(
          isArtifact
              ? engine.inspectArtifact(source)
              : engine.inspect(source, filename: filename, strict: true),
        );
        break;
    }
  } on FlexxDiagnostic catch (error) {
    if (jsonOutput) {
      stdout.writeln(
        jsonEncode({
          'success': false,
          'diagnostics': [
            {'file': filename, ...error.toJson()},
          ],
        }),
      );
    } else {
      final diagnosticFile = error.file ?? filename;
      var diagnosticSource = source;
      if (File(diagnosticFile).absolute.path != file.absolute.path) {
        try {
          diagnosticSource = await File(diagnosticFile).readAsString();
        } on FileSystemException {
          diagnosticSource = '';
        }
      }
      stderr.writeln(
        DiagnosticRenderer.render(
          error,
          source: diagnosticSource,
          filename: diagnosticFile,
        ),
      );
    }

    exitCode = 1;
  } on FormatException catch (error) {
    reportError(isArtifact ? 'FLX3001' : 'FLX9001', error.message);
  } catch (error) {
    reportError('FLX9001', error.toString());
  }
}
