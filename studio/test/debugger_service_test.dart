import 'dart:async';
import 'dart:io';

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
  test(
    'restores unrelated breakpoints without overwriting an early edit',
    () async {
      final pending = Completer<String?>();
      final saves = <String>[];
      final restored = StudioDebugger(
        persistBreakpoints: true,
        readBreakpoints: () => pending.future,
        writeBreakpoints: (value) async => saves.add(value),
      );
      addTearDown(restored.dispose);
      final restore = restored.restoreBreakpoints();
      expect(restored.restoreBreakpoints(), same(restore));
      restored.toggleBreakpoint('early.flexx', 2);
      pending.complete('{"existing.flexx":[1],"early.flexx":[3]}');
      await restore;
      await restored.flushBreakpoints();
      expect(restored.breakpoints, {
        'existing.flexx': {1},
        'early.flexx': {2, 3},
      });
      expect(saves.single, contains('"existing.flexx"'));
    },
  );

  test(
    'canonicalizes symlink breakpoints and identifies unmapped lines',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'flexx-breakpoint-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = await File('${directory.path}/main.flexx').create();
      final link = await Link('${directory.path}/alias.flexx')
          .create(file.path);
      debugger.toggleBreakpoint(link.path, 2);
      debugger.handleEvent(
        '{"event":"ready","breakpointLines":{"${file.path}":[2]}}',
      );
      expect(debugger.breakpoints[file.path], {2});
      expect(debugger.breakpointVerified(link.path, 2), isTrue);
      expect(debugger.breakpointVerified(file.path, 7), isFalse);
      debugger.toggleBreakpoint(file.path, 2);
      expect(debugger.breakpoints, isEmpty);
    },
  );

  test('clear and output retention preserve debugger state', () {
    debugger.handleEvent('{"event":"paused"}');
    debugger.handleEvent('{"event":"output","text":"${'x' * 250000}"}');
    expect(debugger.output.length, 200000);
    expect(debugger.outputTruncated, isTrue);
    debugger.clearOutput();
    expect(debugger.output, isEmpty);
    expect(debugger.outputTruncated, isFalse);
    expect(debugger.paused, isTrue);
  });
}
