import 'dart:convert';

import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const codec = BytecodeCodec();
  const optimizer = BytecodeOptimizer();

  Map<String, Object?> artifact(
    int version,
    List<Object?> constants,
    List<Map<String, Object?>> instructions,
  ) {
    return {
      'magic': 'FLEXX_BYTECODE',
      'version': version,
      'constants': constants,
      'instructions': instructions,
    };
  }

  Map<String, Object?> instruction(String opcode, [Object? operand]) {
    return {'opcode': opcode, 'operand': operand};
  }

  List<Object?> execute(Bytecode code) {
    final output = <Object?>[];

    VirtualMachine(onPrint: output.add).run(code);

    return output;
  }

  void verify(Map<String, Object?> document, List<Object?> expected) {
    final code = codec.decode(jsonEncode(document));

    expect(execute(code), expected);

    final restored = codec.decode(codec.encode(code));

    expect(execute(restored), expected);

    final optimized = optimizer.optimize(code).bytecode;

    expect(execute(optimized), expected);
  }

  test('version 1 arithmetic and variable declarations', () {
    verify(
      artifact(
        1,
        [10.0, 20.0],
        [
          instruction('constant', 0),
          instruction('defineGlobal', 'value'),
          instruction('getGlobal', 'value'),
          instruction('constant', 1),
          instruction('add'),
          instruction('print'),
          instruction('halt'),
        ],
      ),
      [30.0],
    );
  });

  test('version 1 conditional execution', () {
    verify(
      artifact(
        1,
        [false, 10.0, 20.0],
        [
          instruction('constant', 0),
          instruction('jumpIfFalse', 5),
          instruction('constant', 1),
          instruction('print'),
          instruction('jump', 7),
          instruction('constant', 2),
          instruction('print'),
          instruction('halt'),
        ],
      ),
      [20.0],
    );
  });

  for (final version in [2, 3, 4]) {
    test('version $version compiled functions', () {
      final function = {
        'kind': 'function',
        'name': 'twice',
        'parameters': ['value'],
        'bytecode': artifact(
          version,
          [2.0],
          [
            instruction('getGlobal', 'value'),
            instruction('constant', 0),
            instruction('multiply'),
            instruction('returnValue'),
            instruction('halt'),
          ],
        ),
      };

      verify(
        artifact(
          version,
          [function, 21.0],
          [
            instruction('defineFunction', 0),
            instruction('getGlobal', 'twice'),
            instruction('constant', 1),
            instruction('call', 1),
            instruction('print'),
            instruction('halt'),
          ],
        ),
        [42.0],
      );
    });
  }

  test('version 3 snapshot dictionaries remain executable', () {
    verify(
      artifact(
        3,
        ['value', 42.0],
        [
          instruction('constant', 0),
          instruction('constant', 1),
          instruction('buildMap', 1),
          instruction('defineConstant', 'module'),
          instruction('getGlobal', 'module'),
          instruction('constant', 0),
          instruction('getIndex'),
          instruction('print'),
          instruction('halt'),
        ],
      ),
      [42.0],
    );
  });

  test('version 4 protected namespace execution', () {
    verify(
      artifact(
        4,
        [42.0, 'value'],
        [
          instruction('constant', 0),
          instruction('defineConstant', 'value'),
          instruction('constant', 1),
          instruction('buildModuleNamespace', 1),
          instruction('defineConstant', 'module'),
          instruction('getGlobal', 'module'),
          instruction('constant', 1),
          instruction('getIndex'),
          instruction('print'),
          instruction('halt'),
        ],
      ),
      [42.0],
    );
  });
}
