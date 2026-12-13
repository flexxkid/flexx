import '../diagnostics/diagnostic.dart';
import '../token/token.dart';
import '../token/token_type.dart';

class Lexer {
  final String source;

  int _current = 0;
  int _start = 0;

  int _line = 1;
  int _column = 1;

  int _startLine = 1;
  int _startColumn = 1;

  final List<Token> _tokens = [];

  final String? filename;

  Lexer(this.source, {this.filename});

  final keywords = {
    'Flexx': TokenType.flexx,
    'print': TokenType.print,
    'let': TokenType.let,
    'fn': TokenType.fnKeyword,
    'return': TokenType.returnKeyword,
    'const': TokenType.constKeyword,
    'null': TokenType.nullKeyword,
    'import': TokenType.importKeyword,
    'export': TokenType.exportKeyword,
    'as': TokenType.asKeyword,
    'if': TokenType.ifKeyword,
    'else': TokenType.elseKeyword,
    'while': TokenType.whileKeyword,
    'for': TokenType.forKeyword,
    'in': TokenType.inKeyword,
    'break': TokenType.breakKeyword,
    'continue': TokenType.continueKeyword,
    'true': TokenType.trueKeyword,
    'false': TokenType.falseKeyword,
  };

  List<Token> scanTokens() {
    _current = 0;
    _start = 0;
    _line = 1;
    _column = 1;
    _tokens.clear();

    while (!_isAtEnd()) {
      _start = _current;
      _startLine = _line;
      _startColumn = _column;

      _scanToken();
    }

    _tokens.add(
      Token(
        type: TokenType.eof,
        lexeme: '',
        line: _line,
        column: _column,
        file: filename,
      ),
    );

    return List<Token>.unmodifiable(_tokens);
  }

  void _scanToken() {
    final character = _advance();

    switch (character) {
      case '+':
        _addToken(
          _match('+')
              ? TokenType.increment
              : _match('=')
              ? TokenType.plusAssign
              : TokenType.plus,
        );
        break;

      case '-':
        _addToken(
          _match('-')
              ? TokenType.decrement
              : _match('=')
              ? TokenType.minusAssign
              : TokenType.minus,
        );
        break;

      case '*':
        _addToken(_match('=') ? TokenType.multiplyAssign : TokenType.multiply);
        break;

      case '/':
        if (_match('/')) {
          _lineComment();
        } else if (_match('*')) {
          _blockComment();
        } else {
          _addToken(_match('=') ? TokenType.divideAssign : TokenType.divide);
        }
        break;

      case '%':
        _addToken(_match('=') ? TokenType.moduloAssign : TokenType.modulo);
        break;

      case '=':
        _addToken(_match('=') ? TokenType.equal : TokenType.assign);
        break;

      case '!':
        _addToken(_match('=') ? TokenType.notEqual : TokenType.not);
        break;

      case '>':
        _addToken(_match('=') ? TokenType.greaterEqual : TokenType.greater);
        break;

      case '<':
        _addToken(_match('=') ? TokenType.lessEqual : TokenType.less);
        break;

      case '&':
        if (_match('&')) {
          _addToken(TokenType.and);
        } else {
          _error('Expected "&" after "&".');
        }
        break;

      case '|':
        if (_match('|')) {
          _addToken(TokenType.or);
        } else {
          _error('Expected "|" after "|".');
        }
        break;

      case ';':
        _addToken(TokenType.semicolon);
        break;

      case '?':
        _addToken(TokenType.question);
        break;

      case ':':
        _addToken(TokenType.colon);
        break;

      case ',':
        _addToken(TokenType.comma);
        break;

      case '.':
        _addToken(TokenType.dot);
        break;

      case '(':
        _addToken(TokenType.leftParen);
        break;

      case ')':
        _addToken(TokenType.rightParen);
        break;

      case '{':
        _addToken(TokenType.leftBrace);
        break;

      case '}':
        _addToken(TokenType.rightBrace);
        break;

      case '[':
        _addToken(TokenType.leftBracket);
        break;

      case ']':
        _addToken(TokenType.rightBracket);
        break;

      case ' ':
      case '\r':
      case '\t':
      case '\n':
        break;

      case '"':
        _string();
        break;

      default:
        if (_isDigit(character)) {
          _number();
        } else if (_isAlpha(character)) {
          _identifier();
        } else {
          _error('Unexpected character "$character".');
        }
    }
  }

