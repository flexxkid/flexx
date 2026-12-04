import '../compiler/compiler.dart';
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

  void execute(String source) {
    final trimmed = source.trim();

    if (trimmed.isEmpty) return;

    final programSource = trimmed.startsWith('Flexx')
        ? trimmed
        : 'Flexx {\n$trimmed\n}';

    final tokens = Lexer(programSource).scanTokens();

    final program = Parser(tokens).parse();

    final bytecode = Compiler().compile(program);

    final machine = VirtualMachine(
      environment: _environment,
      onPrint: onPrint,
      onInput: onInput,
    );

    machine.run(bytecode);
  }
}
