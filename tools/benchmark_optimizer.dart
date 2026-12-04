import 'dart:convert';
import 'dart:io';

import 'package:flexx/flexx.dart';

double median(List<int> measurements) {
  final values = [...measurements]..sort();

  final middle = values.length ~/ 2;

  if (values.length.isOdd) {
    return values[middle].toDouble();
  }

  return (values[middle - 1] + values[middle]) / 2;
}

List<String> capture(Bytecode code) {
  final output = <String>[];

  VirtualMachine(onPrint: (value) => output.add(value.toString())).run(code);

  return output;
}

int measure(Bytecode code) {
  final watch = Stopwatch()..start();

  VirtualMachine(onPrint: (_) {}).run(code);

  watch.stop();

  return watch.elapsedMicroseconds;
}

void main(List<String> args) {
  if (args.isEmpty || args.length > 2) {
    stderr.writeln(
      'Usage: dart run tools/benchmark_optimizer.dart '
      '<source.flexx> [iterations]',
    );

    exitCode = 64;
    return;
  }

  final iterations = args.length == 2 ? int.tryParse(args[1]) : 25;

  if (iterations == null || iterations < 5 || iterations > 1000) {
    stderr.writeln('Iterations must be between 5 and 1000.');

    exitCode = 64;
    return;
  }

  try {
    final file = File(args.first);
    final source = file.readAsStringSync();

    const engine = FlexxEngine();
    const optimizer = BytecodeOptimizer();
    const codec = BytecodeCodec();

    final compileWatch = Stopwatch()..start();

    final normal = engine.compile(
      source,
      filename: file.resolveSymbolicLinksSync(),
      strict: true,
    );

    compileWatch.stop();

    final optimizeWatch = Stopwatch()..start();

    final result = optimizer.optimize(normal);

    optimizeWatch.stop();

    final optimized = result.bytecode;

    final normalOutput = capture(normal);
    final optimizedOutput = capture(optimized);

    final parity = jsonEncode(normalOutput) == jsonEncode(optimizedOutput);

    if (!parity) {
      throw StateError('Optimized execution differs from normal execution.');
    }

    final normalBytes = utf8.encode(codec.encode(normal)).length;

    final optimizedBytes = utf8.encode(codec.encode(optimized)).length;

    // Warm up the VM and Dart runtime.
    for (var i = 0; i < 5; i++) {
      measure(normal);
      measure(optimized);
    }

    final normalTimes = <int>[];
    final optimizedTimes = <int>[];

    // Alternate measurement order to reduce
    // systematic ordering bias.
    for (var i = 0; i < iterations; i++) {
      if (i.isEven) {
        normalTimes.add(measure(normal));
        optimizedTimes.add(measure(optimized));
      } else {
        optimizedTimes.add(measure(optimized));
        normalTimes.add(measure(normal));
      }
    }

    final normalMedian = median(normalTimes);
    final optimizedMedian = median(optimizedTimes);

    final speedup = optimizedMedian == 0
        ? null
        : normalMedian / optimizedMedian;

    final sizeReduction = (normalBytes - optimizedBytes) / normalBytes * 100;

    stdout.writeln('FLEXX PERFORMANCE BENCHMARK');
    stdout.writeln('=' * 48);
    stdout.writeln('Source: ${file.path}');
    stdout.writeln('Iterations: $iterations');

    stdout.writeln(
      'Compilation: '
      '${compileWatch.elapsedMicroseconds} us',
    );

    stdout.writeln(
      'Optimization: '
      '${optimizeWatch.elapsedMicroseconds} us',
    );

    stdout.writeln(result.report);

    stdout.writeln('Normal artifact: $normalBytes bytes');

    stdout.writeln('Optimized artifact: $optimizedBytes bytes');

    stdout.writeln(
      'Artifact reduction: '
      '${sizeReduction.toStringAsFixed(2)}%',
    );

    stdout.writeln(
      'Normal median: '
      '${normalMedian.toStringAsFixed(2)} us',
    );

    stdout.writeln(
      'Optimized median: '
      '${optimizedMedian.toStringAsFixed(2)} us',
    );

    stdout.writeln(
      'Execution speedup: '
      '${speedup?.toStringAsFixed(3) ?? "N/A"}x',
    );

    stdout.writeln('Output parity: ${parity ? "PASS" : "FAIL"}');

    stdout.writeln('=' * 48);
  } catch (error) {
    stderr.writeln('Benchmark failed: $error');
    exitCode = 1;
  }
}
