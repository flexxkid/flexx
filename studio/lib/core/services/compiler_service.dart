import 'bounded_process_service.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

class CompilerService {
  static Future<String?> executable() async {
    final home = Platform.environment['HOME'];

    final candidates = [if (home != null) '$home/.local/bin/flexx', 'flexx'];

    for (final candidate in candidates) {
      try {
        final process = await Process.start(candidate, [
          '--version',
        ], runInShell: false);

        final result = await const BoundedProcessService().collect(
          process,
          timeout: const Duration(seconds: 5),
          outputLimit: 16384,
        );

        if (result.exitCode == 0 &&
            result.stdout.toString().startsWith('Flexx ')) {
          return candidate;
        }
      } catch (_) {
        // Continue searching for the compiler.
      }
    }

    return null;
  }

  static Future<String?> detect() async {
    final compiler = await executable();

    if (compiler == null) return null;

    final process = await Process.start(compiler, [
      '--version',
    ], runInShell: false);

    final result = await const BoundedProcessService().collect(
      process,
      timeout: const Duration(seconds: 5),
      outputLimit: 16384,
    );

    return result.exitCode == 0 ? result.stdout.trim() : null;
  }
}

class CompilerSession {
  Process? _process;

  bool _busy = false;
  bool _disposed = false;
  bool _stopRequested = false;

  bool get isRunning => _busy;
  bool get wasStopped => _stopRequested;

  Future<int> execute({
    required List<String> arguments,
    required String workingDirectory,
    required void Function(String) onOutput,
    required void Function(String) onError,
  }) async {
    if (_disposed) {
      throw StateError('Compiler session has been disposed.');
    }

    if (_busy) {
      throw StateError('Another compiler operation is active.');
    }

    _busy = true;
    _stopRequested = false;

    try {
      final compiler = await CompilerService.executable();

      if (compiler == null) {
        throw StateError('Flexx compiler was not found.');
      }

      if (_stopRequested || _disposed) {
        return 130;
      }

      final process = await Process.start(
        compiler,
        arguments,
        workingDirectory: workingDirectory,
        runInShell: false,
      );

      _process = process;

      if (_stopRequested || _disposed) {
        process.kill();
      }

      final output = process.stdout
          .transform(const Utf8Decoder(allowMalformed: true))
          .forEach((text) {
            if (!_disposed) onOutput(text);
          });

      final errors = process.stderr
          .transform(const Utf8Decoder(allowMalformed: true))
          .forEach((text) {
            if (!_disposed) onError(text);
          });

      final exitCode = await process.exitCode;

      await Future.wait([output, errors]);

      return exitCode;
    } finally {
      _process = null;
      _busy = false;
    }
  }

  void sendInput(String text) {
    final process = _process;

    if (process == null) {
      throw StateError('No program is accepting input.');
    }

    process.stdin.writeln(text);
  }

  Future<void> stop() async {
    _stopRequested = true;

    final process = _process;

    if (process == null) return;

    process.kill(ProcessSignal.sigterm);

    try {
      await process.exitCode.timeout(const Duration(seconds: 2));
    } on TimeoutException {
      process.kill(ProcessSignal.sigkill);
    }
  }

  void dispose() {
    _disposed = true;
    _stopRequested = true;
    _process?.kill(ProcessSignal.sigkill);
  }
}