  void _lineComment() {
    while (!_isAtEnd() && _peek() != '\n') {
      _advance();
    }
  }

  void _blockComment() {
    while (!_isAtEnd()) {
      if (_peek() == '*' && _peekNext() == '/') {
        _advance();
        _advance();
        return;
      }

      _advance();
    }

    _error('Unterminated block comment.', code: 'FLX1002');
  }

  void _string() {
    final value = StringBuffer();

    while (!_isAtEnd() && _peek() != '"') {
      final character = _advance();

      if (character != '\\') {
        value.write(character);
        continue;
      }

      if (_isAtEnd()) {
        _error('Unterminated string.', code: 'FLX1003');
      }

      final escaped = _advance();

      switch (escaped) {
        case 'n':
          value.write('\n');
          break;
        case 't':
          value.write('\t');
          break;
        case 'r':
          value.write('\r');
          break;
        case '"':
          value.write('"');
          break;
        case '\\':
          value.write('\\');
          break;
        default:
          _error('Invalid escape sequence: \\$escaped', code: 'FLX1004');
      }
    }

    if (_isAtEnd()) {
      _error('Unterminated string.', code: 'FLX1003');
    }

    _advance();

    _addToken(TokenType.string, value.toString());
  }

  void _number() {
    while (_isDigit(_peek())) {
      _advance();
    }

    if (_peek() == '.' && _isDigit(_peekNext())) {
      _advance();

      while (_isDigit(_peek())) {
        _advance();
      }
    }

    final text = source.substring(_start, _current);

    _addToken(TokenType.number, double.parse(text));
  }

  void _identifier() {
    while (_isAlphaNumeric(_peek())) {
      _advance();
    }

    final text = source.substring(_start, _current);

    _addToken(keywords[text] ?? TokenType.identifier);
  }

  String _advance() {
    final character = source[_current++];

    if (character == '\n') {
      _line++;
      _column = 1;
    } else {
      _column++;
    }

    return character;
  }

  bool _match(String expected) {
    if (_isAtEnd() || source[_current] != expected) {
      return false;
    }

    _advance();

    return true;
  }

  String _peek() {
    return _isAtEnd() ? '\u0000' : source[_current];
  }

  String _peekNext() {
    if (_current + 1 >= source.length) {
      return '\u0000';
    }

    return source[_current + 1];
  }

  bool _isAtEnd() => _current >= source.length;

  bool _isDigit(String character) {
    final code = character.codeUnitAt(0);

    return code >= 48 && code <= 57;
  }

  bool _isAlpha(String character) {
    final code = character.codeUnitAt(0);

    return (code >= 65 && code <= 90) ||
        (code >= 97 && code <= 122) ||
        character == '_';
  }

  bool _isAlphaNumeric(String character) {
    return _isAlpha(character) || _isDigit(character);
  }

  void _addToken(TokenType type, [Object? literal]) {
    _tokens.add(
      Token(
        type: type,
        lexeme: source.substring(_start, _current),
        literal: literal,
        file: filename,
        line: _startLine,
        column: _startColumn,
      ),
    );
  }

  Never _error(String message, {String code = 'FLX1001'}) {
    throw FlexxDiagnostic(
      code: code,
      stage: DiagnosticStage.lexer,
      description:
          'Lexer error at line $_startLine, column $_startColumn: $message',
      line: _startLine,
      column: _startColumn,
      file: filename,
    );
  }
}
