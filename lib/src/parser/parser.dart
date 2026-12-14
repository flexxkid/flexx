import '../diagnostics/diagnostic.dart';
import '../debugger/debug_models.dart';
import '../ast/expression.dart';
import '../ast/statement.dart';
import '../token/token.dart';
import '../token/token_type.dart';

class Parser {
  final List<Token> tokens;
  int _current = 0;
  int _functionDepth = 0;
  int _loopDepth = 0;
  int _syntheticId = 0;

  final String filename;

  Parser(this.tokens, {this.filename = 'main.flexx'});

  Program parse() {
    _consume(
      TokenType.flexx,
      'Expected "Flexx" at the beginning of the program.',
    );

    _consume(TokenType.leftBrace, 'Expected "{" after Flexx.');

    final statements = <Statement>[];

    while (!_check(TokenType.rightBrace) && !_isAtEnd()) {
      statements.add(_statement());
    }

    _consume(TokenType.rightBrace, 'Expected "}" after program.');

    _consume(TokenType.eof, 'Expected end of file after program.');

    return Program(statements);
  }

  Statement _statement() {
    final token = _peek();
    final statement = _parseStatement();

    final location = SourceLocation(
      file: filename,
      line: token.line,
      column: token.column,
    );

    statementLocations[statement] = location;

    if (statement is ExportStatement) {
      statementLocations[statement.declaration] = location;
    }

    return statement;
  }

  Statement _parseStatement() {
    if (_match(TokenType.importKeyword)) {
      final path = _consume(TokenType.string, 'Expected module path.');

      _consume(TokenType.asKeyword, 'Expected "as" after module path.');

      final alias = _consume(TokenType.identifier, 'Expected module alias.');

      _consume(TokenType.semicolon, 'Expected ";" after import.');

      return ImportStatement(path, alias);
    }

    if (_match(TokenType.exportKeyword)) {
      final keyword = _previous();

      if (_match(TokenType.fnKeyword)) {
        return ExportStatement(keyword, _functionDeclaration());
      }

      if (_match(TokenType.constKeyword)) {
        return ExportStatement(keyword, _constantDeclaration());
      }

      if (_match(TokenType.let)) {
        return ExportStatement(keyword, _variableDeclaration());
      }

      throw _error(
        keyword,
        'Expected function, constant or variable after export.',
      );
    }

    if (_match(TokenType.forKeyword)) {
      return _forStatement();
    }

    if (_match(TokenType.breakKeyword)) {
      final keyword = _previous();

      if (_loopDepth == 0) {
        throw _error(keyword, 'Break outside loop.');
      }

      _consume(TokenType.semicolon, 'Expected ";" after break.');

      return BreakStatement(keyword);
    }

    if (_match(TokenType.continueKeyword)) {
      final keyword = _previous();

      if (_loopDepth == 0) {
        throw _error(keyword, 'Continue outside loop.');
      }

      _consume(TokenType.semicolon, 'Expected ";" after continue.');

      return ContinueStatement(keyword);
    }

    if (_match(TokenType.fnKeyword)) {
      return _functionDeclaration();
    }

    if (_match(TokenType.returnKeyword)) {
      return _returnStatement();
    }

    if (_match(TokenType.constKeyword)) {
      return _constantDeclaration();
    }

    if (_match(TokenType.leftBrace)) {
      return BlockStatement(_blockBody());
    }

    if (_match(TokenType.let)) {
      return _variableDeclaration();
    }

    if (_match(TokenType.print)) {
      return _printStatement();
    }

    if (_match(TokenType.ifKeyword)) {
      return _ifStatement();
    }
    if (_match(TokenType.whileKeyword)) {
      return _whileStatement();
    }
    return _expressionStatement();
  }

  List<Statement> _blockBody() {
    final statements = <Statement>[];

    while (!_check(TokenType.rightBrace) && !_isAtEnd()) {
      statements.add(_statement());
    }

    _consume(TokenType.rightBrace, 'Expected "}" after block.');

    return statements;
  }

  Statement _functionDeclaration() {
    final name = _consume(TokenType.identifier, 'Expected function name.');

    _consume(TokenType.leftParen, 'Expected "(" after function name.');

    final parameters = <Token>[];
    final names = <String>{};

    if (!_check(TokenType.rightParen)) {
      do {
        final parameter = _consume(
          TokenType.identifier,
          'Expected parameter name.',
        );

        if (!names.add(parameter.lexeme)) {
          throw _error(parameter, 'Duplicate function parameter.');
        }

        parameters.add(parameter);
      } while (_match(TokenType.comma));
    }

    _consume(TokenType.rightParen, 'Expected ")" after parameters.');

    _consume(TokenType.leftBrace, 'Expected "{" before function body.');

    final previousLoopDepth = _loopDepth;
    _loopDepth = 0;
    _functionDepth++;

    try {
      return FunctionDeclaration(name, parameters, _blockBody());
    } finally {
      _functionDepth--;
      _loopDepth = previousLoopDepth;
    }
  }

