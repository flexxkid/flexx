import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'compiler_service.dart';

class StudioDebugger extends ChangeNotifier {
  Process? _process;

  bool _disposed = false;
  bool _starting = false;
  bool _stopping = false;

  String state = 'idle';
  String output = '';
  String? error;

  Map<String, dynamic>? snapshot;

  final Map<String, Set<int>> _breakpoints = {};

  bool get active => _starting || _process != null;

  bool get paused => state == 'paused' && !_stopping;

  bool get running => state == 'running' && !_stopping;

  Map<String, Set<int>> get breakpoints => Map.unmodifiable({
    for (final entry in _breakpoints.entries)
      entry.key: Set<int>.unmodifiable(entry.value),
  });

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void _append(String text) {
    output += '$text\n';

    if (output.length > 200000) {
      output = output.substring(output.length - 200000);
    }

    _changed();
  }

  Future<void> start(String sourcePath) async {
    if (active || _disposed) return;

    _starting = true;
    state = 'starting';
    output = '';
    error = null;
    snapshot = null;

    _changed();

    try {
      final executable = await CompilerService.executable();

      if (executable == null) {
        throw StateError('Flexx compiler is not installed.');
      }

      if (_disposed) return;

      final source = File(sourcePath);

      final canonical = await source.resolveSymbolicLinks();

      final process = await Process.start(executable, [
        'debug',
        canonical,
      ], workingDirectory: source.parent.path);

      if (_disposed) {
        process.kill();
        return;
      }

      _process = process;
      _starting = false;

      final stdoutDone = process.stdout
          .transform(const Utf8Decoder())
          .transform(const LineSplitter())
          .forEach(handleEvent);

      final stderrDone = process.stderr
          .transform(const Utf8Decoder())
          .transform(const LineSplitter())
          .forEach((line) {
            _append('[stderr] $line');
          });

      final code = await process.exitCode;

      await Future.wait([stdoutDone, stderrDone]);

      if (identical(_process, process)) {
        _process = null;
      }

      if (state != 'completed' && state != 'stopped' && state != 'failed') {
        state = code == 0 ? 'completed' : 'failed';
      }

      _append('Debugger exited with code $code.');
    } catch (exception) {
      error = exception.toString();
      state = 'failed';

      _process?.kill();
      _process = null;

      _append(error!);
    } finally {
      _starting = false;
      _stopping = false;

      _changed();
    }
  }

  void handleEvent(String line) {
    try {
      final decoded = jsonDecode(line);

      if (decoded is! Map<String, dynamic>) {
        _append(line);
        return;
      }

      switch (decoded['event']) {
        case 'ready':
          state = 'running';

          for (final entry in _breakpoints.entries) {
            for (final line in entry.value) {
              send('setBreakpoint', {'file': entry.key, 'line': line});
            }
          }

          _append('Debugger initialized.');
          break;

        case 'paused':
          state = 'paused';
          snapshot = decoded;

          final location = decoded['location'];

          if (location is Map) {
            _append(
              'Paused at ${location['file']}:'
              '${location['line']} '
              '(${decoded['reason']}).',
            );
          }
          break;

        case 'response':
          if (decoded['success'] == false) {
            error = decoded['message']?.toString();

            _append(error ?? 'Debugger command failed.');
          } else if (decoded['state'] is String) {
            state = decoded['state'] as String;
          }
          break;

        case 'output':
          _append(decoded['text']?.toString() ?? '');
          break;

        case 'inputPrompt':
          _append('Input requested: ${decoded['text']}');
          break;

        case 'runtimeError':
          state = 'failed';
          snapshot = decoded;

          error = decoded['message']?.toString();

          _append(error ?? 'Runtime error.');
          break;

        case 'error':
          error = decoded['message']?.toString();

          _append(error ?? 'Debugger error.');
          break;

        case 'terminated':
          state = decoded['state']?.toString() ?? 'completed';

          _append('Session $state.');
          break;

        default:
          _append(line);
      }

      _changed();
    } catch (_) {
      _append(line);
    }
  }

  void send(String command, [Map<String, Object?> arguments = const {}]) {
    final process = _process;

    if (process == null || _disposed) return;

    try {
      process.stdin.writeln(jsonEncode({'command': command, ...arguments}));
    } catch (exception) {
      error = exception.toString();
      _changed();
    }
  }

  void toggleBreakpoint(String file, int line) {
    if (line < 1) return;

    final lines = _breakpoints.putIfAbsent(file, () => {});

    if (lines.remove(line)) {
      send('removeBreakpoint', {'file': file, 'line': line});

      if (lines.isEmpty) {
        _breakpoints.remove(file);
      }
    } else {
      lines.add(line);

      send('setBreakpoint', {'file': file, 'line': line});
    }

    _changed();
  }

  void clearBreakpoints() {
    _breakpoints.clear();

    send('clearBreakpoints');

    _changed();
  }

  Future<void> stop() async {
    final process = _process;

    if (process == null || _stopping) return;

    _stopping = true;

    send('stop');

    _changed();

    try {
      await process.exitCode.timeout(const Duration(seconds: 2));
    } on TimeoutException {
      process.kill(ProcessSignal.sigkill);
    }
  }

  @override
  void dispose() {
    _disposed = true;

    _process?.kill(ProcessSignal.sigkill);

    super.dispose();
  }
}
