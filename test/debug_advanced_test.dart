import 'dart:io';

import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const engine = FlexxEngine();

  test('steps across same-line statements and out of a nested call', () async {
    final code = engine.compile(
      'Flexx { fn inner(x) { return x + 1; } '
      'fn outer(x) { let answer = inner(x); return answer; } print outer(4); }',
      strict: true,
    );
    final controller = DebugController();
    final pauses = <DebugSnapshot>[];
    final output = <Object?>[];
    await VirtualMachine(onPrint: output.add).debugRun(
      code,
      controller: controller,
      onPause: (snapshot) async {
        pauses.add(snapshot);
        if (pauses.length <= 4) {
          controller.stepInto();
        } else if (pauses.length == 5) {
          controller.stepOut();
        } else {
          controller.resume();
        }
      },
    );
    expect(
      pauses.take(3).map((pause) => pause.location!.column).toSet(),
      hasLength(3),
    );
    expect(pauses[4].callStack.map((frame) => frame.function), [
      'inner',
      'outer',
      '<main>',
    ]);
    expect(pauses[4].callStack.first.variables['x'], '4.0');
    expect(pauses[5].callStack.first.function, 'outer');
    expect(output, [5.0]);
  });

  test(
    'optimized module retains recursive frames and captured variables',
    () async {
      final workspace = await Directory.systemTemp.createTemp(
        'flexx-debug-module-',
      );
      addTearDown(() => workspace.delete(recursive: true));
      final module = await File('${workspace.path}/scoring.flexx')
          .writeAsString('''
Flexx {
  export fn make(seed) {
    fn score(n) {
      if (n < 1) { return seed; }
      return score(n - 1);
    }
    return score;
  }
}
''');
      final code = engine.load(
        engine.buildOptimized(
          '''
Flexx {
  import "scoring.flexx" as scoring;
  let score = scoring.make(42);
  print score(3);
}
''',
          filename: '${workspace.path}/main.flexx',
          strict: true,
        ),
      );
      final controller = DebugController()
        ..addBreakpoint(DebugBreakpoint(file: module.path, line: 4));
      final calls = <DebugSnapshot>[];
      final output = <Object?>[];
      await VirtualMachine(onPrint: output.add).debugRun(
        code,
        controller: controller,
        pauseOnEntry: false,
        onPause: (snapshot) async {
          calls.add(snapshot);
          controller.resume();
        },
      );
      final last = calls.last;
      expect(last.location?.file, module.path);
      final recursive = last.callStack.where(
        (frame) => frame.function == 'score',
      );
      expect(recursive.map((frame) => frame.variables['n']), [
        '0.0',
        '1.0',
        '2.0',
        '3.0',
      ]);
      expect(recursive.map((frame) => frame.variables['seed']).toSet(), {
        '42.0',
      });
      expect(output, [42.0]);
    },
  );

  test('caps deep inspection snapshots and previews cyclic values', () async {
    final code = engine.compile('''
Flexx {
  fn recurse(n, cycle) {
    if (n == 0) { return cycle; }
    return recurse(n - 1, cycle);
  }
  let cycle = [];
  append(cycle, cycle);
  recurse(90, cycle);
}
''');
    final controller = DebugController()
      ..addBreakpoint(DebugBreakpoint(file: code.locationAt(0)!.file, line: 3));
    DebugSnapshot? deep;
    await VirtualMachine(onPrint: (_) {}).debugRun(
      code,
      controller: controller,
      pauseOnEntry: false,
      onPause: (snapshot) async {
        if (snapshot.omittedFrames > 0) {
          deep = snapshot;
          controller.requestStop();
        } else {
          controller.resume();
        }
      },
    );
    expect(deep?.callStack, hasLength(64));
    expect(deep?.callStack.first.variables['cycle']?.length, lessThan(301));
  });
}
