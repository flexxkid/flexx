import 'dart:convert';

import 'package:flexx/flexx.dart';
import 'package:test/test.dart';

void main() {
  late DebugController debugger;

  SourceLocation location(int line) {
    return SourceLocation(file: 'main.flexx', line: line);
  }

  bool instruction(int line, [int depth = 0]) {
    return debugger.beforeInstruction(
      location: location(line),
      callDepth: depth,
    );
  }

  setUp(() {
    debugger = DebugController();
  });

  group('Debugger lifecycle', () {
    test('starts in idle state', () {
      expect(debugger.state, DebugState.idle);
    });

    test('starts debugging session', () {
      debugger.start();

      expect(debugger.state, DebugState.running);
    });

    test('pauses at program entry', () {
      debugger.start(pauseOnEntry: true);

      expect(instruction(1), isTrue);
      expect(debugger.state, DebugState.paused);
      expect(debugger.reason, DebugPauseReason.entry);
    });

    test('completes normally', () {
      debugger.start();
      debugger.complete();

      expect(debugger.state, DebugState.completed);
    });

    test('supports manual pause', () {
      debugger.start();
      debugger.requestPause();

      expect(instruction(1), isTrue);
      expect(debugger.reason, DebugPauseReason.manual);
    });

    test('supports stopping execution', () {
      debugger.start();
      debugger.requestStop();

      expect(debugger.stopRequested, isTrue);
      expect(debugger.state, DebugState.stopped);
    });

    test('reports execution failure', () {
      debugger.start();
      debugger.fail();

      expect(debugger.state, DebugState.failed);
      expect(debugger.reason, DebugPauseReason.exception);
    });

    test('rejects resuming inactive session', () {
      expect(debugger.resume, throwsStateError);
    });
  });

  group('Breakpoints', () {
    test('pauses at matching source line', () {
      debugger.addBreakpoint(
        const DebugBreakpoint(file: 'main.flexx', line: 5),
      );

      debugger.start();

      expect(instruction(4), isFalse);
      expect(instruction(5), isTrue);
      expect(debugger.reason, DebugPauseReason.breakpoint);
    });

    test('continues without immediately pausing again', () {
      debugger.addBreakpoint(
        const DebugBreakpoint(file: 'main.flexx', line: 5),
      );

      debugger.start();

      expect(instruction(5), isTrue);

      debugger.resume();

      expect(instruction(5), isFalse);
      expect(instruction(6), isFalse);
      expect(instruction(5), isTrue);
    });

    test('ignores disabled breakpoints', () {
      debugger.addBreakpoint(
        const DebugBreakpoint(file: 'main.flexx', line: 5, enabled: false),
      );

      debugger.start();

      expect(instruction(5), isFalse);
    });

    test('removes breakpoints', () {
      debugger.addBreakpoint(
        const DebugBreakpoint(file: 'main.flexx', line: 5),
      );

      debugger.removeBreakpoint('main.flexx', 5);

      expect(debugger.breakpoints, isEmpty);
    });

    test('rejects invalid breakpoint lines', () {
      expect(
        () => debugger.addBreakpoint(
          const DebugBreakpoint(file: 'main.flexx', line: 0),
        ),
        throwsArgumentError,
      );
    });
  });

  group('Execution stepping', () {
    test('step into pauses at next source line', () {
      debugger.start(pauseOnEntry: true);

      expect(instruction(1), isTrue);

      debugger.stepInto();

      expect(instruction(1), isFalse);
      expect(instruction(2), isTrue);
      expect(debugger.reason, DebugPauseReason.step);
    });

    test('step into enters function calls', () {
      debugger.start(pauseOnEntry: true);

      expect(instruction(1, 0), isTrue);

      debugger.stepInto();

      expect(instruction(10, 1), isTrue);
    });

    test('step over skips nested function execution', () {
      debugger.start(pauseOnEntry: true);

      expect(instruction(1, 0), isTrue);

      debugger.stepOver();

      expect(instruction(10, 1), isFalse);
      expect(instruction(11, 1), isFalse);
      expect(instruction(2, 0), isTrue);
    });

    test('step out returns to calling function', () {
      debugger.start(pauseOnEntry: true);

      expect(instruction(10, 1), isTrue);

      debugger.stepOut();

      expect(instruction(11, 1), isFalse);
      expect(instruction(20, 2), isFalse);
      expect(instruction(2, 0), isTrue);
    });
  });

  group('Debugger protocol', () {
    test('accepts breakpoint command', () {
      final protocol = DebugProtocol(debugger);

      final response = protocol.handle(
        jsonEncode({
          'command': 'setBreakpoint',
          'file': 'main.flexx',
          'line': 5,
        }),
      );

      expect(response['success'], isTrue);
      expect(debugger.breakpoints.length, 1);
    });

    test('rejects malformed JSON', () {
      final protocol = DebugProtocol(debugger);

      final response = protocol.handle('invalid');

      expect(response['success'], isFalse);
    });

    test('rejects unknown commands', () {
      final protocol = DebugProtocol(debugger);

      final response = protocol.handle('{"command":"unknown"}');

      expect(response['success'], isFalse);
    });

    test('returns debugger state', () {
      final protocol = DebugProtocol(debugger);

      debugger.start();

      final response = protocol.handle('{"command":"status"}');

      expect(response['success'], isTrue);
      expect(response['state'], 'running');
    });
  });
}
