import '../compiler/compiler.dart';
import '../ast/statement.dart';
import '../lexer/lexer.dart';
import '../parser/parser.dart';
import '../runtime/environment.dart';
import '../runtime/builtins.dart';
import '../vm/virtual_machine.dart';

class ReplSession {
  late Environment _environment;

  final void Function(Object?) onPrint;
  final InputReader? onInput;

  ReplSession({required this.onPrint, this.onInput}) {
    reset();
  }

  void reset() {
    _environment = Environment();
  }

  static final _program = RegExp(r'^Flexx\b');

  static bool isProgram(String source) => _program.hasMatch(source);

  void execute(String source) {
    final trimmed = source.trim();

    if (trimmed.isEmpty) return;

    final programSource = isProgram(trimmed) ? trimmed : 'Flexx {\n$trimmed\n}';

    final tokens = Lexer(programSource).scanTokens();

    final program = Parser(tokens).parse();

    if (program.statements.any(
      (statement) =>
          statement is ImportStatement || statement is ExportStatement,
    )) {
      throw const FormatException(
        'Imports and exports require a saved Flexx program.',
      );
    }
    final bytecode = Compiler().compile(program);

    final machine = VirtualMachine(
      environment: _environment,
      onPrint: onPrint,
      onInput: onInput,
    );

    machine.run(bytecode);
  }
}
