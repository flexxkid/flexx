import '../runtime/collections.dart';
import '../runtime/builtins.dart';
import '../ast/expression.dart';
import '../ast/statement.dart';
import '../runtime/environment.dart';
import '../token/token_type.dart';

class _ReturnSignal implements Exception {
  final Object? value;

  const _ReturnSignal(this.value);
}

class _InterpretedFunction implements FlexxCallable {
  final FunctionDeclaration declaration;
  final Environment closure;

  const _InterpretedFunction(this.declaration, this.closure);

  @override
  String toString() {
    return '<function \${declaration.name.lexeme}>';
  }
}

class _BreakSignal implements Exception {}

class _ContinueSignal implements Exception {}

class Interpreter {
  final Environment environment;
  late Environment _currentEnvironment;

  Interpreter(this.environment, {InputReader? onInput}) {
    Builtins.install(environment, onInput: onInput);
    _currentEnvironment = environment;
  }

  void interpret(Program program) {
    for (final statement in program.statements) {
      _execute(statement);
    }
  }

  void _execute(Statement statement) {
    if (statement is BreakStatement) {
      throw _BreakSignal();
    }

    if (statement is ContinueStatement) {
      throw _ContinueSignal();
    }

    if (statement is ForStatement) {
      final previous = _currentEnvironment;

      _currentEnvironment = Environment(enclosing: previous);

      try {
        if (statement.initializer != null) {
          _execute(statement.initializer!);
        }

        while (_truthy(_evaluate(statement.condition))) {
          try {
            _execute(statement.body);
          } on _ContinueSignal {
            // Continue to the increment expression.
          } on _BreakSignal {
            break;
          }

          if (statement.increment != null) {
            _evaluate(statement.increment!);
          }
        }
      } finally {
        _currentEnvironment = previous;
      }

      return;
    }

    if (statement is ConstantDeclaration) {
      _currentEnvironment.defineConstant(
        statement.name.lexeme,
        _evaluate(statement.initializer),
      );

      return;
    }

    if (statement is FunctionDeclaration) {
      _currentEnvironment.define(
        statement.name.lexeme,
        _InterpretedFunction(statement, _currentEnvironment),
      );

      return;
    }

    if (statement is ReturnStatement) {
      throw _ReturnSignal(
        statement.value == null ? null : _evaluate(statement.value!),
      );
    }

    if (statement is VariableDeclaration) {
      final value = _evaluate(statement.initializer);

      _currentEnvironment.define(statement.name.lexeme, value);
      return;
    }

    if (statement is PrintStatement) {
      print(_evaluate(statement.expression));
      return;
    }

    if (statement is ExpressionStatement) {
      _evaluate(statement.expression);
      return;
    }

    if (statement is IfStatement) {
      final condition = _evaluate(statement.condition);

      if (_truthy(condition)) {
        _execute(statement.thenBranch);
      } else if (statement.elseBranch != null) {
        _execute(statement.elseBranch!);
      }

      return;
    }

    if (statement is WhileStatement) {
      while (_truthy(_evaluate(statement.condition))) {
        try {
          _execute(statement.body);
        } on _ContinueSignal {
          continue;
        } on _BreakSignal {
          break;
        }
      }

      return;
    }

    if (statement is BlockStatement) {
      _executeBlock(
        statement.statements,
        Environment(enclosing: _currentEnvironment),
      );

      return;
    }

    throw Exception('Unsupported statement: ${statement.runtimeType}');
  }

  void _executeBlock(List<Statement> statements, Environment environment) {
    final previousEnvironment = _currentEnvironment;

    try {
      _currentEnvironment = environment;

      for (final statement in statements) {
        _execute(statement);
      }
    } finally {
      _currentEnvironment = previousEnvironment;
    }
  }

