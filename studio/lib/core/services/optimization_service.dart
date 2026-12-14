import 'bounded_process_service.dart';

import 'dart:async';
import 'dart:io';

import '../models/optimization_report.dart';
import 'compiler_service.dart';

class OptimizationService {
  OptimizationService({Future<String?> Function()? resolveCompiler})
    : _resolveCompiler = resolveCompiler ?? CompilerService.executable;

  final Future<String?> Function() _resolveCompiler;
  Process? _process;

  bool _busy = false;
  bool _cancelled = false;
  bool _disposed = false;

  bool get busy => _busy;

  Future<String> _execute(
    List<String> arguments,
    String workingDirectory,
  ) async {
    if (_disposed) {
      throw StateError('Optimization service has been disposed.');
    }

    if (_busy) {
      throw StateError('An optimization operation is already running.');
    }

    _busy = true;
    _cancelled = false;

    try {
      final executable = await _resolveCompiler();

      if (_cancelled || _disposed) throw StateError('Optimization cancelled.');
      if (executable == null) {
        throw StateError('Flexx compiler is not installed.');
      }

      final process = await Process.start(
        executable,
        arguments,
        workingDirectory: workingDirectory,
      );

      _process = process;

      if (_cancelled || _disposed) {
        process.kill(ProcessSignal.sigkill);
      }

      final result = await const BoundedProcessService().collect(
        process,
        timeout: const Duration(minutes: 2),
        outputLimit: 1000000,
      );

      final exitCode = result.exitCode;
      final output = result.stdout;
      final errors = result.stderr;

      if (_cancelled || _disposed) {
        throw StateError('Optimization cancelled.');
      }

      if (exitCode != 0) {
        throw StateError(
          errors.trim().isNotEmpty
              ? errors.trim()
              : 'Optimizer exited with code $exitCode.',
        );
      }

      return output;
    } finally {
      _process = null;
      _busy = false;
    }
  }

  Future<OptimizationReport> analyze(String sourcePath) async {
    final file = File(sourcePath).absolute;

    final output = await _execute([
      'optimize',
      file.path,
      '--json',
    ], file.parent.path);

    return OptimizationReport.fromJson(output);
  }

  Future<String> build(
    String sourcePath,
    String destination, {
    String? inputVersion,
  }) async {
    final source = File(sourcePath).absolute;
    final output = File(destination).absolute;

    return _execute([
      'optimize',
      source.path,
      '-o',
      output.path,
      if (inputVersion != null) ...['--expect-input', inputVersion],
    ], source.parent.path);
  }

  Future<void> cancel() async {
    _cancelled = true;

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
    _cancelled = true;

    _process?.kill(ProcessSignal.sigkill);
  }
}