  Statement _returnStatement() {
    final keyword = _previous();

    if (_functionDepth == 0) {
      throw _error(keyword, 'Return is only allowed inside a function.');
    }

    final value = _check(TokenType.semicolon) ? null : _expression();

    _consume(TokenType.semicolon, 'Expected ";" after return.');

    return ReturnStatement(keyword, value);
  }

  Statement _constantDeclaration() {
    final name = _consume(TokenType.identifier, 'Expected constant name.');

    _consume(TokenType.assign, 'Expected "=" after constant name.');

    final initializer = _expression();

    _consume(TokenType.semicolon, 'Expected ";" after constant declaration.');

    return ConstantDeclaration(name, initializer);
  }

  Statement _ifStatement() {
    _consume(TokenType.leftParen, 'Expected "(" after "if".');

    final condition = _expression();

    _consume(TokenType.rightParen, 'Expected ")" after condition.');

    _consume(TokenType.leftBrace, 'Expected "{" before if branch.');

    final thenStatements = <Statement>[];

    while (!_check(TokenType.rightBrace) && !_isAtEnd()) {
      thenStatements.add(_statement());
    }

    _consume(TokenType.rightBrace, 'Expected "}" after if branch.');

    final thenBranch = BlockStatement(thenStatements);

    Statement? elseBranch;

    if (_match(TokenType.elseKeyword)) {
      if (_match(TokenType.ifKeyword)) {
        return IfStatement(condition, thenBranch, _ifStatement());
      }

      _consume(TokenType.leftBrace, 'Expected "{" before else branch.');

      final elseStatements = <Statement>[];

      while (!_check(TokenType.rightBrace) && !_isAtEnd()) {
        elseStatements.add(_statement());
      }

      _consume(TokenType.rightBrace, 'Expected "}" after else branch.');

      elseBranch = BlockStatement(elseStatements);
    }

    return IfStatement(condition, thenBranch, elseBranch);
  }

  Statement _loopBody() {
    _consume(TokenType.leftBrace, 'Expected "{" before loop body.');

    _loopDepth++;

    try {
      return BlockStatement(_blockBody());
    } finally {
      _loopDepth--;
    }
  }

  Statement _whileStatement() {
    _consume(TokenType.leftParen, 'Expected "(" after while.');

    final condition = _expression();

    _consume(TokenType.rightParen, 'Expected ")" after condition.');

    return WhileStatement(condition, _loopBody());
  }

  Token _synthetic(
    String name,
    Token origin, {
    TokenType type = TokenType.identifier,
  }) {
    return Token(
      type: type,
      lexeme: name,
      line: origin.line,
      column: origin.column,
      file: origin.file,
    );
  }

  Statement _forStatement() {
    final origin = _previous();

    _consume(TokenType.leftParen, 'Expected "(" after for.');

    Statement? initializer;

    if (_match(TokenType.let)) {
      final name = _consume(TokenType.identifier, 'Expected loop variable.');

      if (_match(TokenType.inKeyword)) {
        final iterable = _expression();

        _consume(TokenType.rightParen, 'Expected ")" after iterable.');

        final body = _loopBody();

        final id = _syntheticId++;

        final data = _synthetic('@iterable$id', origin);
        final index = _synthetic('@index$id', origin);

        final lengthName = _synthetic('length', origin);

        final less = _synthetic('<', origin, type: TokenType.less);

        final plus = _synthetic('+', origin, type: TokenType.plus);

        return BlockStatement([
          VariableDeclaration(data, iterable),

          ForStatement(
            VariableDeclaration(index, const LiteralExpression(0.0)),

            BinaryExpression(
              VariableExpression(index),
              less,
              CallExpression(VariableExpression(lengthName), origin, [
                VariableExpression(data),
              ]),
            ),

            AssignExpression(
              index,
              BinaryExpression(
                VariableExpression(index),
                plus,
                const LiteralExpression(1.0),
              ),
            ),

            BlockStatement([
              VariableDeclaration(
                name,
                IndexExpression(
                  VariableExpression(data),
                  VariableExpression(index),
                ),
              ),

              body,
            ]),
          ),
        ]);
      }

      _consume(TokenType.assign, 'Expected "=" after loop variable.');

      initializer = VariableDeclaration(name, _expression());

      _consume(TokenType.semicolon, 'Expected ";" after initializer.');
    } else if (!_match(TokenType.semicolon)) {
      initializer = _expressionStatement();
    }

    final condition = _check(TokenType.semicolon)
        ? const LiteralExpression(true)
        : _expression();

    _consume(TokenType.semicolon, 'Expected ";" after loop condition.');

    final increment = _check(TokenType.rightParen) ? null : _expression();

    _consume(TokenType.rightParen, 'Expected ")" after for clauses.');

    return ForStatement(initializer, condition, increment, _loopBody());
  }

