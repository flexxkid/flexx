import 'dart:convert';

import 'bytecode.dart';
import 'instruction.dart';
import 'opcode.dart';

class BytecodeCodec {
  static const String magic = 'FLEXX_BYTECODE';
  static const int formatVersion = 1;

  const BytecodeCodec();

  String encode(Bytecode bytecode) {
    validate(bytecode);

    return const JsonEncoder.withIndent('  ').convert({
      'magic': magic,
      'version': formatVersion,
      'constants': bytecode.constants,
      'instructions': bytecode.instructions.map((instruction) {
        return {
          'opcode': instruction.opcode.name,
          'operand': instruction.operand,
        };
      }).toList(),
    });
  }

  Bytecode decode(String source) {
    final dynamic document = jsonDecode(source);

    if (document is! Map<String, dynamic>) {
      throw const FormatException('Invalid Flexx bytecode document.');
    }

    if (document['magic'] != magic) {
      throw const FormatException('Invalid Flexx bytecode signature.');
    }

    if (document['version'] != formatVersion) {
      throw FormatException(
        'Unsupported bytecode version: ${document['version']}',
      );
    }

    final rawConstants = document['constants'];
    final rawInstructions = document['instructions'];

    if (rawConstants is! List || rawInstructions is! List) {
      throw const FormatException(
        'Invalid bytecode constants or instructions.',
      );
    }

    final constants = List<Object?>.from(rawConstants);
    final instructions = <Instruction>[];

    for (final raw in rawInstructions) {
      if (raw is! Map<String, dynamic>) {
        throw const FormatException('Invalid bytecode instruction.');
      }

      final name = raw['opcode'];

      if (name is! String) {
        throw const FormatException('Invalid opcode name.');
      }

      final matches = OpCode.values.where((opcode) => opcode.name == name);

      if (matches.isEmpty) {
        throw FormatException('Unknown opcode: $name');
      }

      instructions.add(Instruction(matches.first, raw['operand']));
    }

    final bytecode = Bytecode(instructions: instructions, constants: constants);

    validate(bytecode);

    return bytecode;
  }

  void validate(Bytecode bytecode) {
    final instructions = bytecode.instructions;
    final constants = bytecode.constants;

    if (instructions.isEmpty) {
      throw const FormatException('Bytecode contains no instructions.');
    }

    if (instructions.last.opcode != OpCode.halt) {
      throw const FormatException('Bytecode must terminate with HALT.');
    }

    for (final constant in constants) {
      if (constant != null &&
          constant is! String &&
          constant is! bool &&
          constant is! num) {
        throw const FormatException('Unsupported constant type.');
      }

      if (constant is num && !constant.isFinite) {
        throw const FormatException('Non-finite numeric constant.');
      }
    }

    for (var index = 0; index < instructions.length; index++) {
      final instruction = instructions[index];
      final operand = instruction.operand;

      switch (instruction.opcode) {
        case OpCode.constant:
          if (operand is! int || operand < 0 || operand >= constants.length) {
            throw FormatException(
              'Invalid constant index at instruction $index.',
            );
          }
          break;

        case OpCode.jump:
        case OpCode.jumpIfFalse:
        case OpCode.loop:
          if (operand is! int ||
              operand < 0 ||
              operand >= instructions.length) {
            throw FormatException('Invalid jump target at instruction $index.');
          }
          break;

        case OpCode.defineGlobal:
        case OpCode.getGlobal:
        case OpCode.setGlobal:
          if (operand is! String || operand.isEmpty) {
            throw FormatException(
              'Invalid variable operand at instruction $index.',
            );
          }
          break;

        default:
          if (operand != null) {
            throw FormatException('Unexpected operand at instruction $index.');
          }
      }
    }
  }
}
