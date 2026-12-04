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

class ListExpression extends Expression {
  final List<Expression> elements;

  const ListExpression(this.elements);
}

class MapExpression extends Expression {
  final List<Expression> keys;
  final List<Expression> values;

  const MapExpression(this.keys, this.values);
}

class IndexExpression extends Expression {
  final Expression target;
  final Expression index;

  const IndexExpression(this.target, this.index);
}

class IndexAssignExpression extends Expression {
  final Expression target;
  final Expression index;
  final Expression value;

  const IndexAssignExpression(this.target, this.index, this.value);
}

class ConditionalExpression extends Expression {
  final Expression condition;
  final Expression whenTrue;
  final Expression whenFalse;

  const ConditionalExpression(this.condition, this.whenTrue, this.whenFalse);
}

class PostfixExpression extends Expression {
  final Token name;
  final Token operator;

  const PostfixExpression(this.name, this.operator);
}