  Statement _variableDeclaration() {
    final name = _consume(TokenType.identifier, 'Expected variable name.');

    _consume(TokenType.assign, 'Expected "=" after variable name.');

    final initializer = _expression();

    _consume(TokenType.semicolon, 'Expected ";" after variable declaration.');

    return VariableDeclaration(name, initializer);
  }

  Statement _printStatement() {
    final expression = _expression();

    _consume(TokenType.semicolon, 'Expected ";" after value.');

    return PrintStatement(expression);
  }

  Statement _expressionStatement() {
    final expression = _expression();

    _consume(TokenType.semicolon, 'Expected ";" after expression.');

    return ExpressionStatement(expression);
  }

  Expression _expression() {
    return _assignment();
  }

  Expression _assignment() {
    final expression = _conditional();

    const operators = {
      TokenType.plusAssign: TokenType.plus,
      TokenType.minusAssign: TokenType.minus,
      TokenType.multiplyAssign: TokenType.multiply,
      TokenType.divideAssign: TokenType.divide,
      TokenType.moduloAssign: TokenType.modulo,
    };

    if (_check(TokenType.assign) || operators.containsKey(_peek().type)) {
      final operator = _advance();
      final value = _assignment();

      if (expression is VariableExpression) {
        final binaryType = operators[operator.type];

        if (binaryType == null) {
          return AssignExpression(expression.name, value);
        }

        return AssignExpression(
          expression.name,
          BinaryExpression(
            expression,
            Token(
              type: binaryType,
              lexeme: operator.lexeme,
              line: operator.line,
              column: operator.column,
              file: operator.file,
            ),
            value,
          ),
        );
      }

      if (expression is IndexExpression && operator.type == TokenType.assign) {
        return IndexAssignExpression(
          expression.target,
          expression.index,
          value,
        );
      }

      throw _error(operator, 'Invalid assignment target.');
    }

    return expression;
  }

  Expression _conditional() {
    final condition = _or();

    if (!_match(TokenType.question)) {
      return condition;
    }

    final whenTrue = _assignment();

    _consume(TokenType.colon, 'Expected ":" in conditional expression.');

    return ConditionalExpression(condition, whenTrue, _assignment());
  }

  Expression _or() {
    var expression = _and();

    while (_match(TokenType.or)) {
      final operator = _previous();
      final right = _and();

      expression = BinaryExpression(expression, operator, right);
    }

    return expression;
  }

  Expression _and() {
    var expression = _equality();

    while (_match(TokenType.and)) {
      final operator = _previous();
      final right = _equality();

      expression = BinaryExpression(expression, operator, right);
    }

    return expression;
  }

  Expression _equality() {
    var expression = _comparison();

    while (_match(TokenType.equal, TokenType.notEqual)) {
      final operator = _previous();
      final right = _comparison();

      expression = BinaryExpression(expression, operator, right);
    }

    return expression;
  }

  Expression _comparison() {
    var expression = _term();

    while (_match(
      TokenType.greater,
      TokenType.greaterEqual,
      TokenType.less,
      TokenType.lessEqual,
    )) {
      final operator = _previous();
      final right = _term();

      expression = BinaryExpression(expression, operator, right);
    }

    return expression;
  }

  Expression _term() {
    var expression = _factor();

    while (_match(TokenType.plus, TokenType.minus)) {
      final operator = _previous();
      final right = _factor();

      expression = BinaryExpression(expression, operator, right);
    }

    return expression;
  }

  Expression _factor() {
    var expression = _unary();

    while (_match(TokenType.multiply, TokenType.divide, TokenType.modulo)) {
      final operator = _previous();
      final right = _unary();

      expression = BinaryExpression(expression, operator, right);
    }

    return expression;
  }

  Expression _unary() {
    if (_match(TokenType.not, TokenType.minus, TokenType.plus)) {
      final operator = _previous();
      final right = _unary();

      return UnaryExpression(operator, right);
    }

    return _call();
  }

  Expression _call() {
    var expression = _primary();

    while (true) {
      if (_match(TokenType.leftParen)) {
        final arguments = <Expression>[];

        if (!_check(TokenType.rightParen)) {
          do {
            arguments.add(_expression());
          } while (_match(TokenType.comma));
        }

        final closingParen = _consume(
          TokenType.rightParen,
          'Expected ")" after arguments.',
        );

        expression = CallExpression(expression, closingParen, arguments);
      } else if (_match(TokenType.dot)) {
        final member = _consume(
          TokenType.identifier,
          'Expected member name after ".".',
        );

        expression = IndexExpression(
          expression,
          LiteralExpression(member.lexeme),
        );
      } else if (_match(TokenType.leftBracket)) {
        final index = _expression();

        _consume(TokenType.rightBracket, 'Expected "]" after index.');

        expression = IndexExpression(expression, index);
      } else {
        break;
      }
    }

    if (_match(TokenType.increment, TokenType.decrement)) {
      final operator = _previous();

      if (expression is! VariableExpression) {
        throw _error(operator, 'Invalid increment target.');
      }

      return PostfixExpression(expression.name, operator);
    }

    return expression;
  }

