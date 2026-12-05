import 'dart:convert';

import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const codec = BytecodeCodec();
  const engine = FlexxEngine();

  test('rejects excessive JSON nesting', () {
    final depth = BytecodeCodec.maxJsonDepth + 1;

    final artifact =
        List.filled(depth, '[').join() +
        'null' +
        List.filled(depth, ']').join();

    expect(
      () => codec.decode(artifact),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          contains('nesting limit'),
        ),
      ),
    );
  });

  test('ignores JSON brackets inside string constants', () {
    final value = List.filled(500, '[').join();

    final artifact = jsonEncode({
      'magic': BytecodeCodec.magic,
      'version': BytecodeCodec.formatVersion,
      'constants': [value],
      'instructions': [
        {'opcode': 'constant', 'operand': 0},
        {'opcode': 'print', 'operand': null},
        {'opcode': 'halt', 'operand': null},
      ],
    });

    final output = <Object?>[];

    VirtualMachine(onPrint: output.add).run(codec.decode(artifact));

    expect(output, [value]);
  });

  test('normal function artifacts remain executable', () {
    final artifact = engine.build('''
Flexx {
  fn bonus(points) {
    return points * 2;
  }

  print bonus(21);
}
''', strict: true);

    final output = <Object?>[];

    VirtualMachine(onPrint: output.add).run(codec.decode(artifact));

    expect(output, [42.0]);
  });

  test('optimized artifacts remain executable', () {
    final artifact = engine.buildOptimized(
      'Flexx { print 10 + 20 + 12; }',
      strict: true,
    );

    final output = <Object?>[];

    VirtualMachine(onPrint: output.add).run(codec.decode(artifact));

    expect(output, [42.0]);
  });
}
