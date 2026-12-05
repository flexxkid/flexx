import 'bytecode.dart';
import 'opcode.dart';

class _FlowState {
  final int stackDepth;
  final int scopeDepth;

  const _FlowState(this.stackDepth, this.scopeDepth);

  bool matches(_FlowState other) {
    return stackDepth == other.stackDepth && scopeDepth == other.scopeDepth;
  }
}

/// Validates reachable instruction paths without executing bytecode.
///
/// Structural operand validation must be performed before calling this
/// verifier.
class BytecodeFlowValidator {
  const BytecodeFlowValidator();

  void validate(Bytecode bytecode, {bool isFunction = false}) {
    final instructions = bytecode.instructions;

    if (instructions.isEmpty) {
      throw const FormatException(
        'Cannot validate an empty instruction sequence.',
      );
    }

    final states = <int, _FlowState>{};
    final pending = <int>[];

    Never fail(int address, String message) {
      throw FormatException(
        'Bytecode flow error at instruction $address: $message',
      );
    }

    void enqueue(int address, _FlowState state) {
      if (address < 0 || address >= instructions.length) {
        fail(address, 'Invalid execution destination.');
      }

      final existing = states[address];

      if (existing != null) {
        if (!existing.matches(state)) {
          fail(
            address,
            'Inconsistent execution state. '
            'Expected stack depth ${existing.stackDepth} '
            'and scope depth ${existing.scopeDepth}, '
            'received stack depth ${state.stackDepth} '
            'and scope depth ${state.scopeDepth}.',
          );
        }

        return;
      }

      states[address] = state;
      pending.add(address);
    }

    enqueue(0, const _FlowState(0, 0));

    while (pending.isNotEmpty) {
      final address = pending.removeLast();
      final instruction = instructions[address];
      final state = states[address]!;

      var stack = state.stackDepth;
      var scope = state.scopeDepth;

      void consume(int count) {
        if (count < 0 || count > stack) {
          fail(
            address,
            'Operand stack underflow. '
            'Requires $count values but only $stack are available.',
          );
        }

        stack -= count;
      }

      void produce(int count) {
        stack += count;
      }

      switch (instruction.opcode) {
        case OpCode.constant:
        case OpCode.getGlobal:
          produce(1);
          break;

        case OpCode.pop:
        case OpCode.print:
        case OpCode.defineGlobal:
        case OpCode.defineConstant:
        case OpCode.setGlobal:
          consume(1);
          break;

        case OpCode.duplicate:
          consume(1);
          produce(2);
          break;

        case OpCode.defineFunction:
          // The VM registers the compiled function directly
          // in its current environment.
          break;

        case OpCode.add:
        case OpCode.subtract:
        case OpCode.multiply:
        case OpCode.divide:
        case OpCode.modulo:
        case OpCode.equal:
        case OpCode.notEqual:
        case OpCode.greater:
        case OpCode.greaterEqual:
        case OpCode.less:
        case OpCode.lessEqual:
          consume(2);
          produce(1);
          break;

        case OpCode.and:
        case OpCode.or:
          fail(
            address,
            'Unsupported logical opcode. '
            'Logical expressions must use short-circuit control flow.',
          );

        case OpCode.negate:
        case OpCode.positive:
        case OpCode.not:
          consume(1);
          produce(1);
          break;

        case OpCode.buildList:
        case OpCode.buildModuleNamespace:
          final count = instruction.operand as int;

          consume(count);
          produce(1);
          break;

        case OpCode.buildMap:
          final count = instruction.operand as int;

          if (count > stack ~/ 2) {
            fail(address, 'Insufficient dictionary operands.');
          }

          consume(count * 2);
          produce(1);
          break;

        case OpCode.getIndex:
          consume(2);
          produce(1);
          break;

        case OpCode.setIndex:
          consume(3);
          produce(1);
          break;

        case OpCode.call:
          final count = instruction.operand as int;

          // Consume the callable independently to avoid
          // overflow when processing an invalid large count.
          consume(1);
          consume(count);
          produce(1);
          break;

        case OpCode.enterScope:
          scope++;
          break;

        case OpCode.exitScope:
          if (scope == 0) {
            fail(address, 'Cannot exit the root lexical scope.');
          }

          scope--;
          break;

        case OpCode.jump:
        case OpCode.loop:
          enqueue(instruction.operand as int, _FlowState(stack, scope));

          continue;

        case OpCode.jumpIfFalse:
          consume(1);

          enqueue(instruction.operand as int, _FlowState(stack, scope));

          break;

        case OpCode.returnValue:
          if (!isFunction) {
            fail(address, 'Return outside function.');
          }

          if (stack != 1) {
            fail(address, 'Function return requires exactly one stack value.');
          }

          consume(1);

          // Returning from nested scopes is legal.
          // The VM restores the caller's execution state.
          continue;

        case OpCode.halt:
          if (isFunction) {
            fail(address, 'Reachable HALT inside function.');
          }

          if (scope != 0) {
            fail(address, 'Program terminated with unclosed lexical scopes.');
          }

          continue;
      }

      enqueue(address + 1, _FlowState(stack, scope));
    }
  }
}
