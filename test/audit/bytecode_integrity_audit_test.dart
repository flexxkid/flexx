import 'dart:convert';

import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const codec = BytecodeCodec();
  const engine = FlexxEngine();

  Bytecode create(
    List<Instruction> instructions, {
    List<Object?> constants = const [],
  }) {
    return Bytecode(instructions: instructions, constants: constants);
  }

  void reject(
    List<Instruction> instructions, {
    List<Object?> constants = const [],
  }) {
    expect(
      () => codec.validate(create(instructions, constants: constants)),
      throwsFormatException,
    );
  }

  group('Bytecode operand stack integrity', () {
    test('rejects POP on an empty stack', () {
      reject([Instruction(OpCode.pop), Instruction(OpCode.halt)]);
    });

    test('rejects DUPLICATE on an empty stack', () {
      reject([Instruction(OpCode.duplicate), Instruction(OpCode.halt)]);
    });

    test('rejects PRINT on an empty stack', () {
      reject([Instruction(OpCode.print), Instruction(OpCode.halt)]);
    });

    test('rejects arithmetic with missing operands', () {
      reject([Instruction(OpCode.add), Instruction(OpCode.halt)]);
    });

    test('rejects arithmetic with only one operand', () {
      reject(
        [
          Instruction(OpCode.constant, 0),
          Instruction(OpCode.multiply),
          Instruction(OpCode.halt),
        ],
        constants: [10.0],
      );
    });

    test('rejects unary operation without an operand', () {
      reject([Instruction(OpCode.negate), Instruction(OpCode.halt)]);
    });

    test('rejects declaration without an initializer', () {
      reject([
        Instruction(OpCode.defineGlobal, 'value'),
        Instruction(OpCode.halt),
      ]);
    });

    test('rejects assignment without a value', () {
      reject([
        Instruction(OpCode.setGlobal, 'value'),
        Instruction(OpCode.halt),
      ]);
    });

    test('rejects a call without a callable value', () {
      reject([Instruction(OpCode.call, 0), Instruction(OpCode.halt)]);
    });

    test('rejects a call with missing arguments', () {
      reject([
        Instruction(OpCode.getGlobal, 'calculate'),
        Instruction(OpCode.call, 2),
        Instruction(OpCode.halt),
      ]);
    });

    test('rejects return without a value', () {
      reject([Instruction(OpCode.returnValue), Instruction(OpCode.halt)]);
    });
  });

  group('Bytecode collection integrity', () {
    test('rejects incomplete list construction', () {
      reject(
        [
          Instruction(OpCode.constant, 0),
          Instruction(OpCode.buildList, 2),
          Instruction(OpCode.halt),
        ],
        constants: [10.0],
      );
    });

    test('rejects incomplete dictionary construction', () {
      reject(
        [
          Instruction(OpCode.constant, 0),
          Instruction(OpCode.buildMap, 1),
          Instruction(OpCode.halt),
        ],
        constants: ['key'],
      );
    });

    test('rejects incomplete module namespace construction', () {
      reject([
        Instruction(OpCode.buildModuleNamespace, 2),
        Instruction(OpCode.halt),
      ]);
    });

    test('rejects indexing without target and index', () {
      reject([Instruction(OpCode.getIndex), Instruction(OpCode.halt)]);
    });

    test('rejects indexed assignment without operands', () {
      reject([Instruction(OpCode.setIndex), Instruction(OpCode.halt)]);
    });
  });

  group('Bytecode scope integrity', () {
    test('rejects exiting the root scope', () {
      reject([Instruction(OpCode.exitScope), Instruction(OpCode.halt)]);
    });

    test('rejects excessive scope exits', () {
      reject([
        Instruction(OpCode.enterScope),
        Instruction(OpCode.exitScope),
        Instruction(OpCode.exitScope),
        Instruction(OpCode.halt),
      ]);
    });

    test('accepts balanced nested scopes', () {
      final code = create([
        Instruction(OpCode.enterScope),
        Instruction(OpCode.enterScope),
        Instruction(OpCode.exitScope),
        Instruction(OpCode.exitScope),
        Instruction(OpCode.halt),
      ]);

      expect(() => codec.validate(code), returnsNormally);
    });
  });

  group('Bytecode control-flow integrity', () {
    test('rejects conditional branch without condition', () {
      reject([Instruction(OpCode.jumpIfFalse, 1), Instruction(OpCode.halt)]);
    });

    test('rejects inconsistent stack depth at branch merge', () {
      reject(
        [
          Instruction(OpCode.constant, 0),
          Instruction(OpCode.jumpIfFalse, 3),
          Instruction(OpCode.constant, 1),
          Instruction(OpCode.halt),
        ],
        constants: [true, 10.0],
      );
    });

    test('rejects inconsistent scope depth at branch merge', () {
      reject(
        [
          Instruction(OpCode.constant, 0),
          Instruction(OpCode.jumpIfFalse, 3),
          Instruction(OpCode.enterScope),
          Instruction(OpCode.halt),
        ],
        constants: [true],
      );
    });

    test('rejects a loop with continuously increasing stack depth', () {
      reject(
        [
          Instruction(OpCode.constant, 0),
          Instruction(OpCode.loop, 0),
          Instruction(OpCode.halt),
        ],
        constants: [10.0],
      );
    });

    test('rejects a loop with continuously increasing scope depth', () {
      reject([
        Instruction(OpCode.enterScope),
        Instruction(OpCode.loop, 0),
        Instruction(OpCode.halt),
      ]);
    });

    test('accepts a structurally balanced infinite loop', () {
      final code = create([
        Instruction(OpCode.loop, 0),
        Instruction(OpCode.halt),
      ]);

      expect(() => codec.validate(code), returnsNormally);
    });

    test('accepts unreachable instructions with valid operands', () {
      final code = create([
        Instruction(OpCode.jump, 2),
        Instruction(OpCode.pop),
        Instruction(OpCode.halt),
      ]);

      expect(() => codec.validate(code), returnsNormally);
    });
  });

  group('Bytecode artifact integrity', () {
    test('rejects malformed stack operations during decoding', () {
      final artifact = jsonEncode({
        'magic': 'FLEXX_BYTECODE',
        'version': BytecodeCodec.formatVersion,
        'constants': [],
        'instructions': [
          {'opcode': 'pop', 'operand': null},
          {'opcode': 'halt', 'operand': null},
        ],
      });

      expect(() => codec.decode(artifact), throwsFormatException);
    });

    test('rejects malformed bytecode during optimization', () {
      final code = create([Instruction(OpCode.add), Instruction(OpCode.halt)]);

      expect(
        () => const BytecodeOptimizer().optimize(code),
        throwsFormatException,
      );
    });
  });

  group('Valid compiler output', () {
    final programs = <String, String>{
      'arithmetic': '''
Flexx {
  print (10 + 20) * 3;
}
''',
      'conditionals': '''
Flexx {
  let value = 10;

  if (value > 5) {
    print value;
  } else {
    print 0;
  }
}
''',
      'nested loops': '''
Flexx {
  for (let i = 0; i < 3; i++) {
    for (let j = 0; j < 2; j++) {
      print i + j;
    }
  }
}
''',
      'loop control': '''
Flexx {
  for (let i = 0; i < 10; i++) {
    if (i == 2) {
      continue;
    }

    if (i == 5) {
      break;
    }

    print i;
  }
}
''',
      'recursive functions': '''
Flexx {
  fn factorial(n) {
    if (n <= 1) {
      return 1;
    }

    return n * factorial(n - 1);
  }

  print factorial(5);
}
''',
      'nested function returns': '''
Flexx {
  fn value() {
    {
      {
        return 42;
      }
    }
  }

  print value();
}
''',
      'collections': '''
Flexx {
  let values = [10, 20, 30];
  let data = {"value": 42};

  values[1] = 50;

  print values[1];
  print data["value"];
}
''',
      'logical short circuit': '''
Flexx {
  let value = 0;

  print false && (value = 10);
  print true || (value = 20);

  print value;
}
''',
    };

    for (final entry in programs.entries) {
      test('validates ${entry.key}', () {
        final code = engine.compile(entry.value, strict: true);

        expect(() => codec.validate(code), returnsNormally);

        final optimized = const BytecodeOptimizer().optimize(code).bytecode;

        expect(() => codec.validate(optimized), returnsNormally);
      });
    }
  });
}
