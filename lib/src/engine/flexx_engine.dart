import '../compiler/bytecode.dart';
import '../compiler/bytecode_codec.dart';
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

  String build(String source) {
    return const BytecodeCodec().encode(compile(source));
  }

  Bytecode load(String artifact) {
    return const BytecodeCodec().decode(artifact);
  }

  void run(String source, {void Function(Object?)? onPrint}) {
    execute(compile(source), onPrint: onPrint);
  }

  void runArtifact(String artifact, {void Function(Object?)? onPrint}) {
    execute(load(artifact), onPrint: onPrint);
  }

  void execute(Bytecode bytecode, {void Function(Object?)? onPrint}) {
    VirtualMachine(onPrint: onPrint).run(bytecode);
  }

  String inspect(String source) {
    return inspectBytecode(compile(source));
  }

  String inspectArtifact(String artifact) {
    return inspectBytecode(load(artifact));
  }

  String inspectBytecode(Bytecode bytecode) {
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

      final opcode = instruction.opcode.name
          .replaceAllMapped(RegExp(r'[A-Z]'), (match) => '_${match.group(0)}')
          .toUpperCase();

      buffer.writeln(
        '$address  ${opcode.padRight(20)} ${instruction.operand ?? ''}',
      );
    }

    buffer.writeln();
    buffer.writeln('Total instructions: ${bytecode.instructions.length}');

    buffer.writeln('Total constants: ${bytecode.constants.length}');

    return buffer.toString();
  }
}
