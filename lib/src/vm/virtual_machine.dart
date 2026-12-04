import '../runtime/collections.dart';
import '../compiler/function_prototype.dart';
import '../runtime/builtins.dart';
import '../runtime/compiled_function.dart';
import '../compiler/bytecode.dart';
import '../compiler/opcode.dart';
import '../runtime/environment.dart';

class _CallFrame {
  final Bytecode bytecode;
  final Environment environment;
  final Environment scopeRoot;
  final int instructionPointer;
  final int stackBase;

  const _CallFrame({
    required this.bytecode,
    required this.environment,
    required this.scopeRoot,
    required this.instructionPointer,
    required this.stackBase,
  });
}

class VirtualMachine {
  final Environment environment;
  final void Function(Object?) onPrint;

  final List<Object?> _stack = [];
  final List<_CallFrame> _frames = [];

  late Bytecode _bytecode;
  late Environment _scopeRoot;

  int _stackBase = 0;
  final int maxCallDepth;
  late Environment _currentEnvironment;

  int _instructionPointer = 0;
  bool _halted = false;

  VirtualMachine({
    Environment? environment,
    void Function(Object?)? onPrint,
    InputReader? onInput,
    this.maxCallDepth = 1024,
  }) : environment = environment ?? Environment(),
       onPrint = onPrint ?? print {
    _currentEnvironment = this.environment;
    _scopeRoot = this.environment;

    Builtins.install(this.environment, onInput: onInput);
  }

  List<Object?> get stack => List.unmodifiable(_stack);

  void run(Bytecode bytecode) {
    _stack.clear();
    _frames.clear();
    _stackBase = 0;
    _bytecode = bytecode;
    _scopeRoot = environment;
    _instructionPointer = 0;
    _halted = false;
    _currentEnvironment = environment;

    while (!_halted) {
      if (_instructionPointer >= _bytecode.instructions.length) {
        throw StateError('Execution reached the end without HALT.');
      }

      final instruction = _bytecode.instructions[_instructionPointer++];

      switch (instruction.opcode) {
        case OpCode.buildList:
          final count = instruction.operand;

          if (count is! int ||
              count < 0 ||
              count > _stack.length - _stackBase) {
            throw StateError('Invalid list element count.');
          }

          final elements = List<Object?>.filled(count, null);

          for (var i = count - 1; i >= 0; i--) {
            elements[i] = _pop();
          }

          _push(elements.toList());
          break;

        case OpCode.buildMap:
          final count = instruction.operand;

          if (count is! int ||
              count < 0 ||
              count > (_stack.length - _stackBase) ~/ 2) {
            throw StateError('Invalid dictionary entry count.');
          }

          final entries = <MapEntry<Object?, Object?>>[];

          for (var i = 0; i < count; i++) {
            final value = _pop();
            final key = FlexxCollections.key(_pop());

            entries.add(MapEntry(key, value));
          }

          _push(Map<Object?, Object?>.fromEntries(entries.reversed));

          break;

        case OpCode.getIndex:
          final index = _pop();
          final target = _pop();

          _push(FlexxCollections.get(target, index));
          break;

        case OpCode.setIndex:
          final value = _pop();
          final index = _pop();
          final target = _pop();

          _push(FlexxCollections.set(target, index, value));

          break;

        case OpCode.defineFunction:
          final index = instruction.operand;

          if (index is! int ||
              index < 0 ||
              index >= _bytecode.constants.length) {
            throw StateError('Invalid function index.');
          }

          final prototype = _bytecode.constants[index];

          if (prototype is! FunctionPrototype) {
            throw StateError('Invalid function prototype.');
          }

          _currentEnvironment.define(
            prototype.name,
            CompiledFunction(prototype, _currentEnvironment),
          );

          break;

        case OpCode.defineConstant:
          final name = instruction.operand;

          if (name is! String) {
            throw StateError('Invalid constant name.');
          }

          _currentEnvironment.defineConstant(name, _pop());

          break;

        case OpCode.call:
          final count = instruction.operand;

          if (count is! int || count < 0) {
            throw StateError('Invalid argument count.');
          }

          _call(count);
          break;

        case OpCode.returnValue:
          _returnFromFunction();
          break;

        case OpCode.positive:
          _push(_number(_pop()));
          break;

        case OpCode.constant:
          final index = instruction.operand;

          if (index is! int ||
              index < 0 ||
              index >= _bytecode.constants.length) {
            throw StateError('Invalid constant index: $index');
          }

          _push(_bytecode.constants[index]);
          break;

        case OpCode.pop:
          _pop();
          break;

        case OpCode.duplicate:
          if (_stack.length <= _stackBase) {
            throw StateError('Cannot duplicate an empty stack.');
          }

          _push(_stack.last);
          break;

        case OpCode.defineGlobal:
          final name = instruction.operand;

          if (name is! String) {
            throw StateError('Invalid global variable name: $name');
          }

          _currentEnvironment.define(name, _pop());
          break;

        case OpCode.getGlobal:
          final name = instruction.operand;

          if (name is! String) {
            throw StateError('Invalid global variable name: $name');
          }

          _push(_currentEnvironment.get(name));
          break;

        case OpCode.setGlobal:
          final name = instruction.operand;

          if (name is! String) {
            throw StateError('Invalid global variable name: $name');
          }

          _currentEnvironment.assign(name, _pop());
          break;

        case OpCode.add:
          final right = _pop();
          final left = _pop();

          if (left is String || right is String) {
            _push('$left$right');
          } else {
            _push(_number(left) + _number(right));
          }
          break;

        case OpCode.subtract:
          final right = _number(_pop());
          final left = _number(_pop());
          _push(left - right);
          break;

        case OpCode.multiply:
          final right = _number(_pop());
          final left = _number(_pop());
          _push(left * right);
          break;

        case OpCode.divide:
          final right = _number(_pop());
          final left = _number(_pop());
          _push(left / right);
          break;

        case OpCode.modulo:
          final right = _number(_pop());
          final left = _number(_pop());
          _push(left % right);
          break;

        case OpCode.negate:
          _push(-_number(_pop()));
          break;

        case OpCode.equal:
          final right = _pop();
          final left = _pop();
          _push(left == right);
          break;

        case OpCode.notEqual:
          final right = _pop();
          final left = _pop();
          _push(left != right);
          break;

        case OpCode.greater:
          final right = _number(_pop());
          final left = _number(_pop());
          _push(left > right);
          break;

        case OpCode.greaterEqual:
          final right = _number(_pop());
          final left = _number(_pop());
          _push(left >= right);
          break;

        case OpCode.less:
          final right = _number(_pop());
          final left = _number(_pop());
          _push(left < right);
          break;

        case OpCode.lessEqual:
          final right = _number(_pop());
          final left = _number(_pop());
          _push(left <= right);
          break;

        case OpCode.not:
          _push(!_truthy(_pop()));
          break;

        case OpCode.print:
          onPrint(_pop());
          break;

        case OpCode.jump:
          _instructionPointer = _jumpTarget(
            instruction.operand,
            _bytecode.instructions.length,
          );
          break;

        case OpCode.jumpIfFalse:
          final target = _jumpTarget(
            instruction.operand,
            _bytecode.instructions.length,
          );

          final condition = _pop();

          if (!_truthy(condition)) {
            _instructionPointer = target;
          }
          break;

        case OpCode.loop:
          _instructionPointer = _jumpTarget(
            instruction.operand,
            _bytecode.instructions.length,
          );
          break;

        case OpCode.enterScope:
          _currentEnvironment = Environment(enclosing: _currentEnvironment);
          break;

        case OpCode.exitScope:
          final enclosing = _currentEnvironment.enclosing;

          if (enclosing == null || identical(_currentEnvironment, _scopeRoot)) {
            throw StateError('Cannot exit the global scope.');
          }

          _currentEnvironment = enclosing;
          break;

        case OpCode.halt:
          if (_frames.isNotEmpty) {
            throw StateError('Unexpected HALT inside function.');
          }

          _halted = true;
          break;

        default:
          throw UnsupportedError(
            'VM instruction not implemented: ${instruction.opcode}',
          );
      }
    }
  }

