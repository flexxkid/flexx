import 'dart:convert';
import 'dart:io';

import '../compiler/bytecode_codec.dart';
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

    var reportOnly = false;
    var jsonOutput = false;

    if (args.length == 3 && args[1] == '-o') {
      destination = args[2];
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

      final result = artifact
          ? engine.optimizeArtifact(source)
          : engine.optimize(source, filename: canonical, strict: true);

      if (jsonOutput) {
        stdout.writeln(jsonEncode(result.report.toJson()));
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

      if (output.absolute.path == file.absolute.path ||
          (await output.exists() &&
              await FileSystemEntity.identical(file.path, output.path))) {
        throw StateError('Optimizer cannot overwrite its input file.');
      }

      final encoded = const BytecodeCodec().encode(result.bytecode);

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
}
