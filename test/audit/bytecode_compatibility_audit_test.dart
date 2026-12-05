import 'dart:convert';

import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const codec = BytecodeCodec();
  const engine = FlexxEngine();

  List<Object?> execute(Bytecode bytecode) {
    final output = <Object?>[];

    VirtualMachine(onPrint: output.add).run(bytecode);

    return output;
  }

  String legacyArtifact(int version) {
    return jsonEncode({
      'magic': 'FLEXX_BYTECODE',
      'version': version,
      'constants': [42.0],
      'instructions': [
        {'opcode': 'constant', 'operand': 0},
        {'opcode': 'print', 'operand': null},
        {'opcode': 'halt', 'operand': null},
      ],
    });
  }

  for (final version in [1, 2, 3]) {
    test('executes legacy version $version artifacts', () {
      final code = codec.decode(legacyArtifact(version));

      expect(execute(code), [42.0]);
    });

    test('re-encodes version $version artifacts', () {
      final restored = codec.decode(legacyArtifact(version));

      final upgraded = codec.encode(restored);

      final document = jsonDecode(upgraded);

      expect(document['version'], BytecodeCodec.formatVersion);

      expect(execute(codec.decode(upgraded)), [42.0]);
    });

    test('optimizes version $version artifacts', () {
      final original = codec.decode(legacyArtifact(version));

      final optimized = const BytecodeOptimizer().optimize(original).bytecode;

      expect(execute(optimized), execute(original));
    });
  }

  test('encodes new artifacts using format version 4', () {
    final code = engine.compile('Flexx { print 42; }');

    final artifact = codec.encode(code);

    expect(jsonDecode(artifact)['version'], 4);
  });

  test('rejects unsupported future artifact versions', () {
    expect(() => codec.decode(legacyArtifact(999)), throwsFormatException);
  });

  test('rejects negative artifact versions', () {
    expect(() => codec.decode(legacyArtifact(-1)), throwsFormatException);
  });
}