  void _call(int argumentCount) {
    if (_stack.length - _stackBase < argumentCount + 1) {
      throw StateError('Insufficient values for function call.');
    }

    final arguments = List<Object?>.filled(argumentCount, null);

    for (var index = argumentCount - 1; index >= 0; index--) {
      arguments[index] = _pop();
    }

    final callee = _pop();

    if (callee is NativeFunction) {
      _push(callee.invoke(arguments));
      return;
    }

    if (callee is! CompiledFunction) {
      throw StateError('Value is not callable: $callee');
    }

    final prototype = callee.prototype;

    if (argumentCount != prototype.parameters.length) {
      throw StateError(
        '\${prototype.name} expects '
        '\${prototype.parameters.length} arguments, '
        'but received $argumentCount.',
      );
    }

    if (_frames.length >= maxCallDepth) {
      throw StateError('Maximum function call depth exceeded.');
    }

    final localEnvironment = Environment(enclosing: callee.closure);

    for (var index = 0; index < argumentCount; index++) {
      localEnvironment.define(prototype.parameters[index], arguments[index]);
    }

    _frames.add(
      _CallFrame(
        bytecode: _bytecode,
        environment: _currentEnvironment,
        scopeRoot: _scopeRoot,
        instructionPointer: _instructionPointer,
        stackBase: _stackBase,
      ),
    );

    _stackBase = _stack.length;
    _bytecode = prototype.bytecode;
    _instructionPointer = 0;
    _currentEnvironment = localEnvironment;
    _scopeRoot = localEnvironment;
  }

  void _returnFromFunction() {
    if (_frames.isEmpty) {
      throw StateError('Return outside function.');
    }

    final value = _pop();

    _stack.removeRange(_stackBase, _stack.length);

    final frame = _frames.removeLast();

    _bytecode = frame.bytecode;
    _currentEnvironment = frame.environment;
    _scopeRoot = frame.scopeRoot;
    _instructionPointer = frame.instructionPointer;
    _stackBase = frame.stackBase;

    _push(value);
  }

  int _jumpTarget(Object? operand, int instructionCount) {
    if (operand is! int || operand < 0 || operand >= instructionCount) {
      throw StateError('Invalid jump target: $operand');
    }

    return operand;
  }

  double _number(Object? value) {
    if (value is num) {
      return value.toDouble();
    }

    throw Exception('Expected a number, but got ${value.runtimeType}.');
  }

  bool _truthy(Object? value) {
    if (value == null) {
      return false;
    }

    if (value is bool) {
      return value;
    }

    return true;
  }

  void _push(Object? value) {
    _stack.add(value);
  }

  Object? _pop() {
    if (_stack.length <= _stackBase) {
      throw StateError('Stack underflow.');
    }

    return _stack.removeLast();
  }
}
