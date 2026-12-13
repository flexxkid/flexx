import 'dart:convert';
import 'dart:io';

import '../compiler/bytecode_codec.dart';
import 'bytecode_optimizer.dart';
import '../engine/flexx_engine.dart';

class OptimizerCli {
  const OptimizerCli();

  Future<int> run(List<String> args) async {
    if (args.isEmpty) {
      stderr.writeln(
        'Usage: flexx optimize <file.flexx|file.fxb> '
        '[-o output.fxb | --report | --json]',
      );

      return 64;
    }

    final filename = args.first;

    String? destination;
    String? expectedInput;

    var reportOnly = false;
    var jsonOutput = false;

    if ((args.length == 3 ||
            (args.length == 5 && args[3] == '--expect-input')) &&
        args[1] == '-o') {
      destination = args[2];
      if (args.length == 5) expectedInput = args[4];
    } else if (args.length == 2 && args[1] == '--report') {
      reportOnly = true;
    } else if (args.length == 2 && args[1] == '--json') {
      reportOnly = true;
      jsonOutput = true;
    } else if (args.length != 1) {
      stderr.writeln('Invalid optimizer arguments.');

      return 64;
    }

    try {
      final file = File(filename);

      if (!await file.exists()) {
        stderr.writeln('File not found: $filename');

        return 66;
      }

      final canonical = await file.resolveSymbolicLinks();

      final source = await file.readAsString();

      const engine = FlexxEngine();

      final artifact = filename.toLowerCase().endsWith('.fxb');

      final bytecode = artifact
          ? engine.load(source)
          : engine.compile(source, filename: canonical, strict: true);
      const codec = BytecodeCodec();
      final inputVersion = jsonOutput || expectedInput != null
          ? _inputVersion(source, artifact ? '' : codec.encode(bytecode))
          : null;

      if (expectedInput != null && inputVersion != expectedInput) {
        throw StateError('The input changed. Analyze again before saving.');
      }
      final result = const BytecodeOptimizer().optimize(bytecode);

      if (jsonOutput) {
        stdout.writeln(
          jsonEncode({...result.report.toJson(), 'inputVersion': inputVersion}),
        );
      } else {
        stdout.writeln(result.report);
      }

      if (reportOnly) {
        return 0;
      }

      final stem = filename.replaceFirst(
        RegExp(r'\.(flexx|fxb)$', caseSensitive: false),
        '',
      );

      final output = File(destination ?? '$stem.optimized.fxb');

      if (!output.path.toLowerCase().endsWith('.fxb')) {
        throw const FormatException(
          'Optimizer output must use the .fxb extension.',
        );
      }

      final type = await FileSystemEntity.type(output.path, followLinks: false);
      if (type != FileSystemEntityType.file &&
          type != FileSystemEntityType.notFound) {
        throw const FormatException('Optimizer output must be a regular file.');
      }

      if (output.absolute.path == file.absolute.path ||
          (await output.exists() &&
              await FileSystemEntity.identical(file.path, output.path))) {
        throw StateError('Optimizer cannot overwrite its input file.');
      }

      final encoded = codec.encode(result.bytecode);

      await output.parent.create(recursive: true);

      // Write through a temporary file so a failed
      // write cannot leave a partially written artifact.
      final temporaryDirectory = await output.parent.createTemp(
        '.flexx-optimize-',
      );

      try {
        final temporary = File('${temporaryDirectory.path}/artifact.fxb');

        await temporary.writeAsString(encoded, flush: true);

        await temporary.rename(output.path);
      } finally {
        await temporaryDirectory.delete(recursive: true);
      }

      stdout.writeln('Optimized artifact: ${output.path}');

      return 0;
    } catch (error) {
      stderr.writeln('Flexx optimization error: $error');

      return 1;
    }
  }

  // FNV-1a identifies the analyzed input across compiler processes. Including
  // the compiled image catches changed imported code and source mappings.
  static String _inputVersion(String source, String compiled) {
    var hash = 0xcbf29ce484222325;
    for (final text in [source, compiled]) {
      for (var index = 0; index < text.length; index++) {
        hash = (hash ^ text.codeUnitAt(index)) * 0x100000001b3;
      }
      hash = (hash ^ text.length) * 0x100000001b3;
    }
    return hash.toUnsigned(64).toRadixString(16);
  }
}
