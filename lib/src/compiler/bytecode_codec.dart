import 'bytecode_flow_validator.dart';
import 'function_prototype.dart';
import '../debugger/debug_models.dart';

import 'dart:convert';

import 'bytecode.dart';
import 'instruction.dart';
import 'opcode.dart';

class BytecodeCodec {
  static const String magic = 'FLEXX_BYTECODE';
  static const int formatVersion = 4;

  static const int maxArtifactCharacters = 32 * 1024 * 1024;
  static const int maxJsonDepth = 256;
  static const int maxInstructions = 1000000;
  static const int maxConstants = 250000;

  void _checkArtifactSize(String source) {
    if (source.length > maxArtifactCharacters) {
      throw const FormatException(
        'Bytecode artifact exceeds the supported size limit.',
      );
    }

    var depth = 0;
    var quoted = false;
    var escaped = false;

    for (final character in source.codeUnits) {
      if (quoted) {
        if (escaped) {
          escaped = false;
        } else if (character == 92) {
          escaped = true;
        } else if (character == 34) {
          quoted = false;
        }

        continue;
      }

      if (character == 34) {
        quoted = true;
      } else if (character == 123 || character == 91) {
        depth++;

        if (depth > maxJsonDepth) {
          throw const FormatException(
            'Bytecode artifact exceeds the supported nesting limit.',
          );
        }
      } else if (character == 125 || character == 93) {
        depth--;
      }
    }
  }

  const BytecodeCodec();

  String encode(Bytecode bytecode, {bool isFunction = false}) {
    validate(bytecode, isFunction: isFunction);

    return const JsonEncoder.withIndent('  ').convert({
      'magic': magic,
      'version': formatVersion,
      if (bytecode.sourceLocations.isNotEmpty)
        'sourceLocations': {
          for (final entry in bytecode.sourceLocations.entries)
            entry.key.toString(): entry.value.toJson(),
        },
      'constants': bytecode.constants.map(_encodeConstant).toList(),
      'instructions': bytecode.instructions.map((instruction) {
        return {
          'opcode': instruction.opcode.name,
          'operand': instruction.operand,
        };
      }).toList(),
    });
  }

  Bytecode decode(String source, {bool isFunction = false}) {
    _checkArtifactSize(source);

    final dynamic document = jsonDecode(source);

    if (document is! Map<String, dynamic>) {
      throw const FormatException('Invalid Flexx bytecode document.');
    }

    if (document['magic'] != magic) {
      throw const FormatException('Invalid Flexx bytecode signature.');
    }

    final version = document['version'];

    if (version is! int || version < 1 || version > formatVersion) {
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

    if (rawConstants.length > maxConstants ||
        rawInstructions.length > maxInstructions) {
      throw const FormatException(
        'Bytecode artifact exceeds supported collection limits.',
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

      final opcode = matches.first;

      if (opcode == OpCode.buildModuleNamespace && version < 4) {
        throw FormatException(
          'Opcode ${opcode.name} requires bytecode format 4.',
        );
      }

      instructions.add(Instruction(opcode, raw['operand']));
    }

    final locations = <int, SourceLocation>{};

    final rawLocations = document['sourceLocations'];

    if (rawLocations != null) {
      if (rawLocations is! Map<String, dynamic>) {
        throw const FormatException('Invalid source map.');
      }

      for (final entry in rawLocations.entries) {
        final address = int.tryParse(entry.key);
        final value = entry.value;

        if (address == null ||
            address < 0 ||
            address >= instructions.length ||
            value is! Map<String, dynamic> ||
            value['file'] is! String ||
            (value['file'] as String).isEmpty ||
            value['line'] is! int ||
            (value['line'] as int) < 1 ||
            value['column'] is! int ||
            (value['column'] as int) < 1) {
          throw const FormatException('Invalid source location.');
        }

        locations[address] = SourceLocation(
          file: value['file'] as String,
          line: value['line'] as int,
          column: value['column'] as int,
        );
      }
    }

    final bytecode = Bytecode(
      instructions: instructions,
      constants: constants,
      sourceLocations: Map.unmodifiable(locations),
    );

    validate(bytecode, isFunction: isFunction);

    return bytecode;
  }

  Object? _encodeConstant(Object? value) {
    if (value is FunctionPrototype) {
      return {
        'kind': 'function',
        'name': value.name,
        'parameters': value.parameters,
        'bytecode': jsonDecode(encode(value.bytecode, isFunction: true)),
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
      bytecode: decode(jsonEncode(value['bytecode']), isFunction: true),
    );
  }

  void validate(Bytecode bytecode, {bool isFunction = false}) {
    final instructions = bytecode.instructions;
    final constants = bytecode.constants;

    if (constants.length > maxConstants ||
        instructions.length > maxInstructions) {
      throw const FormatException(
        'Bytecode exceeds supported collection limits.',
      );
    }

    for (final entry in bytecode.sourceLocations.entries) {
      if (entry.key < 0 ||
          entry.key >= instructions.length ||
          entry.value.file.isEmpty ||
          entry.value.line < 1 ||
          entry.value.column < 1) {
        throw const FormatException('Invalid source location.');
      }
    }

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

        validate(constant.bytecode, isFunction: true);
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
        case OpCode.buildModuleNamespace:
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

    const BytecodeFlowValidator().validate(bytecode, isFunction: isFunction);
  }
}
