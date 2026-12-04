import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const engine = FlexxEngine();

  const program = '''Flexx {
  let x = 10;
  fn twice(n) {
    return n * 2;
  }
  let y = twice(x);
  print y;
}''';

  Bytecode compile() => engine.compile(program, strict: true);

  test('compiler generates source mapping', () {
    final code = compile();

    expect(code.locationAt(0)?.line, 2);
  });

  test('function bytecode has source mapping', () {
    final code = compile();

    final function = code.constants.whereType<FunctionPrototype>().single;

    expect(function.bytecode.locationAt(0)?.line, 4);
  });

  test('artifact preserves source mapping', () {
    final code = engine.load(engine.build(program, strict: true));

    expect(code.locationAt(0)?.line, 2);
  });

  test('debugger pauses before execution', () async {
    final controller = DebugController();
    final output = <Object?>[];

    await VirtualMachine(onPrint: output.add).debugRun(
      compile(),
      controller: controller,
      onPause: (snapshot) async {
        expect(snapshot.location?.line, 2);
        expect(output, isEmpty);

        controller.resume();
      },
    );

    expect(output, [20.0]);
    expect(controller.state, DebugState.completed);
  });

  test('breakpoint exposes function parameters', () async {
    final code = compile();

    final controller = DebugController()
      ..addBreakpoint(DebugBreakpoint(file: code.locationAt(0)!.file, line: 4));

    var pauses = 0;

    await VirtualMachine(onPrint: (_) {}).debugRun(
      code,
      controller: controller,
      pauseOnEntry: false,
      onPause: (snapshot) async {
        pauses++;

        expect(snapshot.callStack.first.function, 'twice');

        expect(snapshot.callStack.first.variables['n'], '10.0');

        expect(snapshot.callStack.last.function, '<main>');

        controller.resume();
      },
    );

    expect(pauses, 1);
  });

  test('debugger stops before executing program', () async {
    final controller = DebugController();
    final output = <Object?>[];

    await VirtualMachine(onPrint: output.add).debugRun(
      compile(),
      controller: controller,
      onPause: (_) async {
        controller.requestStop();
      },
    );

    expect(output, isEmpty);
    expect(controller.state, DebugState.stopped);
  });

  test('debugger can stop infinite loops', () async {
    final controller = DebugController();

    final execution = VirtualMachine().debugRun(
      engine.compile('Flexx { while (true) {} }'),
      controller: controller,
      pauseOnEntry: false,
      onPause: (_) async {
        controller.resume();
      },
    );

    controller.requestStop();

    await execution.timeout(const Duration(seconds: 2));

    expect(controller.state, DebugState.stopped);
  });

  test('step over skips nested function execution', () async {
    final code = compile();

    final controller = DebugController()
      ..addBreakpoint(DebugBreakpoint(file: code.locationAt(0)!.file, line: 6));

    final lines = <int>[];

    await VirtualMachine(onPrint: (_) {}).debugRun(
      code,
      controller: controller,
      pauseOnEntry: false,
      onPause: (snapshot) async {
        lines.add(snapshot.location!.line);

        if (lines.length == 1) {
          controller.stepOver();
        } else {
          controller.resume();
        }
      },
    );

    expect(lines, [6, 7]);
  });
}
