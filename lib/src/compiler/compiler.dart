import 'function_prototype.dart';
import '../debugger/debug_models.dart';
import '../ast/expression.dart';
import '../ast/statement.dart';
import '../token/token_type.dart';
import 'bytecode.dart';
import 'instruction.dart';
import 'opcode.dart';

class _LoopContext {
  final int scopeDepth;
  final List<int> breaks = [];
  final List<int> continues = [];

  _LoopContext(this.scopeDepth);
}

class Compiler {
  final List<_LoopContext> _loops = [];
  int _scopeDepth = 0;

  final List<Instruction> _instructions = [];
  final Map<int, SourceLocation> _locations = {};
  SourceLocation? _location;
  final List<Object?> _constants = [];

  Bytecode compile(Program program) {
    _instructions.clear();
    _locations.clear();
    _location = null;
    _loops.clear();
    _scopeDepth = 0;
    _constants.clear();

    for (final statement in program.statements) {
      _compileStatement(statement);
    }

    _emit(OpCode.halt);

    return Bytecode(
      instructions: List.unmodifiable(_instructions),
      constants: List.unmodifiable(_constants),
      sourceLocations: Map.unmodifiable(_locations),
    );
  }

  Bytecode compileFunction(List<Statement> statements) {
    _instructions.clear();
    _locations.clear();
    _location = null;
    _loops.clear();
    _scopeDepth = 0;
    _constants.clear();

    for (final statement in statements) {
      _compileStatement(statement);
    }

    // Functions without an explicit return produce null.
    _emitConstant(null);
    _emit(OpCode.returnValue);

    // Retain the structural bytecode terminator.
    _emit(OpCode.halt);

    return Bytecode(
      instructions: List.unmodifiable(_instructions),
      constants: List.unmodifiable(_constants),
      sourceLocations: Map.unmodifiable(_locations),
    );
  }

  void _compileStatement(Statement statement) {
    final previous = _location;

    _location = statementLocations[statement] ?? previous;

    try {
      _compileStatementBody(statement);
    } finally {
      _location = previous;
    }
  }

  void _compileStatementBody(Statement statement) {
    if (statement is ForStatement) {
      _compileFor(statement);
      return;
    }

    if (statement is BreakStatement || statement is ContinueStatement) {
      if (_loops.isEmpty) {
        throw StateError('Loop control outside loop.');
      }

      final context = _loops.last;

      for (var depth = _scopeDepth; depth > context.scopeDepth; depth--) {
        _emit(OpCode.exitScope);
      }

      final jump = _emitJump(OpCode.jump);

      if (statement is BreakStatement) {
        context.breaks.add(jump);
      } else {
        context.continues.add(jump);
      }

      return;
    }

    if (statement is ConstantDeclaration) {
      _compileExpression(statement.initializer);
      _emit(OpCode.defineConstant, statement.name.lexeme);
      return;
    }

    if (statement is FunctionDeclaration) {
      final compiler = Compiler();

      final functionBytecode = compiler.compileFunction(statement.body);

      final prototype = FunctionPrototype(
        name: statement.name.lexeme,
        parameters: statement.parameters
            .map((parameter) => parameter.lexeme)
            .toList(growable: false),
        bytecode: functionBytecode,
      );

      _emit(OpCode.defineFunction, _addConstant(prototype));

      return;
    }

    if (statement is ReturnStatement) {
      if (statement.value == null) {
        _emitConstant(null);
      } else {
        _compileExpression(statement.value!);
      }

      _emit(OpCode.returnValue);
      return;
    }

    if (statement is VariableDeclaration) {
      _compileExpression(statement.initializer);
      _emit(OpCode.defineGlobal, statement.name.lexeme);
      return;
    }

    if (statement is PrintStatement) {
      _compileExpression(statement.expression);
      _emit(OpCode.print);
      return;
    }

    if (statement is ExpressionStatement) {
      _compileExpression(statement.expression);
      _emit(OpCode.pop);
      return;
    }

    if (statement is BlockStatement) {
      _compileBlock(statement);
      return;
    }

    if (statement is IfStatement) {
      _compileIf(statement);
      return;
    }

    if (statement is WhileStatement) {
      _compileWhile(statement);
      return;
    }

    throw UnsupportedError('Unsupported statement: ${statement.runtimeType}');
  }

  void _enterScope() {
    _emit(OpCode.enterScope);
    _scopeDepth++;
  }

  void _exitScope() {
    _emit(OpCode.exitScope);
    _scopeDepth--;
  }

