import 'dart:convert';

import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const codec = BytecodeCodec();
  const engine = FlexxEngine();
  const optimizer = BytecodeOptimizer();

  Bytecode create(
    List<Instruction> instructions, {
    List<Object?> constants = const [],
  }) {
    return Bytecode(instructions: instructions, constants: constants);
  }

  Bytecode wrapFunction(Bytecode body) {
    final prototype = FunctionPrototype(
      name: 'calculate',
      parameters: [],
      bytecode: body,
    );

    return create(
      [Instruction(OpCode.defineFunction, 0), Instruction(OpCode.halt)],
      constants: [prototype],
    );
  }

  List<Object?> execute(Bytecode code) {
    final output = <Object?>[];

    VirtualMachine(onPrint: output.add).run(code);

    return output;
  }

  group('Execution context integrity', () {
    test('rejects top-level return with a value', () {
      final code = create(
        [
          Instruction(OpCode.constant, 0),
          Instruction(OpCode.returnValue),
          Instruction(OpCode.halt),
        ],
        constants: [42.0],
      );

      expect(() => codec.validate(code), throwsFormatException);
    });

    test('rejects reachable function HALT', () {
      final code = wrapFunction(create([Instruction(OpCode.halt)]));

      expect(() => codec.validate(code), throwsFormatException);
    });

    test('rejects function return without a value', () {
      final code = wrapFunction(
        create([Instruction(OpCode.returnValue), Instruction(OpCode.halt)]),
      );

      expect(() => codec.validate(code), throwsFormatException);
    });

    test('rejects excess values at function return', () {
      final code = wrapFunction(
        create(
          [
            Instruction(OpCode.constant, 0),
            Instruction(OpCode.constant, 1),
            Instruction(OpCode.returnValue),
            Instruction(OpCode.halt),
          ],
          constants: [10.0, 20.0],
        ),
      );

      expect(() => codec.validate(code), throwsFormatException);
    });

    test('accepts unreachable function HALT', () {
      final code = wrapFunction(
        create(
          [
            Instruction(OpCode.constant, 0),
            Instruction(OpCode.returnValue),
            Instruction(OpCode.halt),
          ],
          constants: [42.0],
        ),
      );

      expect(() => codec.validate(code), returnsNormally);
    });

    test('rejects termination with unclosed scopes', () {
      final code = create([
        Instruction(OpCode.enterScope),
        Instruction(OpCode.halt),
      ]);

      expect(() => codec.validate(code), throwsFormatException);
    });

    test('accepts balanced main-program termination', () {
      final code = create([
        Instruction(OpCode.enterScope),
        Instruction(OpCode.exitScope),
        Instruction(OpCode.halt),
      ]);

      expect(() => codec.validate(code), returnsNormally);
    });

    test('accepts return from nested lexical scopes', () {
      final code = engine.compile('''
Flexx {
  fn calculate() {
    {
      {
        return 42;
      }
    }
  }

  print calculate();
}
''', strict: true);

      expect(() => codec.validate(code), returnsNormally);

      expect(execute(code), [42.0]);
    });

    test('accepts balanced infinite function loops', () {
      final code = wrapFunction(
        create([Instruction(OpCode.loop, 0), Instruction(OpCode.halt)]),
      );

      expect(() => codec.validate(code), returnsNormally);
    });

    test('rejects function paths that terminate with HALT', () {
      final code = wrapFunction(
        create(
          [
            Instruction(OpCode.constant, 0),
            Instruction(OpCode.jumpIfFalse, 4),
            Instruction(OpCode.constant, 1),
            Instruction(OpCode.returnValue),
            Instruction(OpCode.halt),
          ],
          constants: [true, 42.0],
        ),
      );

      expect(() => codec.validate(code), throwsFormatException);
    });
  });

  group('Artifact version integrity', () {
    String artifact(Object? version) {
      return jsonEncode({
        'magic': 'FLEXX_BYTECODE',
        'version': version,
        'constants': [],
        'instructions': [
          {'opcode': 'halt', 'operand': null},
        ],
      });
    }

    test('rejects string artifact versions', () {
      expect(() => codec.decode(artifact('4')), throwsFormatException);
    });

    test('rejects floating-point artifact versions', () {
      expect(() => codec.decode(artifact(4.0)), throwsFormatException);
    });

    test('rejects missing artifact versions', () {
      expect(() => codec.decode(artifact(null)), throwsFormatException);
    });

    test('rejects zero artifact version', () {
      expect(() => codec.decode(artifact(0)), throwsFormatException);
    });

    test('rejects version 4 opcode in version 3 artifact', () {
      final document = jsonEncode({
        'magic': 'FLEXX_BYTECODE',
        'version': 3,
        'constants': [],
        'instructions': [
          {'opcode': 'buildModuleNamespace', 'operand': 0},
          {'opcode': 'pop', 'operand': null},
          {'opcode': 'halt', 'operand': null},
        ],
      });

      expect(() => codec.decode(document), throwsFormatException);
    });

    test('accepts version 4 namespace opcode', () {
      final document = jsonEncode({
        'magic': 'FLEXX_BYTECODE',
        'version': 4,
        'constants': [],
        'instructions': [
          {'opcode': 'buildModuleNamespace', 'operand': 0},
          {'opcode': 'pop', 'operand': null},
          {'opcode': 'halt', 'operand': null},
        ],
      });

      expect(() => codec.decode(document), returnsNormally);
    });
  });

  group('Function artifact compatibility', () {
    test('serializes recursive function bytecode', () {
      final original = engine.compile('''
Flexx {
  fn factorial(n) {
    if (n <= 1) {
      return 1;
    }

    return n * factorial(n - 1);
  }

  print factorial(5);
}
''', strict: true);

      final restored = codec.decode(codec.encode(original));

      expect(execute(restored), [120.0]);
    });

    test('serializes nested closures', () {
      final original = engine.compile('''
Flexx {
  fn counter() {
    let count = 0;

    fn next() {
      count++;
      return count;
    }

    return next;
  }

  let next = counter();

  print next();
  print next();
}
''', strict: true);

      final restored = codec.decode(codec.encode(original));

      expect(execute(restored), [1.0, 2.0]);
    });

    test('optimizes and serializes nested functions', () {
      final original = engine.compile('''
Flexx {
  fn outer() {
    fn inner() {
      return 10 + 20 + 30;
    }

    return inner();
  }

  print outer();
}
''', strict: true);

      final optimized = optimizer.optimize(original).bytecode;

      final restored = codec.decode(codec.encode(optimized));

      expect(execute(restored), [60.0]);
    });

    test('preserves implicit null return values', () {
      final original = engine.compile('''
Flexx {
  fn action() {
    let value = 10;
  }

  print action();
}
''', strict: true);

      final restored = codec.decode(
        codec.encode(optimizer.optimize(original).bytecode),
      );

      expect(execute(restored), [null]);
    });
  });
}
