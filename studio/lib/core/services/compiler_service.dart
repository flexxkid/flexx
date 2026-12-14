import 'bounded_process_service.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

class CompilerService {
  static (String, String)? _compiler;
  static Future<(String, String)?>? _discovery;

  static Future<(String, String)?> _resolve() async {
    if (_compiler case final compiler?) return compiler;
    final pending = _discovery ??= _find();
    try {
      return _compiler = await pending;
    } finally {
      if (identical(_discovery, pending)) _discovery = null;
    }
  }

  static Future<String?> executable() async => (await _resolve())?.$1;

  static Future<String?> detect() async => (await _resolve())?.$2;

  static Future<(String, String)?> _find() async {
    final home = Platform.environment['HOME'];

    final configured = Platform.environment['FLEXX_COMPILER'];
    final candidates = [
      if (configured != null && configured.isNotEmpty)
        File(configured).absolute.path,
      if (home != null) '$home/.local/bin/flexx',
      'flexx',
    ];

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
          return (candidate, result.stdout.trim());
        }
      } catch (_) {
        // Continue searching for the compiler.
      }
    }

    return null;
  }
}

class CompilerSession {
  CompilerSession({Future<String?> Function()? resolveCompiler})
    : _resolveCompiler = resolveCompiler ?? CompilerService.executable;

  final Future<String?> Function() _resolveCompiler;
  Process? _process;

  bool _busy = false;
  bool _disposed = false;
  bool _stopRequested = false;
  bool _inputReady = false;

  bool get isRunning => _busy;
  bool get wasStopped => _stopRequested;

  Future<int> execute({
    required List<String> arguments,
    required String workingDirectory,
    required void Function(String) onOutput,
    required void Function(String) onError,
    void Function()? onStarted,
    Duration? timeout,
  }) async {
    if (_disposed) {
      throw StateError('Compiler session has been disposed.');
    }

    if (_busy) {
      throw StateError('Another compiler operation is active.');
    }

    _busy = true;
    _stopRequested = false;
    _inputReady = false;

    try {
      final compiler = await _resolveCompiler();

      if (_stopRequested || _disposed) return 130;
      if (compiler == null) throw StateError('Flexx compiler was not found.');

      final process = await Process.start(
        compiler,
        arguments,
        workingDirectory: workingDirectory,
        runInShell: false,
      );

      _process = process;
      unawaited(process.stdin.done.catchError((Object _) {}));

      if (_stopRequested || _disposed) {
        process.kill(ProcessSignal.sigkill);
      } else {
        _inputReady = true;
        onStarted?.call();
      }

      final output = process.stdout
          .transform(const Utf8Decoder(allowMalformed: true))
          .forEach((text) {
            if (!_disposed && !_stopRequested) onOutput(text);
          });

      final errors = process.stderr
          .transform(const Utf8Decoder(allowMalformed: true))
          .forEach((text) {
            if (!_disposed && !_stopRequested) onError(text);
          });

      var timedOut = false;
      final deadline = timeout == null
          ? null
          : Timer(timeout, () {
              timedOut = true;
              process.kill(ProcessSignal.sigkill);
            });
      final exitCode = await process.exitCode.whenComplete(
        () => deadline?.cancel(),
      );

      _inputReady = false;
      await Future.wait([output, errors]).timeout(const Duration(seconds: 2));
      if (timedOut) {
        throw TimeoutException(
          'Compiler operation exceeded its time limit.',
          timeout,
        );
      }

      return exitCode;
    } finally {
      _process = null;
      _inputReady = false;
      _busy = false;
    }
  }

  void sendInput(String text) {
    final process = _process;

    if (process == null || !_inputReady || _stopRequested) {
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
      await process.exitCode.timeout(const Duration(seconds: 2));
    }
  }

  void dispose() {
    _disposed = true;
    _stopRequested = true;
    _process?.kill(ProcessSignal.sigkill);
  }
}