  void _compileBlock(BlockStatement block) {
    _enterScope();

    for (final statement in block.statements) {
      _compileStatement(statement);
    }

    _exitScope();
  }

  void _compileIf(IfStatement statement) {
    _compileExpression(statement.condition);

    final thenJump = _emitJump(OpCode.jumpIfFalse);

    _compileStatement(statement.thenBranch);

    if (statement.elseBranch != null) {
      final elseJump = _emitJump(OpCode.jump);

      _patchJump(thenJump);

      _compileStatement(statement.elseBranch!);

      _patchJump(elseJump);
    } else {
      _patchJump(thenJump);
    }
  }

  void _patchTo(int index, int destination) {
    _instructions[index] = Instruction(
      _instructions[index].opcode,
      destination,
    );
  }

  void _compileWhile(WhileStatement statement) {
    final loopStart = _instructions.length;

    _compileExpression(statement.condition);

    final exitJump = _emitJump(OpCode.jumpIfFalse);

    final context = _LoopContext(_scopeDepth);
    _loops.add(context);

    _compileStatement(statement.body);

    for (final jump in context.continues) {
      _patchTo(jump, loopStart);
    }

    _emit(OpCode.loop, loopStart);

    _patchJump(exitJump);

    for (final jump in context.breaks) {
      _patchJump(jump);
    }

    _loops.removeLast();
  }

  void _compileFor(ForStatement statement) {
    _enterScope();

    if (statement.initializer != null) {
      _compileStatement(statement.initializer!);
    }

    final loopStart = _instructions.length;

    _compileExpression(statement.condition);

    final exitJump = _emitJump(OpCode.jumpIfFalse);

    final context = _LoopContext(_scopeDepth);
    _loops.add(context);

    _compileStatement(statement.body);

    for (final jump in context.continues) {
      _patchJump(jump);
    }

    if (statement.increment != null) {
      _compileExpression(statement.increment!);
      _emit(OpCode.pop);
    }

    _emit(OpCode.loop, loopStart);

    _patchJump(exitJump);

    for (final jump in context.breaks) {
      _patchJump(jump);
    }

    _loops.removeLast();

    _exitScope();
  }

  void _compileExpression(Expression expression) {
    if (expression is ModuleNamespaceExpression) {
      for (final name in expression.exports) {
        _emitConstant(name.lexeme);
      }

      _emit(OpCode.buildModuleNamespace, expression.exports.length);

      return;
    }

    if (expression is ConditionalExpression) {
      _compileExpression(expression.condition);

      final falseJump = _emitJump(OpCode.jumpIfFalse);

      _compileExpression(expression.whenTrue);

      final endJump = _emitJump(OpCode.jump);

      _patchJump(falseJump);

      _compileExpression(expression.whenFalse);

      _patchJump(endJump);
      return;
    }

    if (expression is PostfixExpression) {
      _emit(OpCode.getGlobal, expression.name.lexeme);
      _emit(OpCode.duplicate);
      _emit(OpCode.positive);
      _emitConstant(1.0);

      _emit(
        expression.operator.type == TokenType.increment
            ? OpCode.add
            : OpCode.subtract,
      );

      _emit(OpCode.setGlobal, expression.name.lexeme);

      return;
    }

    if (expression is ListExpression) {
      for (final element in expression.elements) {
        _compileExpression(element);
      }

      _emit(OpCode.buildList, expression.elements.length);
      return;
    }

    if (expression is MapExpression) {
      for (var i = 0; i < expression.keys.length; i++) {
        _compileExpression(expression.keys[i]);
        _compileExpression(expression.values[i]);
      }

      _emit(OpCode.buildMap, expression.keys.length);
      return;
    }

    if (expression is IndexExpression) {
      _compileExpression(expression.target);
      _compileExpression(expression.index);

      _emit(OpCode.getIndex);
      return;
    }

    if (expression is IndexAssignExpression) {
      _compileExpression(expression.target);
      _compileExpression(expression.index);
      _compileExpression(expression.value);

      _emit(OpCode.setIndex);
      return;
    }

    if (expression is CallExpression) {
      _compileExpression(expression.callee);

      for (final argument in expression.arguments) {
        _compileExpression(argument);
      }

      _emit(OpCode.call, expression.arguments.length);
      return;
    }

    if (expression is LiteralExpression) {
      _compileLiteral(expression);
      return;
    }

    if (expression is VariableExpression) {
      _emit(OpCode.getGlobal, expression.name.lexeme);
      return;
    }

    if (expression is GroupingExpression) {
      _compileExpression(expression.expression);
      return;
    }

    if (expression is UnaryExpression) {
      _compileUnary(expression);
      return;
    }

    if (expression is BinaryExpression) {
      _compileBinary(expression);
      return;
    }

    if (expression is AssignExpression) {
      _compileExpression(expression.value);
      _emit(OpCode.duplicate);
      _emit(OpCode.setGlobal, expression.name.lexeme);
      return;
    }

    throw UnsupportedError('Unsupported expression: ${expression.runtimeType}');
  }

