import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const engine = FlexxEngine();
  const optimizer = BytecodeOptimizer();

  List<Object?> execute(Bytecode bytecode) {
    final output = <Object?>[];

    VirtualMachine(onPrint: output.add).run(bytecode);

    return output;
  }

  test('folds chained constant expressions', () {
    final code = engine.compile('Flexx { print 10 + 20 + 30 + 40; }');

    final result = optimizer.optimize(code);

    expect(result.report.foldedExpressions, 3);
    expect(result.report.instructionsSaved, 6);
    expect(execute(result.bytecode), [100.0]);
  });

  test('multiple passes improve single-pass optimization', () {
    final code = engine.compile('Flexx { print 1 + 2 + 3 + 4 + 5; }');

    final single = optimizer.optimize(code, maxPasses: 1);

    final multiple = optimizer.optimize(code, maxPasses: 8);

    expect(
      multiple.report.optimizedInstructions,
      lessThan(single.report.optimizedInstructions),
    );

    expect(execute(multiple.bytecode), execute(single.bytecode));
  });

  test('respects maximum pass limit', () {
    final code = engine.compile('Flexx { print 1 + 2 + 3 + 4; }');

    final result = optimizer.optimize(code, maxPasses: 1);

    expect(result.report.passes, 1);
  });

  test('rejects invalid pass limits', () {
    final code = engine.compile('Flexx { print 1; }');

    expect(() => optimizer.optimize(code, maxPasses: 0), throwsArgumentError);

    expect(() => optimizer.optimize(code, maxPasses: 65), throwsArgumentError);
  });

  test('terminates when optimization reaches stability', () {
    final code = engine.compile('Flexx { print 10; }');

    final result = optimizer.optimize(code);

    expect(result.report.passes, 1);
    expect(execute(result.bytecode), [10.0]);
  });

  test('optimizes nested constant expressions', () {
    final code = engine.compile('Flexx { print (10 + 20) * (30 + 40); }');

    final result = optimizer.optimize(code);

    expect(execute(result.bytecode), [2100.0]);

    expect(result.report.foldedExpressions, 3);
  });

  test('preserves nested function behaviour', () {
    final code = engine.compile('''
Flexx {
  fn calculate() {
    return 10 + 20 + 30;
  }

  print calculate();
}
''');

    final result = optimizer.optimize(code);

    expect(execute(result.bytecode), execute(code));

    expect(result.report.foldedExpressions, 2);
  });

  test('preserves loop behaviour after repeated passes', () {
    final code = engine.compile('''
Flexx {
  let x = 0;

  while (x < 5) {
    print 10 + 20 + 30;
    x++;
  }
}
''');

    final result = optimizer.optimize(code);

    expect(execute(result.bytecode), execute(code));
  });

  test('reoptimizing stable bytecode produces no further reductions', () {
    final original = engine.compile('Flexx { print 10 + 20 + 30; }');

    final first = optimizer.optimize(original);

    final second = optimizer.optimize(first.bytecode);

    expect(second.report.instructionsSaved, 0);
    expect(second.report.foldedExpressions, 0);

    expect(execute(second.bytecode), execute(first.bytecode));
  });

  test('preserves source locations across optimization passes', () {
    final result = optimizer.optimize(
      engine.compile('''
Flexx {
  print 10 + 20 + 30;
  print 40 + 50 + 60;
}
'''),
    );

    final lines = result.bytecode.sourceLocations.values
        .map((location) => location.line)
        .toSet();

    expect(lines, containsAll([2, 3]));
  });
}
