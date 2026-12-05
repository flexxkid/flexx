import 'package:flexx/src/runtime/collections.dart';

String previousIndexing(String source, int index) {
  final characters = source.runes.toList();

  return String.fromCharCode(characters[index]);
}

String currentIndexing(String source, int index) {
  return FlexxCollections.get(source, index) as String;
}

int benchmark(
  String source,
  int index,
  int iterations,
  String Function(String, int) operation,
) {
  var checksum = 0;

  final watch = Stopwatch()..start();

  for (var i = 0; i < iterations; i++) {
    checksum += operation(source, index).runes.first;
  }

  watch.stop();

  final expected = source.runes.elementAt(index) * iterations;

  if (checksum != expected) {
    throw StateError('Benchmark result mismatch.');
  }

  return watch.elapsedMicroseconds;
}

int median(List<int> samples) {
  samples.sort();
  return samples[samples.length ~/ 2];
}

void main() {
  final source = List.filled(1000, 'A😀B').join();

  const iterations = 2000;

  for (final index in [0, 10, 100, 1500, 2999]) {
    benchmark(source, index, 100, previousIndexing);
    benchmark(source, index, 100, currentIndexing);

    final previous = <int>[];
    final current = <int>[];

    for (var i = 0; i < 5; i++) {
      if (i.isEven) {
        previous.add(benchmark(source, index, iterations, previousIndexing));

        current.add(benchmark(source, index, iterations, currentIndexing));
      } else {
        current.add(benchmark(source, index, iterations, currentIndexing));

        previous.add(benchmark(source, index, iterations, previousIndexing));
      }
    }

    final before = median(previous);
    final after = median(current);

    print('Character index: $index');
    print('Previous median: $before microseconds');
    print('Current median: $after microseconds');

    if (after > 0) {
      print('Measured speedup: ${(before / after).toStringAsFixed(2)}x');
    }

    print('');
  }

  print('Result parity: PASS');
}
