import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  const engine = FlexxEngine();

  List<Object?> execute(String source) {
    final output = <Object?>[];

    final code = engine.compile(source, strict: true);

    VirtualMachine(onPrint: output.add).run(code);

    return output;
  }

  void reject(String source) {
    expect(
      () => engine.compile(source, strict: true),
      throwsA(isA<FormatException>()),
    );
  }

  group('Production audit: program structure', () {
    test('accepts an empty program', () {
      expect(execute('Flexx {}'), isEmpty);
    });

    test('accepts surrounding whitespace', () {
      expect(execute(' \n\t Flexx { print 10; } \n '), [10.0]);
    });

    test('rejects an empty source document', () {
      reject('');
    });

    test('rejects a missing program opening brace', () {
      reject('Flexx print 10; }');
    });

    test('rejects a missing program closing brace', () {
      reject('Flexx { print 10;');
    });

    test('rejects trailing invalid statements', () {
      reject('Flexx {} print 10;');
    });

    test('rejects unmatched closing braces', () {
      reject('Flexx {} }');
    });

    test('accepts comments surrounding the program', () {
      expect(
        execute('''
/* Program start */
Flexx {
  print 10;
}
// Program end
'''),
        [10.0],
      );
    });
  });

  group('Production audit: numeric expressions', () {
    test('accepts decimal literals', () {
      expect(execute('Flexx { print 12.5; }'), [12.5]);
    });

    test('accepts negative decimal values', () {
      expect(execute('Flexx { print -12.5; }'), [-12.5]);
    });

    test('handles multiplication precedence', () {
      expect(execute('Flexx { print 2 + 3 * 4; }'), [14.0]);
    });

    test('handles explicit grouping', () {
      expect(execute('Flexx { print (2 + 3) * 4; }'), [20.0]);
    });

    test('handles left associative subtraction', () {
      expect(execute('Flexx { print 20 - 5 - 3; }'), [12.0]);
    });

    test('handles left associative division', () {
      expect(execute('Flexx { print 100 / 5 / 2; }'), [10.0]);
    });

    test('handles nested unary expressions', () {
      expect(execute('Flexx { print -(-10); }'), [10.0]);
    });

    test('rejects malformed decimal literals', () {
      reject('Flexx { print 12.3.4; }');
    });

    test('rejects incomplete arithmetic expressions', () {
      reject('Flexx { print 10 +; }');
    });

    test('rejects unmatched parentheses', () {
      reject('Flexx { print (10 + 20; }');
    });
  });

  group('Production audit: strings and comments', () {
    test('accepts an empty string', () {
      expect(execute('Flexx { print ""; }'), ['']);
    });

    test('handles escaped quotation marks', () {
      expect(execute(r'Flexx { print "Hello \"Flexx\""; }'), ['Hello "Flexx"']);
    });

    test('handles escaped newline characters', () {
      expect(execute(r'Flexx { print "First\nSecond"; }'), ['First\nSecond']);
    });

    test('handles escaped backslashes', () {
      expect(execute(r'Flexx { print "a\\b"; }'), [r'a\b']);
    });

    test('preserves comment markers inside strings', () {
      expect(execute('Flexx { print "// not a comment"; }'), [
        '// not a comment',
      ]);
    });

    test('rejects unterminated string literals', () {
      reject('Flexx { print "Hello; }');
    });

    test('rejects unterminated block comments', () {
      reject('Flexx { /* unfinished');
    });

    test('preserves division after comments', () {
      expect(
        execute('''
Flexx {
  /* Division follows */
  print 100 / 5;
}
'''),
        [20.0],
      );
    });
  });

  group('Production audit: declarations and assignments', () {
    test('accepts identifiers containing numbers', () {
      expect(
        execute('''
Flexx {
  let value1 = 10;
  print value1;
}
'''),
        [10.0],
      );
    });

    test('accepts identifiers containing underscores', () {
      expect(
        execute('''
Flexx {
  let first_value = 20;
  print first_value;
}
'''),
        [20.0],
      );
    });

    test('rejects a missing declaration name', () {
      reject('Flexx { let = 10; }');
    });

    test('rejects a missing declaration initializer', () {
      reject('Flexx { let value = ; }');
    });

    test('rejects a reserved keyword as a variable name', () {
      reject('Flexx { let while = 10; }');
    });

    test('rejects missing statement terminators', () {
      reject('Flexx { let value = 10 print value; }');
    });

    test('handles compound assignment', () {
      expect(
        execute('''
Flexx {
  let value = 10;
  value += 5 * 2;
  print value;
}
'''),
        [20.0],
      );
    });
  });

  group('Production audit: functions', () {
    test('accepts a function without parameters', () {
      expect(
        execute('''
Flexx {
  fn value() {
    return 42;
  }

  print value();
}
'''),
        [42.0],
      );
    });

    test('accepts multiple function parameters', () {
      expect(
        execute('''
Flexx {
  fn add(a, b, c) {
    return a + b + c;
  }

  print add(10, 20, 30);
}
'''),
        [60.0],
      );
    });

    test('rejects missing function parameters', () {
      reject('''
Flexx {
  fn add(, b) {
    return b;
  }
}
''');
    });

    test('rejects missing function delimiters', () {
      reject('''
Flexx {
  fn value() {
    return 10;
}
''');
    });

    test('handles nested function calls', () {
      expect(
        execute('''
Flexx {
  fn twice(value) {
    return value * 2;
  }

  print twice(twice(5));
}
'''),
        [20.0],
      );
    });
  });

  group('Production audit: collections', () {
    test('accepts an empty list', () {
      expect(execute('Flexx { print length([]); }'), [0]);
    });

    test('accepts nested lists', () {
      expect(
        execute('''
Flexx {
  let values = [[10, 20], [30, 40]];
  print values[1][0];
}
'''),
        [30.0],
      );
    });

    test('accepts expressions inside indexes', () {
      expect(
        execute('''
Flexx {
  let values = [10, 20, 30];
  print values[1 + 1];
}
'''),
        [30.0],
      );
    });

    test('rejects malformed list expressions', () {
      reject('Flexx { let values = [10,,20]; }');
    });

    test('rejects unmatched list delimiters', () {
      reject('Flexx { let values = [10,20; }');
    });

    test('rejects an empty index expression', () {
      reject('Flexx { print [10,20][]; }');
    });
  });

  group('Production audit: control flow', () {
    test('handles nested conditional statements', () {
      expect(
        execute('''
Flexx {
  if (true) {
    if (false) {
      print 10;
    } else {
      print 20;
    }
  }
}
'''),
        [20.0],
      );
    });

    test('handles logical operator precedence', () {
      expect(
        execute('''
Flexx {
  print true || false && false;
}
'''),
        [true],
      );
    });

    test('handles ternary expressions', () {
      expect(
        execute('''
Flexx {
  print true ? 10 : 20;
}
'''),
        [10.0],
      );
    });

    test('rejects incomplete ternary expressions', () {
      reject('Flexx { print true ? 10; }');
    });

    test('rejects a missing conditional expression', () {
      reject('Flexx { if () {} }');
    });

    test('rejects a missing loop condition', () {
      reject('Flexx { while () {} }');
    });

    test('accepts nested loops', () {
      expect(
        execute('''
Flexx {
  let total = 0;

  for (let i = 0; i < 3; i++) {
    for (let j = 0; j < 2; j++) {
      total++;
    }
  }

  print total;
}
'''),
        [6.0],
      );
    });
  });
}
