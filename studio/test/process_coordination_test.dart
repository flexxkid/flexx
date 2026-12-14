import 'dart:async';
import 'dart:io';

import 'package:flexx_studio/core/services/compiler_service.dart';
import 'package:flexx_studio/core/services/debugger_service.dart';
import 'package:flexx_studio/core/services/optimization_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('stopping during discovery prevents a late Run launch', () async {
    final discovery = Completer<String?>();
    final session = CompilerSession(resolveCompiler: () => discovery.future);
    addTearDown(session.dispose);
    var started = false;
    final operation = session.execute(
      arguments: const ['run', 'unused.flexx'],
      workingDirectory: Directory.systemTemp.path,
      onOutput: (_) => fail('Cancelled program produced output'),
      onError: (_) => fail('Cancelled program produced stderr'),
      onStarted: () => started = true,
    );
    await session.stop();
    // Deliberately invalid. A late launch would fail to start.
    discovery.complete('/no-such-flexx-test-executable');
    expect(await operation, 130);
    expect(started, isFalse);
    expect(session.isRunning, isFalse);
    expect(() => session.sendInput('late'), throwsStateError);
  });

  test('stopping a starting debugger leaves no active session', () async {
    final discovery = Completer<String?>();
    final debugger = StudioDebugger(resolveCompiler: () => discovery.future);
    addTearDown(debugger.dispose);
    final starting = debugger.start('/no-such-program.flexx');
    final stopping = debugger.stop();
    discovery.complete('/no-such-flexx-test-executable');
    await Future.wait([starting, stopping]);
    expect(debugger.state, 'stopped');
    expect(debugger.active, isFalse);
    expect(debugger.sendInput('late'), isFalse);
  });

  test('optimizer cancellation wins over deferred discovery', () async {
    final discovery = Completer<String?>();
    final optimizer = OptimizationService(
      resolveCompiler: () => discovery.future,
    );
    addTearDown(optimizer.dispose);
    final analysis = optimizer.analyze('/no-such-program.flexx');
    final rejection = expectLater(
      analysis,
      throwsA(
        isA<StateError>().having(
          (error) => error.message,
          'message',
          'Optimization cancelled.',
        ),
      ),
    );
    await optimizer.cancel();
    discovery.complete(null);
    await rejection;
    expect(optimizer.busy, isFalse);
  });
}
