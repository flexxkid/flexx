import 'instruction.dart';
import '../debugger/debug_models.dart';

class Bytecode {
  final List<Instruction> instructions;
  final List<Object?> constants;

  final Map<int, SourceLocation> sourceLocations;

  const Bytecode({
    required this.instructions,
    required this.constants,
    this.sourceLocations = const {},
  });

  SourceLocation? locationAt(int address) => sourceLocations[address];

  void disassemble() {
    print('===== FLEXX BYTECODE =====');

    for (var i = 0; i < instructions.length; i++) {
      final offset = i.toString().padLeft(4, '0');

      print('$offset  ${instructions[i]}');
    }

    print('\n===== CONSTANT POOL =====');

    for (var i = 0; i < constants.length; i++) {
      print('$i: ${constants[i]}');
    }

    print('=========================');
  }
}
