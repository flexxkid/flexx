import 'dart:convert';

import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const engine = FlexxEngine();
  const codec = BytecodeCodec();

  group('Bytecode persistence', () {
    test('encodes the artifact signature', () {
      final artifact = engine.build('Flexx { print 10; }');
      final document = jsonDecode(artifact);

      expect(document['magic'], BytecodeCodec.magic);
    });

    test('encodes the artifact version', () {
      final artifact = engine.build('Flexx { print 10; }');
      final document = jsonDecode(artifact);

      expect(document['version'], BytecodeCodec.formatVersion);
    });

    test('preserves constants after serialization', () {
      final original = engine.compile('Flexx { print "Hello"; }');
      final restored = codec.decode(codec.encode(original));

      expect(restored.constants, original.constants);
    });

    test('preserves instructions after serialization', () {
      final original = engine.compile('Flexx { print 10 + 20; }');
      final restored = codec.decode(codec.encode(original));

      expect(restored.instructions.length, original.instructions.length);

      for (var i = 0; i < original.instructions.length; i++) {
        expect(
          restored.instructions[i].opcode,
          original.instructions[i].opcode,
        );

        expect(
          restored.instructions[i].operand,
          original.instructions[i].operand,
        );
      }
    });

    test('executes compiled arithmetic', () {
      final output = <Object?>[];

      engine.runArtifact(
        engine.build('Flexx { print 10 * 5; }'),
        onPrint: output.add,
      );

      expect(output, [50.0]);
    });

    test('executes compiled loops', () {
      final output = <Object?>[];

      const source = '''
Flexx {
  let counter = 1;

  while (counter <= 3) {
    print counter;
    counter = counter + 1;
  }
}
''';

      engine.runArtifact(engine.build(source), onPrint: output.add);

      expect(output, [1.0, 2.0, 3.0]);
    });

    test('executes compiled scoped variables', () {
      final output = <Object?>[];

      const source = '''
Flexx {
  let value = 10;

  if (true) {
    let value = 20;
    print value;
  }

  print value;
}
''';

      engine.runArtifact(engine.build(source), onPrint: output.add);

      expect(output, [20.0, 10.0]);
    });

    test('preserves logical short-circuit evaluation', () {
      final output = <Object?>[];

      engine.runArtifact(
        engine.build(
          'Flexx { print false && missing; print true || missing; }',
        ),
        onPrint: output.add,
      );

      expect(output, [false, true]);
    });

    test('preserves built-in constants', () {
      final output = <Object?>[];

      engine.runArtifact(
        engine.build('Flexx { print PI; }'),
        onPrint: output.add,
      );

      expect(output.single, closeTo(3.141592653589793, 0.000001));
    });

    test('inspects compiled artifacts', () {
      final artifact = engine.build('Flexx { print 10; }');

      expect(engine.inspectArtifact(artifact), contains('HALT'));
    });
  });

  group('Bytecode validation', () {
    Map<String, dynamic> document() {
      return jsonDecode(engine.build('Flexx { print 10; }'))
          as Map<String, dynamic>;
    }

    test('rejects invalid JSON', () {
      expect(() => codec.decode('invalid'), throwsA(isA<FormatException>()));
    });

    test('rejects invalid signatures', () {
      final value = document();
      value['magic'] = 'INVALID';

      expect(
        () => codec.decode(jsonEncode(value)),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects unsupported versions', () {
      final value = document();
      value['version'] = 999;

      expect(
        () => codec.decode(jsonEncode(value)),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects unknown opcodes', () {
      final value = document();
      value['instructions'][0]['opcode'] = 'unknown';

      expect(
        () => codec.decode(jsonEncode(value)),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects invalid constant indexes', () {
      final value = document();
      value['instructions'][0]['operand'] = 999;

      expect(
        () => codec.decode(jsonEncode(value)),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects invalid jump targets', () {
      final value = document();

      value['instructions'][0] = {'opcode': 'jump', 'operand': 999};

      expect(
        () => codec.decode(jsonEncode(value)),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects missing HALT instructions', () {
      final value = document();
      value['instructions'].removeLast();

      expect(
        () => codec.decode(jsonEncode(value)),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects empty instruction sequences', () {
      final value = document();
      value['instructions'] = [];

      expect(
        () => codec.decode(jsonEncode(value)),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects unsupported constant types', () {
      final value = document();
      value['constants'][0] = {'invalid': true};

      expect(
        () => codec.decode(jsonEncode(value)),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects unexpected operands', () {
      final value = document();
      value['instructions'].last['operand'] = 10;

      expect(
        () => codec.decode(jsonEncode(value)),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
