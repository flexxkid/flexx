import '../compiler/bytecode.dart';
import '../compiler/compiler.dart';
import '../lexer/lexer.dart';
import '../parser/parser.dart';
import '../vm/virtual_machine.dart';

class FlexxEngine {
  const FlexxEngine();

  Bytecode compile(String source) {
    final tokens = Lexer(source).scanTokens();
    final program = Parser(tokens).parse();

    return Compiler().compile(program);
  }

  void check(String source) {
    compile(source);
  }

  void run(String source, {void Function(Object?)? onPrint}) {
    final bytecode = compile(source);

    execute(bytecode, onPrint: onPrint);
  }

  void execute(Bytecode bytecode, {void Function(Object?)? onPrint}) {
    VirtualMachine(onPrint: onPrint).run(bytecode);
  }

  String inspect(String source) {
    final bytecode = compile(source);
    final buffer = StringBuffer();

    buffer.writeln('FLEXX BYTECODE');
    buffer.writeln('==============================');
    buffer.writeln();

    buffer.writeln('CONSTANTS');

    for (var index = 0; index < bytecode.constants.length; index++) {
      buffer.writeln('[$index] ${bytecode.constants[index]}');
    }

    buffer.writeln();
    buffer.writeln('INSTRUCTIONS');

    for (var index = 0; index < bytecode.instructions.length; index++) {
      final instruction = bytecode.instructions[index];

      final address = index.toString().padLeft(4, '0');
      final opcode = instruction.opcode.name.toUpperCase();
      final operand = instruction.operand;

      buffer.writeln('$address  ${opcode.padRight(20)} ${operand ?? ''}');
    }

    buffer.writeln();
    buffer.writeln('Total instructions: ${bytecode.instructions.length}');

    buffer.writeln('Total constants: ${bytecode.constants.length}');

    return buffer.toString();
  }
}
