import '../optimizer/bytecode_optimizer.dart';

import 'dart:io';

import '../modules/module_resolver.dart';
import '../semantic/semantic_analyzer.dart';
import '../compiler/bytecode.dart';
import '../compiler/bytecode_codec.dart';
import '../compiler/compiler.dart';
import '../compiler/function_prototype.dart';
import '../lexer/lexer.dart';
import '../parser/parser.dart';
import '../runtime/builtins.dart';
import '../vm/virtual_machine.dart';

class FlexxEngine {
  const FlexxEngine();

  Bytecode compile(
    String source, {
    String filename = 'main.flexx',
    bool strict = false,
  }) {
    final path = File(filename).absolute.path;
    final tokens = Lexer(source, filename: path).scanTokens();

    final parsed = Parser(tokens, filename: path).parse();

    final program = ModuleResolver().resolve(parsed, filename: filename);

    if (strict) {
      SemanticAnalyzer().analyze(program);
    }

    return Compiler().compile(program);
  }

  OptimizationResult optimize(
    String source, {
    String filename = 'main.flexx',
    bool strict = false,
  }) {
    final bytecode = compile(source, filename: filename, strict: strict);

    return const BytecodeOptimizer().optimize(bytecode);
  }

  OptimizationResult optimizeArtifact(String artifact) {
    return const BytecodeOptimizer().optimize(load(artifact));
  }

  String buildOptimized(
    String source, {
    String filename = 'main.flexx',
    bool strict = false,
  }) {
    final result = optimize(source, filename: filename, strict: strict);

    return const BytecodeCodec().encode(result.bytecode);
  }

  void check(
    String source, {
    String filename = 'main.flexx',
    bool strict = false,
  }) {
    compile(source, filename: filename, strict: strict);
  }

  String build(
    String source, {
    String filename = 'main.flexx',
    bool strict = false,
  }) {
    return const BytecodeCodec().encode(
      compile(source, filename: filename, strict: strict),
    );
  }

  Bytecode load(String artifact) {
    return const BytecodeCodec().decode(artifact);
  }

  void run(
    String source, {
    String filename = 'main.flexx',
    bool strict = false,
    void Function(Object?)? onPrint,
    InputReader? onInput,
  }) {
    execute(
      compile(source, filename: filename, strict: strict),
      onPrint: onPrint,
      onInput: onInput,
    );
  }

  void runArtifact(
    String artifact, {
    void Function(Object?)? onPrint,
    InputReader? onInput,
  }) {
    execute(load(artifact), onPrint: onPrint, onInput: onInput);
  }

  void execute(
    Bytecode bytecode, {
    void Function(Object?)? onPrint,
    InputReader? onInput,
  }) {
    VirtualMachine(onPrint: onPrint, onInput: onInput).run(bytecode);
  }

  String inspect(
    String source, {
    String filename = 'main.flexx',
    bool strict = false,
  }) {
    return inspectBytecode(compile(source, filename: filename, strict: strict));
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

      final location = bytecode.locationAt(index);
      final source = location == null
          ? ''
          : '  [${location.file}:${location.line}:${location.column}]';

      buffer.writeln(
        '$address  ${opcode.padRight(20)} '
        '${instruction.operand ?? ''}$source',
      );
    }

    buffer.writeln();
    buffer.writeln('Total instructions: ${bytecode.instructions.length}');

    buffer.writeln('Total constants: ${bytecode.constants.length}');

    for (final constant in bytecode.constants) {
      if (constant is FunctionPrototype) {
        buffer.writeln();
        buffer.writeln('FUNCTION: ${constant.name}');
        buffer.writeln('Parameters: ${constant.parameters.join(', ')}');
        buffer.writeln(inspectBytecode(constant.bytecode));
      }
    }

    return buffer.toString();
  }
}
