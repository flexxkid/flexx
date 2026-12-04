import 'package:flexx_studio/core/services/debugger_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late StudioDebugger debugger;

  setUp(() {
    debugger = StudioDebugger();
  });

  tearDown(() {
    debugger.dispose();
  });

  test('initial debugger state is idle', () {
    expect(debugger.state, 'idle');
    expect(debugger.active, isFalse);
  });

  test('processes initialization events', () {
    debugger.handleEvent('{"event":"ready","protocolVersion":1}');

    expect(debugger.state, 'running');
  });

  test('processes paused execution snapshots', () {
    debugger.handleEvent(
      '{"event":"paused","state":"paused",'
      '"location":{"file":"main.flexx","line":7}}',
    );

    expect(debugger.paused, isTrue);
    expect(debugger.snapshot?['location']['line'], 7);
  });

  test('captures program output', () {
    debugger.handleEvent('{"event":"output","text":"42.0"}');

    expect(debugger.output, contains('42.0'));
  });

  test('registers breakpoints', () {
    debugger.toggleBreakpoint('main.flexx', 7);

    expect(debugger.breakpoints['main.flexx'], contains(7));
  });

  test('removes existing breakpoints', () {
    debugger.toggleBreakpoint('main.flexx', 7);
    debugger.toggleBreakpoint('main.flexx', 7);

    expect(debugger.breakpoints, isEmpty);
  });

  test('clears all breakpoints', () {
    debugger.toggleBreakpoint('main.flexx', 7);
    debugger.toggleBreakpoint('main.flexx', 9);

    debugger.clearBreakpoints();

    expect(debugger.breakpoints, isEmpty);
  });

  test('rejects invalid breakpoint lines', () {
    debugger.toggleBreakpoint('main.flexx', 0);

    expect(debugger.breakpoints, isEmpty);
  });

  test('processes runtime errors', () {
    debugger.handleEvent(
      '{"event":"runtimeError",'
      '"message":"Undefined variable"}',
    );

    expect(debugger.state, 'failed');
    expect(debugger.error, 'Undefined variable');
  });

  test('processes session termination', () {
    debugger.handleEvent(
      '{"event":"terminated",'
      '"state":"completed"}',
    );

    expect(debugger.state, 'completed');
  });

  test('handles invalid protocol output', () {
    debugger.handleEvent('Invalid JSON');

    expect(debugger.output, contains('Invalid JSON'));
  });
}
