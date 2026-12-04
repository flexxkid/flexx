import '../compiler/bytecode.dart';
import '../compiler/bytecode_codec.dart';
import '../compiler/function_prototype.dart';
import '../compiler/instruction.dart';
import '../compiler/opcode.dart';
import '../debugger/debug_models.dart';

class OptimizationReport {
  final int originalInstructions;
  final int optimizedInstructions;
  final int originalConstants;
  final int optimizedConstants;
  final int passes;
  final int foldedExpressions;
  final int removedInstructions;

  const OptimizationReport({
    required this.originalInstructions,
    required this.optimizedInstructions,
    required this.originalConstants,
    required this.optimizedConstants,
    this.passes = 1,
    required this.foldedExpressions,
    required this.removedInstructions,
  });

  int get instructionsSaved => originalInstructions - optimizedInstructions;

  int get constantsSaved => originalConstants - optimizedConstants;

  double get instructionReduction => originalInstructions == 0
      ? 0
      : instructionsSaved / originalInstructions * 100;

  Map<String, Object> toJson() => {
    'originalInstructions': originalInstructions,
    'optimizedInstructions': optimizedInstructions,
    'originalConstants': originalConstants,
    'optimizedConstants': optimizedConstants,
    'passes': passes,
    'foldedExpressions': foldedExpressions,
    'removedInstructions': removedInstructions,
    'instructionsSaved': instructionsSaved,
    'constantsSaved': constantsSaved,
    'instructionReduction': instructionReduction,
  };

  @override
  String toString() {
    return '''
FLEXX OPTIMIZATION REPORT
==============================
Original instructions: $originalInstructions
Optimized instructions: $optimizedInstructions
Instructions saved: $instructionsSaved

Original constants: $originalConstants
Optimized constants: $optimizedConstants
Constants saved: $constantsSaved

Optimization passes: $passes
Folded expressions: $foldedExpressions
Removed instructions: $removedInstructions

Instruction reduction: ${instructionReduction.toStringAsFixed(2)}%
==============================
''';
  }
}

class OptimizationResult {
  final Bytecode bytecode;
  final OptimizationReport report;

  const OptimizationResult({required this.bytecode, required this.report});
}

class _OptimizationStatistics {
  int foldedExpressions = 0;
  int removedInstructions = 0;
}

class BytecodeOptimizer {
  const BytecodeOptimizer();

  OptimizationResult optimize(Bytecode source, {int maxPasses = 8}) {
    if (maxPasses < 1 || maxPasses > 64) {
      throw ArgumentError.value(
        maxPasses,
        'maxPasses',
        'Must be between 1 and 64.',
      );
    }

    const codec = BytecodeCodec();

    codec.validate(source);

    final statistics = _OptimizationStatistics();

    var optimized = source;
    var passes = 0;

    while (passes < maxPasses) {
      final previousInstructions = _instructionCount(optimized);

      final previousConstants = _constantCount(optimized);

      final candidate = _optimize(optimized, statistics);

      codec.validate(candidate);

      passes++;

      optimized = candidate;

      if (_instructionCount(candidate) == previousInstructions &&
          _constantCount(candidate) == previousConstants) {
        break;
      }
    }

    return OptimizationResult(
      bytecode: optimized,
      report: OptimizationReport(
        originalInstructions: _instructionCount(source),
        optimizedInstructions: _instructionCount(optimized),
        originalConstants: _constantCount(source),
        optimizedConstants: _constantCount(optimized),
        foldedExpressions: statistics.foldedExpressions,
        removedInstructions: statistics.removedInstructions,
        passes: passes,
      ),
    );
  }

  bool _isJump(OpCode opcode) {
    return opcode == OpCode.jump ||
        opcode == OpCode.jumpIfFalse ||
        opcode == OpCode.loop;
  }

  int _instructionCount(Bytecode bytecode) {
    var count = bytecode.instructions.length;

    for (final constant in bytecode.constants) {
      if (constant is FunctionPrototype) {
        count += _instructionCount(constant.bytecode);
      }
    }

    return count;
  }

  int _constantCount(Bytecode bytecode) {
    var count = bytecode.constants.length;

    for (final constant in bytecode.constants) {
      if (constant is FunctionPrototype) {
        count += _constantCount(constant.bytecode);
      }
    }

    return count;
  }

