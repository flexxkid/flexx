import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const engine = FlexxEngine();

  Bytecode compile(String source) {
    return engine.compile(source, strict: true);
  }

  test('debug execution preserves normal output', () async {
    final output = <Object?>[];

    final controller = DebugController();

    final machine = VirtualMachine(onPrint: output.add);

    await machine.debugRun(
      compile('Flexx { print 10 + 20; }'),
      controller: controller,
      pauseOnEntry: false,
      onPause: (_) async {
        throw StateError('Unexpected debugger pause.');
      },
    );

    expect(output, [30.0]);
    expect(controller.state, DebugState.completed);
  });

  test('reports runtime failure state', () async {
    final controller = DebugController();

    final machine = VirtualMachine(onPrint: (_) {});

    Object? failure;

    await expectLater(
      machine.debugRun(
        compile('Flexx { print true * 10; }'),
        controller: controller,
        pauseOnEntry: false,
        onPause: (_) async {},
        onFailure: (_, error) {
          failure = error;
        },
      ),
      throwsA(isA<Exception>()),
    );

    expect(controller.state, DebugState.failed);
    expect(failure, isNotNull);
  });

  test('machine recovers after debug execution failure', () async {
    final output = <Object?>[];

    final machine = VirtualMachine(onPrint: output.add);

    await expectLater(
      machine.debugRun(
        compile('Flexx { print true * 10; }'),
        controller: DebugController(),
        pauseOnEntry: false,
        onPause: (_) async {},
      ),
      throwsA(isA<Exception>()),
    );

    machine.run(compile('Flexx { print 42; }'));

    expect(output, [42.0]);
  });

  test('rejects overlapping VM execution', () async {
    final machine = VirtualMachine(onPrint: (_) {});

    final code = compile('Flexx { print 42; }');

    final controller = DebugController();

    await machine.debugRun(
      code,
      controller: controller,
      onPause: (_) async {
        expect(() => machine.run(code), throwsA(isA<StateError>()));

        controller.requestStop();
      },
    );

    expect(controller.state, DebugState.stopped);
  });

  test('stopping at entry prevents program output', () async {
    final output = <Object?>[];

    final controller = DebugController();

    await VirtualMachine(onPrint: output.add).debugRun(
      compile('Flexx { print 42; }'),
      controller: controller,
      onPause: (_) async {
        controller.requestStop();
      },
    );

    expect(output, isEmpty);
    expect(controller.state, DebugState.stopped);
  });

  test('supports normal execution after debugger stop', () async {
    final output = <Object?>[];

    final machine = VirtualMachine(onPrint: output.add);

    final code = compile('Flexx { print 42; }');

    final controller = DebugController();

    await machine.debugRun(
      code,
      controller: controller,
      onPause: (_) async {
        controller.requestStop();
      },
    );

    machine.run(code);

    expect(output, [42.0]);
  });

  test('debugger can interrupt an infinite loop', () async {
    final controller = DebugController();

    final machine = VirtualMachine(onPrint: (_) {});

    final code = compile('''
Flexx {
  while (true) {}
}
''');

    await Future.wait<void>([
      machine.debugRun(
        code,
        controller: controller,
        pauseOnEntry: false,
        onPause: (_) async {},
      ),
      Future<void>.delayed(
        const Duration(milliseconds: 10),
        controller.requestStop,
      ),
    ]).timeout(const Duration(seconds: 5));

    expect(controller.state, DebugState.stopped);
  });

  test('debug execution supports optimized bytecode', () async {
    final output = <Object?>[];

    final original = compile('Flexx { print 10 + 20 + 30; }');

    final optimized = const BytecodeOptimizer().optimize(original).bytecode;

    final controller = DebugController();

    await VirtualMachine(onPrint: output.add).debugRun(
      optimized,
      controller: controller,
      pauseOnEntry: false,
      onPause: (_) async {},
    );

    expect(output, [60.0]);
    expect(controller.state, DebugState.completed);
  });
}
