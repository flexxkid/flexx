import 'dart:io';

import '../ast/expression.dart';
import '../ast/statement.dart';
import '../diagnostics/diagnostic.dart';
import '../lexer/lexer.dart';
import '../parser/parser.dart';
import '../token/token.dart';
import '../token/token_type.dart';

class ModuleResolver {
  final Set<String> _active = {};
  final Map<String, Token> _loaded = {};
  final List<Statement> _initializers = [];

  int _nextId = 0;

  Program resolve(Program program, {required String filename}) {
    _active.clear();
    _loaded.clear();
    _initializers.clear();
    _nextId = 0;

    final entry = File(filename).absolute.path;

    _active.add(entry);

    try {
      final statements = _resolveStatements(
        program.statements,
        entry,
        allowExports: false,
      );

      return Program([..._initializers, ...statements]);
    } finally {
      _active.clear();
    }
  }

  Never _error(Token token, String message) {
    throw FlexxDiagnostic(
      code: 'FLX5001',
      stage: DiagnosticStage.compiler,
      description: message,
      line: token.line,
      column: token.column,
      file: token.file,
      length: token.lexeme.length,
    );
  }

  Token _synthetic(String name, Token origin) {
    return Token(
      type: TokenType.identifier,
      lexeme: name,
      line: origin.line,
      column: origin.column,
      file: origin.file,
    );
  }

  List<Statement> _resolveStatements(
    List<Statement> statements,
    String filename, {
    required bool allowExports,
  }) {
    final result = <Statement>[];

    for (final statement in statements) {
      if (statement is ImportStatement) {
        final module = _load(statement.path, filename);

        final binding = ConstantDeclaration(
          statement.alias,
          VariableExpression(module),
        );
        if (statementLocations[statement] case final location?) {
          statementLocations[binding] = location;
        }
        result.add(binding);

        continue;
      }

      if (statement is ExportStatement) {
        if (!allowExports) {
          _error(
            statement.keyword,
            'Exports are only allowed in imported modules.',
          );
        }

        result.add(statement.declaration);
        continue;
      }

      result.add(statement);
    }

    return result;
  }

  Token _load(Token pathToken, String importer) {
    final path = pathToken.literal;

    if (path is! String || path.isEmpty) {
      _error(pathToken, 'Invalid module path.');
    }

    final uri = Uri.file(importer).resolve(path);

    if (uri.scheme != 'file') {
      _error(pathToken, 'Only local modules are supported.');
    }

    final file = File.fromUri(uri);

    if (!file.existsSync()) {
      _error(pathToken, 'Module not found: $path');
    }

    final canonical = file.resolveSymbolicLinksSync();

    if (_active.contains(canonical)) {
      _error(pathToken, 'Circular module dependency: $path');
    }

    final existing = _loaded[canonical];

    if (existing != null) {
      return existing;
    }

    _active.add(canonical);

    try {
      final source = file.readAsStringSync();

      final program = Parser(
        Lexer(source, filename: canonical).scanTokens(),
        filename: canonical,
      ).parse();

      final names = <Token>[];
      final uniqueNames = <String>{};

      for (final statement in program.statements) {
        if (statement is! ExportStatement) {
          continue;
        }

        final declaration = statement.declaration;

        final Token name;

        if (declaration is FunctionDeclaration) {
          name = declaration.name;
        } else if (declaration is VariableDeclaration) {
          name = declaration.name;
        } else if (declaration is ConstantDeclaration) {
          name = declaration.name;
        } else {
          _error(statement.keyword, 'Unsupported exported declaration.');
        }

        if (!uniqueNames.add(name.lexeme)) {
          _error(name, 'Duplicate module export.');
        }

        names.add(name);
      }

      final body = _resolveStatements(
        program.statements,
        canonical,
        allowExports: true,
      );

      final id = _nextId++;

      final factory = _synthetic('@module_factory$id', pathToken);

      final module = _synthetic('@module$id', pathToken);

      body.add(
        ReturnStatement(
          pathToken,
          ModuleNamespaceExpression(List.unmodifiable(names)),
        ),
      );

      _initializers.add(FunctionDeclaration(factory, [], body));

      _initializers.add(
        ConstantDeclaration(
          module,
          CallExpression(VariableExpression(factory), pathToken, []),
        ),
      );

      _loaded[canonical] = module;

      return module;
    } finally {
      _active.remove(canonical);
    }
  }
}
