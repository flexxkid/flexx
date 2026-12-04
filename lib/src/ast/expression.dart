import '../token/token.dart';

abstract class Expression {
  const Expression();
}

class LiteralExpression extends Expression {
  final Object? value;

  const LiteralExpression(this.value);
}

class VariableExpression extends Expression {
  final Token name;

  const VariableExpression(this.name);
}

class BinaryExpression extends Expression {
  final Expression left;
  final Token operator;
  final Expression right;

  const BinaryExpression(this.left, this.operator, this.right);
}

class UnaryExpression extends Expression {
  final Token operator;
  final Expression right;

  const UnaryExpression(this.operator, this.right);
}

class GroupingExpression extends Expression {
  final Expression expression;

  const GroupingExpression(this.expression);
}

class AssignExpression extends Expression {
  final Token name;
  final Expression value;

  const AssignExpression(this.name, this.value);
}

class CallExpression extends Expression {
  final Expression callee;
  final Token closingParen;
  final List<Expression> arguments;

  const CallExpression(this.callee, this.closingParen, this.arguments);
}
