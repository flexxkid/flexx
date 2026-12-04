import 'package:flexx/src/compiler/compiler.dart';
import 'package:flexx/src/lexer/lexer.dart';
import 'package:flexx/src/parser/parser.dart';
import 'package:flexx/src/vm/virtual_machine.dart';
import 'package:test/test.dart';

void main() {
  group('Flexx source execution pipeline', () {
    List<Object?> execute(String source) {
      final tokens = Lexer(source).scanTokens();
      final program = Parser(tokens).parse();
      final bytecode = Compiler().compile(program);

      final output = <Object?>[];
      VirtualMachine(onPrint: output.add).run(bytecode);

      return output;
    }

    test('executes variable declarations and arithmetic', () {
      const source = '''
Flexx {
  let first = 10;
  let second = 20;
  print first + second;
}
''';

      expect(execute(source), [30.0]);
    });

    test('executes conditionals and scoped blocks', () {
      const source = '''
Flexx {
  let score = 10;

  if (score > 5) {
    print "passed";
  } else {
    print "failed";
  }
}
''';

      expect(execute(source), ['passed']);
    });

    test('executes loops and variable reassignment', () {
      const source = '''
Flexx {
  let counter = 1;

  while (counter <= 3) {
    print counter;
    counter = counter + 1;
  }
}
''';

      expect(execute(source), [1.0, 2.0, 3.0]);
    });

    test('supports built-in PI inside a block', () {
      const source = '''
Flexx {
  if (true) {
    print PI;
  }
}
''';

      expect(execute(source), [3.141592653589793]);
    });
  });
}