  Expression _primary() {
    if (_match(TokenType.leftBracket)) {
      final elements = <Expression>[];

      if (!_check(TokenType.rightBracket)) {
        do {
          elements.add(_expression());
        } while (_match(TokenType.comma));
      }

      _consume(TokenType.rightBracket, 'Expected "]" after list elements.');

      return ListExpression(elements);
    }

    if (_match(TokenType.leftBrace)) {
      final keys = <Expression>[];
      final values = <Expression>[];

      if (!_check(TokenType.rightBrace)) {
        do {
          keys.add(_expression());

          _consume(TokenType.colon, 'Expected ":" after dictionary key.');

          values.add(_expression());
        } while (_match(TokenType.comma));
      }

      _consume(TokenType.rightBrace, 'Expected "}" after dictionary entries.');

      return MapExpression(keys, values);
    }

    if (_match(TokenType.nullKeyword)) {
      return const LiteralExpression(null);
    }

    if (_match(TokenType.number)) {
      return LiteralExpression(_previous().literal);
    }

    if (_match(TokenType.trueKeyword)) {
      return const LiteralExpression(true);
    }

    if (_match(TokenType.falseKeyword)) {
      return const LiteralExpression(false);
    }

    if (_match(TokenType.string)) {
      return LiteralExpression(_previous().literal);
    }

    if (_match(TokenType.identifier)) {
      return VariableExpression(_previous());
    }

    // Keep the remaining code unchanged.

    if (_match(TokenType.leftParen)) {
      final expression = _expression();

      _consume(TokenType.rightParen, 'Expected ")" after expression.');

      return GroupingExpression(expression);
    }

    throw _error(_peek(), 'Expected expression.');
  }

  bool _match(
    TokenType first, [
    TokenType? second,
    TokenType? third,
    TokenType? fourth,
  ]) {
    if (_check(first)) {
      _advance();
      return true;
    }

    if (second != null && _check(second)) {
      _advance();
      return true;
    }

    if (third != null && _check(third)) {
      _advance();
      return true;
    }

    if (fourth != null && _check(fourth)) {
      _advance();
      return true;
    }

    return false;
  }

  Token _consume(TokenType type, String message) {
    if (_check(type)) {
      return _advance();
    }

    final previous = _current == 0 ? null : _previous();
    // Insert immediately after the completed expression, before whitespace
    // and comments. Multiline tokens have no single-line end coordinate.
    final hasStatementBoundary = switch (_peek().type) {
      TokenType.rightBrace ||
      TokenType.eof ||
      TokenType.let ||
      TokenType.constKeyword ||
      TokenType.fnKeyword ||
      TokenType.print ||
      TokenType.returnKeyword ||
      TokenType.ifKeyword ||
      TokenType.whileKeyword ||
      TokenType.forKeyword ||
      TokenType.breakKeyword ||
      TokenType.continueKeyword ||
      TokenType.importKeyword ||
      TokenType.exportKeyword => true,
      _ => false,
    };
    final fix =
        type == TokenType.semicolon &&
        hasStatementBoundary &&
        previous != null &&
        !previous.lexeme.contains('\n');
    throw _error(
      _peek(),
      message,
      insertionLine: fix ? previous.line : null,
      insertionColumn: fix ? previous.column + previous.lexeme.length : null,
    );
  }

  bool _check(TokenType type) {
    if (_isAtEnd()) {
      return type == TokenType.eof;
    }

    return _peek().type == type;
  }

  Token _advance() {
    if (!_isAtEnd()) {
      _current++;
    }

    return _previous();
  }

  bool _isAtEnd() {
    return _peek().type == TokenType.eof;
  }

  Token _peek() {
    return tokens[_current];
  }

  Token _previous() {
    return tokens[_current - 1];
  }

  FlexxDiagnostic _error(
    Token token,
    String message, {
    int? insertionLine,
    int? insertionColumn,
  }) {
    return FlexxDiagnostic(
      code: 'FLX2001',
      stage: DiagnosticStage.parser,
      description: message,
      line: token.line,
      column: token.column,
      length: token.lexeme.isEmpty ? 1 : token.lexeme.length,
      file: filename,
      insertionLine: insertionLine,
      insertionColumn: insertionColumn,
      insertionText: insertionLine == null ? null : ';',
    );
  }
}
