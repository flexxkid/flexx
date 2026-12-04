enum TokenType {
  // Language keywords
  flexx,
  print,
  let,
  ifKeyword,
  elseKeyword,
  whileKeyword,
  fnKeyword,
  returnKeyword,
  constKeyword,
  nullKeyword,
  importKeyword,
  exportKeyword,
  asKeyword,
  forKeyword,
  inKeyword,
  breakKeyword,
  continueKeyword,
  // Literals
  identifier,
  number,
  string,
  trueKeyword,
  falseKeyword,
  // Arithmetic operators
  plus,
  minus,
  multiply,
  divide,
  modulo,
  // Comparison operators
  equal,
  notEqual,
  greater,
  greaterEqual,
  less,
  lessEqual,

  // Logical operators
  not,
  and,
  or,

  // Assignment
  assign,
  plusAssign,
  minusAssign,
  multiplyAssign,
  divideAssign,
  moduloAssign,
  increment,
  decrement,
  question,

  // Delimiters
  semicolon,
  comma,
  colon,
  dot,

  leftParen,
  rightParen,

  leftBrace,
  rightBrace,

  leftBracket,
  rightBracket,

  // Special
  eof,
}
