import 'function_prototype.dart';

import 'dart:convert';

import 'bytecode.dart';
import 'instruction.dart';
import 'opcode.dart';

class BytecodeCodec {
  static const String magic = 'FLEXX_BYTECODE';
  static const int formatVersion = 3;

  const BytecodeCodec();

  String encode(Bytecode bytecode) {
    validate(bytecode);

    return const JsonEncoder.withIndent('  ').convert({
      'magic': magic,
      'version': formatVersion,
      'constants': bytecode.constants.map(_encodeConstant).toList(),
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

    if (document['version'] != 1 &&
        document['version'] != 2 &&
        document['version'] != formatVersion) {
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

    final constants = rawConstants.map<Object?>(_decodeConstant).toList();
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

  Object? _encodeConstant(Object? value) {
    if (value is FunctionPrototype) {
      return {
        'kind': 'function',
        'name': value.name,
        'parameters': value.parameters,
        'bytecode': jsonDecode(encode(value.bytecode)),
      };
    }

    return value;
  }

  Object? _decodeConstant(Object? value) {
    if (value is! Map) {
      return value;
    }

    if (value['kind'] != 'function' ||
        value['name'] is! String ||
        value['parameters'] is! List ||
        value['bytecode'] is! Map) {
      throw const FormatException('Invalid function constant.');
    }

    final parameters = value['parameters'] as List;

    if (parameters.any((parameter) => parameter is! String)) {
      throw const FormatException('Invalid function parameters.');
    }

    return FunctionPrototype(
      name: value['name'] as String,
      parameters: List<String>.from(parameters),
      bytecode: decode(jsonEncode(value['bytecode'])),
    );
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
      if (constant is FunctionPrototype) {
        if (constant.name.isEmpty ||
            constant.parameters.any((name) => name.isEmpty) ||
            constant.parameters.toSet().length != constant.parameters.length) {
          throw const FormatException('Invalid function declaration.');
        }

        validate(constant.bytecode);
        continue;
      }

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
        case OpCode.defineFunction:
          if (operand is! int ||
              operand < 0 ||
              operand >= constants.length ||
              constants[operand] is! FunctionPrototype) {
            throw FormatException(
              'Invalid function index at instruction $index.',
            );
          }
          break;

        case OpCode.buildList:
        case OpCode.buildMap:
          if (operand is! int || operand < 0) {
            throw FormatException(
              'Invalid collection size at instruction $index.',
            );
          }
          break;

        case OpCode.call:
          if (operand is! int || operand < 0) {
            throw FormatException(
              'Invalid argument count at instruction $index.',
            );
          }
          break;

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

        case OpCode.defineConstant:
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
