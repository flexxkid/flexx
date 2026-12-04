import 'package:flexx_studio/core/models/debugger_workspace.dart';
import 'package:flexx_studio/core/services/debugger_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late StudioDebugger debugger;
  late DebuggerWorkspace workspace;

  setUp(() {
    debugger = StudioDebugger();

    workspace = DebuggerWorkspace(debugger: debugger);
  });

  tearDown(() {
    workspace.dispose();
  });

  test('workspace starts without an execution location', () {
    expect(workspace.executionFile, isNull);
    expect(workspace.executionLine, isNull);
    expect(workspace.executionColumn, isNull);
  });

  test('workspace shares debugger breakpoints', () {
    workspace.toggleBreakpoint('main.flexx', 7);

    expect(debugger.breakpoints['main.flexx'], {7});

    expect(workspace.breakpointsFor('main.flexx'), {7});
  });

  test('workspace isolates breakpoints by source file', () {
    workspace.toggleBreakpoint('main.flexx', 7);
    workspace.toggleBreakpoint('module.flexx', 12);

    expect(workspace.breakpointsFor('main.flexx'), {7});

    expect(workspace.breakpointsFor('module.flexx'), {12});
  });

  test('workspace tracks suspended execution location', () {
    debugger.handleEvent(
      '{"event":"paused",'
      '"state":"paused",'
      '"location":{'
      '"file":"main.flexx",'
      '"line":7,'
      '"column":5}}',
    );

    expect(workspace.executionFile, 'main.flexx');
    expect(workspace.executionLine, 7);
    expect(workspace.executionColumn, 5);

    expect(workspace.isExecutionLine('main.flexx', 7), isTrue);
  });

  test('workspace clears execution marker after continuing', () {
    debugger.handleEvent(
      '{"event":"paused",'
      '"location":{"file":"main.flexx","line":7}}',
    );

    debugger.handleEvent(
      '{"event":"response",'
      '"success":true,'
      '"state":"running"}',
    );

    expect(workspace.executionLine, isNull);
  });

  test('workspace clears execution marker on termination', () {
    debugger.handleEvent(
      '{"event":"paused",'
      '"location":{"file":"main.flexx","line":7}}',
    );

    debugger.handleEvent('{"event":"terminated","state":"completed"}');

    expect(workspace.executionFile, isNull);
    expect(workspace.executionLine, isNull);
  });
}
