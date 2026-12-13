import '../ast/expression.dart';
import '../ast/statement.dart';
import '../diagnostics/diagnostic.dart';
import '../runtime/environment.dart';
import '../runtime/builtins.dart';
import '../runtime/standard_library.dart';
import '../token/token.dart';

class _Symbol {
  final bool immutable;
  final int? arity;

  const _Symbol({this.immutable = false, this.arity});
}

class SemanticAnalyzer {
  final List<Map<String, _Symbol>> _scopes = [];

  int _functionDepth = 0;

  void analyze(Program program) {
    _scopes.clear();
    _functionDepth = 0;

    final environment = Environment();

    Builtins.install(environment);

    _scopes.add({
      'PI': const _Symbol(immutable: true),
      'input': const _Symbol(arity: 1),
      'number': const _Symbol(arity: 1),
      'string': const _Symbol(arity: 1),
      'boolean': const _Symbol(arity: 1),
      'type': const _Symbol(arity: 1),

      for (final function in StandardLibrary.functions())
        function.name: _Symbol(arity: function.arity),
    });

    _scopes.add({});

    for (final statement in program.statements) {
      _statement(statement);
    }
  }

  Never _error(Token token, String code, String message) {
    throw FlexxDiagnostic(
      code: code,
      stage: DiagnosticStage.compiler,
      description: message,
      line: token.line,
      column: token.column,
      file: token.file,
      length: token.lexeme.isEmpty ? 1 : token.lexeme.length,
    );
  }

  _Symbol? _lookup(String name) {
    for (final scope in _scopes.reversed) {
      if (scope.containsKey(name)) {
        return scope[name];
      }
    }

    return null;
  }

  _Symbol _require(Token token) {
    final symbol = _lookup(token.lexeme);

    if (symbol == null) {
      _error(token, 'FLX4001', 'Undefined identifier "${token.lexeme}".');
    }

    return symbol;
  }

  void _assign(Token token) {
    final symbol = _require(token);

    if (symbol.immutable) {
      _error(token, 'FLX4002', 'Cannot assign to constant "${token.lexeme}".');
    }
  }

  void _declare(Token token, {bool immutable = false, int? arity}) {
    final scope = _scopes.last;

    if (scope.containsKey(token.lexeme) ||
        (_scopes.length == 2 && token.lexeme == 'PI')) {
      _error(token, 'FLX4003', 'Cannot redeclare "${token.lexeme}".');
    }

    scope[token.lexeme] = _Symbol(immutable: immutable, arity: arity);
  }

  void _scope(void Function() action) {
    _scopes.add({});

    try {
      action();
    } finally {
      _scopes.removeLast();
    }
  }

  void _statement(Statement statement) {
    if (statement is ImportStatement || statement is ExportStatement) {
      final location = statementLocations[statement];

      final declaration = statement is ImportStatement ? 'import' : 'export';

      throw FlexxDiagnostic(
        code: 'FLX5002',
        stage: DiagnosticStage.compiler,
        description:
            'The "$declaration" declaration must appear '
            'at the top level of a program or module.',
        file: location?.file,
        line: location?.line ?? 1,
        column: location?.column ?? 1,
        length: declaration.length,
      );
    }

    if (statement is VariableDeclaration) {
      _expression(statement.initializer);
      _declare(statement.name);
      return;
    }

    if (statement is ConstantDeclaration) {
      _expression(statement.initializer);
      _declare(statement.name, immutable: true);
      return;
    }

    if (statement is FunctionDeclaration) {
      _declare(statement.name, arity: statement.parameters.length);

      _functionDepth++;

      try {
        _scope(() {
          for (final parameter in statement.parameters) {
            _declare(parameter);
          }

          for (final child in statement.body) {
            _statement(child);
          }
        });
      } finally {
        _functionDepth--;
      }

      return;
    }

    if (statement is ReturnStatement) {
      if (statement.value != null) {
        _expression(statement.value!);
      }

      return;
    }

    if (statement is ExpressionStatement) {
      _expression(statement.expression);
      return;
    }

    if (statement is PrintStatement) {
      _expression(statement.expression);
      return;
    }

    if (statement is BlockStatement) {
      _scope(() {
        for (final child in statement.statements) {
          _statement(child);
        }
      });

      return;
    }

    if (statement is IfStatement) {
      _expression(statement.condition);
      _statement(statement.thenBranch);

      if (statement.elseBranch != null) {
        _statement(statement.elseBranch!);
      }

      return;
    }

    if (statement is WhileStatement) {
      _expression(statement.condition);
      _statement(statement.body);
      return;
    }

    if (statement is ForStatement) {
      _scope(() {
        if (statement.initializer != null) {
          _statement(statement.initializer!);
        }

        _expression(statement.condition);
        _statement(statement.body);

        if (statement.increment != null) {
          _expression(statement.increment!);
        }
      });

      return;
    }

    if (statement is BreakStatement || statement is ContinueStatement) {
      return;
    }

    throw UnsupportedError(
      'Unsupported semantic statement: ${statement.runtimeType}',
    );
  }

  void _expression(Expression expression) {
    if (expression is ModuleNamespaceExpression) {
      for (final name in expression.exports) {
        _require(name);
      }

      return;
    }

    if (expression is LiteralExpression) {
      return;
    }

    if (expression is VariableExpression) {
      _require(expression.name);
      return;
    }

    if (expression is AssignExpression) {
      _expression(expression.value);
      _assign(expression.name);

      // Reassignment can replace a function with another value.
      for (final scope in _scopes.reversed) {
        if (scope.containsKey(expression.name.lexeme)) {
          scope[expression.name.lexeme] = const _Symbol();
          break;
        }
      }

      return;
    }

    if (expression is PostfixExpression) {
      _assign(expression.name);
      return;
    }

    if (expression is UnaryExpression) {
      _expression(expression.right);
      return;
    }

    if (expression is BinaryExpression) {
      _expression(expression.left);
      _expression(expression.right);
      return;
    }

    if (expression is GroupingExpression) {
      _expression(expression.expression);
      return;
    }

    if (expression is ConditionalExpression) {
      _expression(expression.condition);
      _expression(expression.whenTrue);
      _expression(expression.whenFalse);
      return;
    }

    if (expression is CallExpression) {
      _expression(expression.callee);

      for (final argument in expression.arguments) {
        _expression(argument);
      }

      if (expression.callee is VariableExpression) {
        final name = (expression.callee as VariableExpression).name;

        final symbol = _lookup(name.lexeme);

        // Mutable function bindings can change before
        // a deferred function body is executed.
        final canValidateStatically =
            _functionDepth == 0 || symbol?.immutable == true;

        final arity = canValidateStatically ? symbol?.arity : null;

        if (arity != null && arity != expression.arguments.length) {
          _error(
            name,
            'FLX4004',
            '${name.lexeme} expects $arity arguments, '
                'but received ${expression.arguments.length}.',
          );
        }
      }

      return;
    }

    if (expression is ListExpression) {
      for (final element in expression.elements) {
        _expression(element);
      }

      return;
    }

    if (expression is MapExpression) {
      for (final key in expression.keys) {
        _expression(key);
      }

      for (final value in expression.values) {
        _expression(value);
      }

      return;
    }

    if (expression is IndexExpression) {
      _expression(expression.target);
      _expression(expression.index);
      return;
    }

    if (expression is IndexAssignExpression) {
      _expression(expression.target);
      _expression(expression.index);
      _expression(expression.value);
      return;
    }

    throw UnsupportedError(
      'Unsupported semantic expression: ${expression.runtimeType}',
    );
  }
}
