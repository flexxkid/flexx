import '../runtime/module_namespace.dart';
import '../runtime/collections.dart';
import '../debugger/debug_models.dart';
import '../debugger/debug_controller.dart';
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
  final String function;
  final List<String> parameters;

  const _CallFrame({
    required this.bytecode,
    required this.environment,
    required this.scopeRoot,
    required this.instructionPointer,
    required this.stackBase,
    required this.function,
    required this.parameters,
  });
}

class VirtualMachine {
  final Environment environment;
  final void Function(Object?) onPrint;
  late final Object? _inputBuiltin;

  final List<Object?> _stack = [];
  final List<_CallFrame> _frames = [];

  late Bytecode _bytecode;
  late Environment _scopeRoot;

  int _stackBase = 0;
  final int maxCallDepth;
  late Environment _currentEnvironment;

  int _instructionPointer = 0;
  bool _halted = false;
  bool _busy = false;
  String _function = '<main>';
  List<String> _parameters = const [];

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
    _inputBuiltin = this.environment.get('input');
  }

  List<Object?> get stack => List.unmodifiable(_stack);

  void _initialize(Bytecode bytecode) {
    _function = '<main>';
    _parameters = const [];
    _stack.clear();
    _frames.clear();
    _stackBase = 0;
    _bytecode = bytecode;
    _scopeRoot = environment;
    _instructionPointer = 0;
    _halted = false;
    _currentEnvironment = environment;
  }

  void run(Bytecode bytecode) {
    if (_busy) {
      throw StateError('VM is already executing.');
    }

    _busy = true;

    try {
      _initialize(bytecode);

      while (!_halted) {
        _executeInstruction();
      }
    } finally {
      _busy = false;
    }
  }

  static const _debugValueLimit = 300;
  static const _debugFrameLimit = 64;
  static const _debugBindingLimit = 48;
  static const _debugOperandLimit = 128;

  String _debugValue(Object? value, [int depth = 0]) {
    final String text;
    if (value is ModuleNamespace) {
      text =
          '<module: ${value.keys.take(6).join(', ')}'
          '${value.length > 6 ? ', …' : ''}>';
    } else if (value is List) {
      if (depth >= 2) return '<list: ${value.length}>';
      text =
          '[${value.take(6).map((item) => _debugValue(item, depth + 1)).join(', ')}'
          '${value.length > 6 ? ', …' : ''}]';
    } else if (value is Map) {
      if (depth >= 2) return '<map: ${value.length}>';
      final entries = value.entries
          .take(6)
          .map(
            (entry) =>
                '${_debugValue(entry.key, depth + 1)}: '
                '${_debugValue(entry.value, depth + 1)}',
          );
      text = '{${entries.join(', ')}${value.length > 6 ? ', …' : ''}}';
    } else {
      text = value.toString();
    }
    return text.length > _debugValueLimit
        ? '${text.substring(0, _debugValueLimit)}…'
        : text;
  }

  Map<String, String> _debugBindings(Environment env) {
    final entries = env
        .debugBindings()
        .where(
          (entry) =>
              entry.value is! NativeFunction && !entry.key.startsWith('@'),
        )
        .take(_debugBindingLimit + 1);
    final values = <String, String>{};
    for (final entry in entries) {
      if (values.length == _debugBindingLimit) {
        values['…'] = 'Additional bindings omitted';
        break;
      }
      values[entry.key] = _debugValue(entry.value);
    }
    return values;
  }

  DebugSnapshot _snapshot(DebugController controller, int address) {
    final firstOperand = _stack.length > _debugOperandLimit
        ? _stack.length - _debugOperandLimit
        : 0;
    return DebugSnapshot(
      state: controller.state,
      reason: controller.reason,
      location: _bytecode.locationAt(address),
      instructionPointer: address,
      callStack: [
        DebugFrame(
          function: _function,
          instructionPointer: address,
          location: _bytecode.locationAt(address),
          variables: _debugBindings(_currentEnvironment),
          parameters: _parameters,
        ),
        for (final frame in _frames.reversed.take(_debugFrameLimit - 1))
          DebugFrame(
            function: frame.function,
            instructionPointer: frame.instructionPointer - 1,
            location: frame.bytecode.locationAt(frame.instructionPointer - 1),
            variables: _debugBindings(frame.environment),
            parameters: frame.parameters,
          ),
      ],
      omittedFrames: _frames.length >= _debugFrameLimit
          ? _frames.length - _debugFrameLimit + 1
          : 0,
      operandOffset: firstOperand,
      operandStack: [
        for (var index = firstOperand; index < _stack.length; index++)
          _debugValue(_stack[index]),
      ],
    );
  }

  Future<void> debugRun(
    Bytecode bytecode, {
    required DebugController controller,
    required Future<void> Function(DebugSnapshot) onPause,
    void Function(DebugSnapshot, Object)? onFailure,
    bool pauseOnEntry = true,
    Future<String?> Function(String)? onInput,
    Future<void> Function()? onYield,
  }) async {
    if (_busy) {
      throw StateError('VM is already executing.');
    }

    controller.start(pauseOnEntry: pauseOnEntry);

    _busy = true;

    var address = 0;

    try {
      _initialize(bytecode);

      var count = 0;

      while (!_halted && !controller.stopRequested) {
        address = _instructionPointer;

        if (controller.beforeInstruction(
          location: _bytecode.locationAt(address),
          callDepth: _frames.length,
          instructionAddress: address,
        )) {
          await onPause(_snapshot(controller, address));

          if (controller.stopRequested) break;

          if (controller.isPaused) {
            throw StateError('Pause callback must resume or stop execution.');
          }
        }

        final input = _executeInstruction(onInput);
        if (input != null) await input;

        if (++count % 256 == 0) {
          if (onYield != null) await onYield();
          await Future<void>.delayed(Duration.zero);
        }
      }

      controller.complete();
    } catch (error) {
      controller.fail();

      onFailure?.call(_snapshot(controller, address), error);

      rethrow;
    } finally {
      _busy = false;
    }
  }

  Future<void>? _executeInstruction([
    Future<String?> Function(String)? onInput,
  ]) {
    if (_instructionPointer >= _bytecode.instructions.length) {
      throw StateError('Execution reached the end without HALT.');
    }

    final instruction = _bytecode.instructions[_instructionPointer++];

    switch (instruction.opcode) {
      case OpCode.buildList:
        final count = instruction.operand;

        if (count is! int || count < 0 || count > _stack.length - _stackBase) {
          throw StateError('Invalid list element count.');
        }

        final elements = List<Object?>.filled(count, null);

        for (var i = count - 1; i >= 0; i--) {
          elements[i] = _pop();
        }

        _push(elements.toList());
        break;

      case OpCode.buildModuleNamespace:
        final count = instruction.operand;

        if (count is! int || count < 0 || count > _stack.length - _stackBase) {
          throw StateError('Invalid module export count.');
        }

        final names = <String>[];
        final uniqueNames = <String>{};

        for (var i = 0; i < count; i++) {
          final name = _pop();

          if (name is! String ||
              name.isEmpty ||
              name.startsWith('@') ||
              !uniqueNames.add(name)) {
            throw StateError('Invalid module export name.');
          }

          names.add(name);
        }

        for (final name in names) {
          if (!_currentEnvironment.containsLocal(name)) {
            throw StateError('Undefined module export: $name.');
          }
        }

        _push(ModuleNamespace(_currentEnvironment, names.reversed));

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

        if (index is! int || index < 0 || index >= _bytecode.constants.length) {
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

        return _call(count, onInput);

      case OpCode.returnValue:
        _returnFromFunction();
        break;

      case OpCode.positive:
        _push(_number(_pop()));
        break;

      case OpCode.constant:
        final index = instruction.operand;

        if (index is! int || index < 0 || index >= _bytecode.constants.length) {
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
    return null;
  }

  Future<void>? _call(
    int argumentCount,
    Future<String?> Function(String)? onInput,
  ) {
    if (_stack.length - _stackBase < argumentCount + 1) {
      throw StateError('Insufficient values for function call.');
    }

    final arguments = List<Object?>.filled(argumentCount, null);

    for (var index = argumentCount - 1; index >= 0; index--) {
      arguments[index] = _pop();
    }

    final callee = _pop();

    if (callee is NativeFunction) {
      if (onInput != null &&
          identical(callee, _inputBuiltin) &&
          argumentCount == 1) {
        return onInput(arguments.single.toString()).then(_push);
      }
      _push(callee.invoke(arguments));
      return null;
    }

    if (callee is! CompiledFunction) {
      throw StateError('Value is not callable: $callee');
    }

    final prototype = callee.prototype;

    if (argumentCount != prototype.parameters.length) {
      throw StateError(
        '${prototype.name} expects '
        '${prototype.parameters.length} arguments, '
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
        function: _function,
        parameters: _parameters,
      ),
    );

    _stackBase = _stack.length;
    _bytecode = prototype.bytecode;
    _function = prototype.name;
    _parameters = prototype.parameters;
    _instructionPointer = 0;
    _currentEnvironment = localEnvironment;
    _scopeRoot = localEnvironment;
    return null;
  }

  void _returnFromFunction() {
    if (_frames.isEmpty) {
      throw StateError('Return outside function.');
    }

    final value = _pop();

    _stack.removeRange(_stackBase, _stack.length);

    final frame = _frames.removeLast();

    _bytecode = frame.bytecode;
    _function = frame.function;
    _parameters = frame.parameters;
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
