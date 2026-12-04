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

  test('exports an empty breakpoint collection', () {
    expect(debugger.exportBreakpoints(), '{}');
  });

  test('exports breakpoints in sorted order', () {
    debugger.toggleBreakpoint('main.flexx', 12);
    debugger.toggleBreakpoint('main.flexx', 3);

    expect(debugger.exportBreakpoints(), '{"main.flexx":[3,12]}');
  });

  test('restores breakpoints from serialized data', () {
    debugger.importBreakpoints('{"main.flexx":[3,7,12]}');

    expect(debugger.breakpoints['main.flexx'], {3, 7, 12});
  });

  test('restores breakpoints across multiple files', () {
    debugger.importBreakpoints('{"main.flexx":[3],"module.flexx":[5,9]}');

    expect(debugger.breakpoints.length, 2);

    expect(debugger.breakpoints['module.flexx'], {5, 9});
  });

  test('ignores invalid breakpoint line numbers', () {
    debugger.importBreakpoints('{"main.flexx":[0,-1,7,"invalid",7]}');

    expect(debugger.breakpoints['main.flexx'], {7});
  });

  test('rejects malformed breakpoint documents', () {
    expect(() => debugger.importBreakpoints('[]'), throwsFormatException);
  });

  test('replaces previously imported breakpoints', () {
    debugger.importBreakpoints('{"main.flexx":[3]}');

    debugger.importBreakpoints('{"module.flexx":[7]}');

    expect(debugger.breakpoints.containsKey('main.flexx'), isFalse);

    expect(debugger.breakpoints['module.flexx'], {7});
  });

  test('supports serialization round trips', () {
    debugger.toggleBreakpoint('main.flexx', 5);
    debugger.toggleBreakpoint('module.flexx', 9);

    final saved = debugger.exportBreakpoints();

    debugger.clearBreakpoints();

    debugger.importBreakpoints(saved);

    expect(debugger.breakpoints, {
      'main.flexx': {5},
      'module.flexx': {9},
    });
  });
}