  Object? _evaluate(Expression expression) {
    if (expression is ConditionalExpression) {
      return _truthy(_evaluate(expression.condition))
          ? _evaluate(expression.whenTrue)
          : _evaluate(expression.whenFalse);
    }

    if (expression is PostfixExpression) {
      final original = _currentEnvironment.get(expression.name.lexeme);

      final value = _number(original);

      final updated = expression.operator.type == TokenType.increment
          ? value + 1
          : value - 1;

      _currentEnvironment.assign(expression.name.lexeme, updated);

      return original;
    }

    if (expression is ListExpression) {
      return expression.elements.map(_evaluate).toList();
    }

    if (expression is MapExpression) {
      final result = <Object?, Object?>{};

      for (var i = 0; i < expression.keys.length; i++) {
        final key = FlexxCollections.key(_evaluate(expression.keys[i]));

        result[key] = _evaluate(expression.values[i]);
      }

      return result;
    }

    if (expression is IndexExpression) {
      return FlexxCollections.get(
        _evaluate(expression.target),
        _evaluate(expression.index),
      );
    }

    if (expression is IndexAssignExpression) {
      return FlexxCollections.set(
        _evaluate(expression.target),
        _evaluate(expression.index),
        _evaluate(expression.value),
      );
    }

    if (expression is CallExpression) {
      final callee = _evaluate(expression.callee);

      final arguments = expression.arguments.map(_evaluate).toList();

      if (callee is NativeFunction) {
        return callee.invoke(arguments);
      }

      if (callee is! _InterpretedFunction) {
        throw StateError('Value is not callable.');
      }

      final declaration = callee.declaration;

      if (arguments.length != declaration.parameters.length) {
        throw StateError('Incorrect function argument count.');
      }

      final local = Environment(enclosing: callee.closure);

      for (var index = 0; index < arguments.length; index++) {
        local.define(declaration.parameters[index].lexeme, arguments[index]);
      }

      try {
        _executeBlock(declaration.body, local);
      } on _ReturnSignal catch (signal) {
        return signal.value;
      }

      return null;
    }

    if (expression is LiteralExpression) {
      return expression.value;
    }

    if (expression is AssignExpression) {
      final value = _evaluate(expression.value);

      _currentEnvironment.assign(expression.name.lexeme, value);

      return value;
    }

    if (expression is VariableExpression) {
      return _currentEnvironment.get(expression.name.lexeme);
    }

    if (expression is GroupingExpression) {
      return _evaluate(expression.expression);
    }

    if (expression is UnaryExpression) {
      final right = _evaluate(expression.right);

      switch (expression.operator.type) {
        case TokenType.minus:
          return -_number(right);

        case TokenType.plus:
          return _number(right);

        case TokenType.not:
          return !_truthy(right);

        default:
          throw Exception(
            'Unsupported unary operator '
            '"${expression.operator.lexeme}".',
          );
      }
    }

    if (expression is BinaryExpression) {
      return _evaluateBinary(expression);
    }

    throw Exception('Unsupported expression: ${expression.runtimeType}');
  }

  Object? _evaluateBinary(BinaryExpression expression) {
    final operatorType = expression.operator.type;

    // Logical AND: stop immediately if the left operand is false.
    if (operatorType == TokenType.and) {
      final left = _evaluate(expression.left);

      if (!_truthy(left)) {
        return false;
      }

      return _truthy(_evaluate(expression.right));
    }

    // Logical OR: stop immediately if the left operand is true.
    if (operatorType == TokenType.or) {
      final left = _evaluate(expression.left);

      if (_truthy(left)) {
        return true;
      }

      return _truthy(_evaluate(expression.right));
    }

    // Evaluate both operands for non-logical binary operators.
    final left = _evaluate(expression.left);
    final right = _evaluate(expression.right);

    switch (operatorType) {
      case TokenType.plus:
        if (left is String || right is String) {
          return '$left$right';
        }

        return _number(left) + _number(right);

      case TokenType.minus:
        return _number(left) - _number(right);

      case TokenType.multiply:
        return _number(left) * _number(right);

      case TokenType.divide:
        return _number(left) / _number(right);

      case TokenType.modulo:
        return _number(left) % _number(right);

      case TokenType.equal:
        return left == right;

      case TokenType.notEqual:
        return left != right;

      case TokenType.greater:
        return _number(left) > _number(right);

      case TokenType.greaterEqual:
        return _number(left) >= _number(right);

      case TokenType.less:
        return _number(left) < _number(right);

      case TokenType.lessEqual:
        return _number(left) <= _number(right);

      default:
        throw Exception(
          'Unsupported binary operator '
          '"${expression.operator.lexeme}".',
        );
    }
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
}