  void _compileLiteral(LiteralExpression expression) {
    final value = expression.value;

    if (value == null || value is num || value is String || value is bool) {
      final index = _addConstant(value);
      _emit(OpCode.constant, index);
      return;
    }

    throw UnsupportedError('Unsupported literal: $value');
  }

  void _compileUnary(UnaryExpression expression) {
    _compileExpression(expression.right);

    switch (expression.operator.type) {
      case TokenType.minus:
        _emit(OpCode.negate);
        break;

      case TokenType.plus:
        _emit(OpCode.positive);
        break;

      case TokenType.not:
        _emit(OpCode.not);
        break;

      default:
        throw UnsupportedError(
          'Unsupported unary operator: ${expression.operator.lexeme}',
        );
    }
  }

  void _compileBinary(BinaryExpression expression) {
    final operatorType = expression.operator.type;

    if (operatorType == TokenType.and) {
      _compileLogicalAnd(expression);
      return;
    }

    if (operatorType == TokenType.or) {
      _compileLogicalOr(expression);
      return;
    }

    _compileExpression(expression.left);
    _compileExpression(expression.right);

    switch (operatorType) {
      case TokenType.plus:
        _emit(OpCode.add);
        break;

      case TokenType.minus:
        _emit(OpCode.subtract);
        break;

      case TokenType.multiply:
        _emit(OpCode.multiply);
        break;

      case TokenType.divide:
        _emit(OpCode.divide);
        break;

      case TokenType.modulo:
        _emit(OpCode.modulo);
        break;

      case TokenType.equal:
        _emit(OpCode.equal);
        break;

      case TokenType.notEqual:
        _emit(OpCode.notEqual);
        break;

      case TokenType.greater:
        _emit(OpCode.greater);
        break;

      case TokenType.greaterEqual:
        _emit(OpCode.greaterEqual);
        break;

      case TokenType.less:
        _emit(OpCode.less);
        break;

      case TokenType.lessEqual:
        _emit(OpCode.lessEqual);
        break;

      default:
        throw UnsupportedError(
          'Unsupported binary operator: ${expression.operator.lexeme}',
        );
    }
  }

  void _compileLogicalAnd(BinaryExpression expression) {
    _compileExpression(expression.left);

    // A false left operand skips evaluation of the right operand.
    final falseJump = _emitJump(OpCode.jumpIfFalse);

    _compileExpression(expression.right);

    // Normalize the right operand to a boolean.
    _emit(OpCode.not);
    _emit(OpCode.not);

    final endJump = _emitJump(OpCode.jump);

    _patchJump(falseJump);

    _emitConstant(false);

    _patchJump(endJump);
  }

  void _compileLogicalOr(BinaryExpression expression) {
    _compileExpression(expression.left);

    // A true left operand skips evaluation of the right operand.
    final rightJump = _emitJump(OpCode.jumpIfFalse);

    _emitConstant(true);

    final endJump = _emitJump(OpCode.jump);

    _patchJump(rightJump);

    _compileExpression(expression.right);

    // Normalize the right operand to a boolean.
    _emit(OpCode.not);
    _emit(OpCode.not);

    _patchJump(endJump);
  }

  void _emitConstant(Object? value) {
    final index = _addConstant(value);
    _emit(OpCode.constant, index);
  }

  int _addConstant(Object? value) {
    _constants.add(value);
    return _constants.length - 1;
  }

  void _emit(OpCode opcode, [Object? operand]) {
    final location = _location;

    if (location != null) {
      _locations[_instructions.length] = location;
    }

    _instructions.add(Instruction(opcode, operand));
  }

  int _emitJump(OpCode opcode) {
    final index = _instructions.length;
    _emit(opcode, -1);
    return index;
  }

  void _patchJump(int instructionIndex) {
    final instruction = _instructions[instructionIndex];

    _instructions[instructionIndex] = Instruction(
      instruction.opcode,
      _instructions.length,
    );
  }
}
