import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'compiler_service.dart';

class StudioDebugger extends ChangeNotifier {
  StudioDebugger({this.persistBreakpoints = false});

  final bool persistBreakpoints;

  late final SharedPreferencesAsync _preferences = SharedPreferencesAsync();

  static const _breakpointKey = 'studio.debugger.breakpoints';

  Future<void> _pendingSave = Future<void>.value();

  bool _restored = false;

  Future<void> restoreBreakpoints() async {
    if (!persistBreakpoints || _restored || _disposed) {
      return;
    }

    try {
      final raw = await _preferences.getString(_breakpointKey);

      if (_disposed) return;

      if (raw != null) {
        importBreakpoints(raw);
      }

      _restored = true;
    } catch (exception) {
      if (!_disposed) {
        _append('Breakpoint restoration failed: $exception');
      }
    }
  }

  String exportBreakpoints() {
    return jsonEncode({
      for (final entry in _breakpoints.entries)
        entry.key: (entry.value.toList()..sort()),
    });
  }

  void importBreakpoints(String source) {
    final decoded = jsonDecode(source);

    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid breakpoint document.');
    }

    final restored = <String, Set<int>>{};

    for (final entry in decoded.entries) {
      if (entry.key.isEmpty || entry.value is! List) continue;

      final lines = (entry.value as List)
          .whereType<int>()
          .where((line) => line > 0)
          .toSet();

      if (lines.isNotEmpty) {
        restored[entry.key] = lines;
      }
    }

    _breakpoints
      ..clear()
      ..addAll(restored);

    _changed();
  }

  void _persistBreakpoints() {
    if (!persistBreakpoints || _disposed) return;

    final data = exportBreakpoints();

    _pendingSave = _pendingSave.then((_) async {
      try {
        await _preferences.setString(_breakpointKey, data);
      } catch (exception) {
        if (!_disposed) {
          _append('Breakpoint persistence failed: $exception');
        }
      }
    });
  }

  Process? _process;

  bool _disposed = false;
  bool _starting = false;
  bool _stopping = false;

  Completer<void>? _sessionCompletion;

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

    final completion = Completer<void>();
    _sessionCompletion = completion;

    _starting = true;
    _stopping = false;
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

      if (_disposed || _stopping) {
        state = 'stopped';
        return;
      }

      final source = File(sourcePath);

      final canonical = await source.resolveSymbolicLinks();

      if (_disposed || _stopping) {
        state = 'stopped';
        return;
      }

      final process = await Process.start(executable, [
        'debug',
        canonical,
      ], workingDirectory: source.parent.path);

      if (_disposed || _stopping) {
        process.kill(ProcessSignal.sigkill);

        await process.exitCode;

        state = 'stopped';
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

      if (!completion.isCompleted) {
        completion.complete();
      }

      _sessionCompletion = null;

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

    _persistBreakpoints();
    _changed();
  }

  void clearBreakpoints() {
    _breakpoints.clear();

    send('clearBreakpoints');

    _persistBreakpoints();
    _changed();
  }

  Future<void> stop() async {
    final completion = _sessionCompletion;

    if (_stopping) {
      if (completion != null) {
        await completion.future;
      }

      return;
    }

    if (!active) return;

    final process = _process;

    _stopping = true;
    state = 'stopping';

    _changed();

    if (process != null) {
      send('stop');

      try {
        await process.exitCode.timeout(const Duration(seconds: 2));
      } on TimeoutException {
        process.kill(ProcessSignal.sigkill);
      }
    }

    if (completion != null) {
      await completion.future;
    }
  }

  @override
  void dispose() {
    _disposed = true;

    _process?.kill(ProcessSignal.sigkill);

    super.dispose();
  }
}
