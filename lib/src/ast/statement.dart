import 'expression.dart';
import '../token/token.dart';
import '../debugger/debug_models.dart';

final statementLocations = Expando<SourceLocation>('Flexx statement locations');

class Program {
  final List<Statement> statements;

  const Program(this.statements);
}

abstract class Statement {
  const Statement();
}

class ExpressionStatement extends Statement {
  final Expression expression;

  const ExpressionStatement(this.expression);
}

class PrintStatement extends Statement {
  final Expression expression;

  const PrintStatement(this.expression);
}

class VariableDeclaration extends Statement {
  final Token name;
  final Expression initializer;

  const VariableDeclaration(this.name, this.initializer);
}

class IfStatement extends Statement {
  final Expression condition;
  final Statement thenBranch;
  final Statement? elseBranch;

  const IfStatement(this.condition, this.thenBranch, this.elseBranch);
}

class BlockStatement extends Statement {
  final List<Statement> statements;

  const BlockStatement(this.statements);
}

class WhileStatement extends Statement {
  final Expression condition;
  final Statement body;

  const WhileStatement(this.condition, this.body);
}

class FunctionDeclaration extends Statement {
  final Token name;
  final List<Token> parameters;
  final List<Statement> body;

  const FunctionDeclaration(this.name, this.parameters, this.body);
}

class ReturnStatement extends Statement {
  final Token keyword;
  final Expression? value;

  const ReturnStatement(this.keyword, this.value);
}

class ConstantDeclaration extends Statement {
  final Token name;
  final Expression initializer;

  const ConstantDeclaration(this.name, this.initializer);
}

class ForStatement extends Statement {
  final Statement? initializer;
  final Expression condition;
  final Expression? increment;
  final Statement body;

  const ForStatement(
    this.initializer,
    this.condition,
    this.increment,
    this.body,
  );
}

class BreakStatement extends Statement {
  final Token keyword;

  const BreakStatement(this.keyword);
}

class ContinueStatement extends Statement {
  final Token keyword;

  const ContinueStatement(this.keyword);
}

class ImportStatement extends Statement {
  final Token path;
  final Token alias;

  const ImportStatement(this.path, this.alias);
}

class ExportStatement extends Statement {
  final Token keyword;
  final Statement declaration;

  const ExportStatement(this.keyword, this.declaration);
}