  Bytecode _optimize(Bytecode source, _OptimizationStatistics statistics) {
    final constants = <Object?>[
      for (final value in source.constants)
        if (value is FunctionPrototype)
          FunctionPrototype(
            name: value.name,
            parameters: value.parameters,
            bytecode: _optimize(value.bytecode, statistics),
          )
        else
          value,
    ];

    final instructions = source.instructions;

    final output = <Instruction>[];

    final locations = <int, SourceLocation>{};

    final remapping = <int, int>{};

    final jumpTargets = <int>{
      for (final instruction in instructions)
        if (_isJump(instruction.opcode)) instruction.operand as int,
    };

    void emit(Instruction instruction, int originalAddress) {
      final location = source.locationAt(originalAddress);

      if (location != null) {
        locations[output.length] = location;
      }

      output.add(instruction);
    }

    var index = 0;

    while (index < instructions.length) {
      remapping[index] = output.length;

      // Fold two primitive numeric constants followed
      // by a supported arithmetic operation.
      if (index + 2 < instructions.length &&
          !jumpTargets.contains(index + 1) &&
          !jumpTargets.contains(index + 2) &&
          _compatibleLocations(source, index, 3)) {
        final first = instructions[index];
        final second = instructions[index + 1];
        final operation = instructions[index + 2];

        if (first.opcode == OpCode.constant &&
            second.opcode == OpCode.constant) {
          final left = constants[first.operand as int];

          final right = constants[second.operand as int];

          final folded = _fold(left, right, operation.opcode);

          if (folded != null) {
            final destination = output.length;

            remapping[index + 1] = destination;
            remapping[index + 2] = destination;

            constants.add(folded);

            emit(Instruction(OpCode.constant, constants.length - 1), index);

            statistics.foldedExpressions++;
            statistics.removedInstructions += 2;

            index += 3;
            continue;
          }
        }
      }

      // A primitive constant immediately discarded
      // has no observable runtime side effects.
      if (index + 1 < instructions.length &&
          instructions[index].opcode == OpCode.constant &&
          instructions[index + 1].opcode == OpCode.pop &&
          !jumpTargets.contains(index) &&
          !jumpTargets.contains(index + 1) &&
          source.locationAt(index) == null &&
          source.locationAt(index + 1) == null) {
        final value = constants[instructions[index].operand as int];

        if (value is! FunctionPrototype) {
          remapping[index + 1] = output.length;

          statistics.removedInstructions += 2;

          index += 2;
          continue;
        }
      }

      emit(instructions[index], index);

      index++;
    }

    // Translate branch destinations to their new
    // instruction addresses.
    for (var address = 0; address < output.length; address++) {
      final instruction = output[address];

      if (_isJump(instruction.opcode)) {
        final original = instruction.operand as int;

        final destination = remapping[original];

        if (destination == null) {
          throw StateError('Missing jump destination: $original.');
        }

        output[address] = Instruction(instruction.opcode, destination);
      }
    }

    return _compactConstants(
      Bytecode(
        instructions: List.unmodifiable(output),
        constants: List.unmodifiable(constants),
        sourceLocations: Map.unmodifiable(locations),
      ),
    );
  }

  bool _compatibleLocations(Bytecode bytecode, int start, int count) {
    final first = bytecode.locationAt(start);

    for (var offset = 1; offset < count; offset++) {
      final other = bytecode.locationAt(start + offset);

      if (first == null && other == null) {
        continue;
      }

      if (first == null ||
          other == null ||
          first.file != other.file ||
          first.line != other.line ||
          first.column != other.column) {
        return false;
      }
    }

    return true;
  }

  double? _fold(Object? left, Object? right, OpCode opcode) {
    if (left is! num || right is! num) {
      return null;
    }

    final a = left.toDouble();
    final b = right.toDouble();

    // Match VM numeric semantics exactly.
    // Potentially exceptional operations are retained.
    final result = switch (opcode) {
      OpCode.add => a + b,
      OpCode.subtract => a - b,
      OpCode.multiply => a * b,
      _ => null,
    };

    if (result == null || !result.isFinite) {
      return null;
    }

    return result;
  }

  Bytecode _compactConstants(Bytecode bytecode) {
    final constants = <Object?>[];

    final primitiveIndexes = <String, int>{};

    final originalIndexes = <int, int>{};

    int translate(int oldIndex) {
      final existing = originalIndexes[oldIndex];

      if (existing != null) {
        return existing;
      }

      final value = bytecode.constants[oldIndex];

      // Never merge distinct function prototypes.
      // Preserve integer, double and signed-zero
      // representations when deduplicating constants.
      final key = switch (value) {
        null => 'null:',
        bool v => 'bool:$v',
        int v => 'int:$v',
        double v => 'double:$v',
        String v => 'string:$v',
        _ => null,
      };

      if (key != null) {
        final previous = primitiveIndexes[key];

        if (previous != null) {
          originalIndexes[oldIndex] = previous;

          return previous;
        }
      }

      final destination = constants.length;

      constants.add(value);

      originalIndexes[oldIndex] = destination;

      if (key != null) {
        primitiveIndexes[key] = destination;
      }

      return destination;
    }

    final instructions = <Instruction>[
      for (final instruction in bytecode.instructions)
        if (instruction.opcode == OpCode.constant ||
            instruction.opcode == OpCode.defineFunction)
          Instruction(instruction.opcode, translate(instruction.operand as int))
        else
          instruction,
    ];

    return Bytecode(
      instructions: List.unmodifiable(instructions),
      constants: List.unmodifiable(constants),
      sourceLocations: bytecode.sourceLocations,
    );
  }
}
