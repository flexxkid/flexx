import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../settings/studio_preferences.dart';

import 'compiler_service.dart';

class StudioDebugger extends ChangeNotifier {
  StudioDebugger({
    this.persistBreakpoints = false,
    Future<String?> Function()? resolveCompiler,
    Future<String?> Function()? readBreakpoints,
    Future<void> Function(String)? writeBreakpoints,
  }) : _resolveCompiler = resolveCompiler ?? CompilerService.executable,
       _readBreakpoints = readBreakpoints ?? StudioPreferences().breakpoints,
       _writeBreakpoints =
           writeBreakpoints ?? StudioPreferences().setBreakpoints;

  final Future<String?> Function() _resolveCompiler;
  final Future<String?> Function() _readBreakpoints;
  final Future<void> Function(String) _writeBreakpoints;

  final bool persistBreakpoints;

  Future<void>? _restoration;
  Future<void> _pendingSave = Future.value();
  bool _restored = false;
  final _earlyChanges = <void Function()>[];

  Future<void> restoreBreakpoints() {
    if (!persistBreakpoints || _disposed) return Future.value();
    return _restoration ??= _restore();
  }

  Future<void> _restore() async {
    try {
      final raw = await _readBreakpoints();
      if (_disposed) return;
      if (raw != null) _importBreakpoints(raw);
    } catch (exception) {
      _append('Breakpoint restoration failed: $exception');
    } finally {
      _restored = true;
      if (!_disposed && _earlyChanges.isNotEmpty) {
        for (final change in _earlyChanges) {
          change();
        }
        _persistBreakpoints();
      }
      _earlyChanges.clear();
      _changed();
    }
  }

  String exportBreakpoints() {
    return jsonEncode({
      for (final entry in _breakpoints.entries)
        entry.key: (entry.value.toList()..sort()),
    });
  }

  void importBreakpoints(String source) {
    _importBreakpoints(source);
    _changed();
  }

  void _importBreakpoints(String source) {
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
        restored.putIfAbsent(_canonical(entry.key), () => {}).addAll(lines);
      }
    }

    _breakpoints
      ..clear()
      ..addAll(restored);
  }

  Future<void> flushBreakpoints() => _pendingSave;

  void _persistBreakpoints() {
    if (!persistBreakpoints || _disposed || !_restored) return;

    final data = exportBreakpoints();

    _pendingSave = _pendingSave.then((_) async {
      try {
        await _writeBreakpoints(data);
      } catch (exception) {
        if (!_disposed) {
          _append('Breakpoint persistence failed: $exception');
        }
      }
    });
  }

  Process? _process;
  final _sourceWatches = <StreamSubscription<FileSystemEvent>>[];
  bool _sourceChanged = false;

  bool _disposed = false;
  bool _stopping = false;
  Object? _restartRequest;
  bool get _restarting => _restartRequest != null;
  int sessionId = 0;
  int _requestId = 0;
  int? _inputPrompt;
  bool _inputPending = false;
  bool _commandPending = false;
  int? _motionRequest;
  Map<String, Set<int>>? _mappedLines;
  final _canonicalPaths = <String, String>{};
  Timer? _outputTimer;
  final _bufferedOutput = StringBuffer();
  bool _outputTruncated = false;
  static const _outputLimit = 200000;

  Completer<void>? _sessionCompletion;

  String state = 'idle';
  bool get waitingForInput => state == 'waitingForInput';
  String output = '';
  bool get outputTruncated => _outputTruncated;
  String? error;

  Map<String, dynamic>? snapshot;

  final Map<String, Set<int>> _breakpoints = {};

  bool get active => hasSession || _restarting;
  bool get hasSession => _sessionCompletion != null;
  bool get canRestart =>
      !_disposed && !_sourceChanged && !_restarting && !_stopping;
  bool get canStop => active && !_stopping;

  bool get paused => state == 'paused' && !_stopping;
  bool get canResume => paused && !_commandPending;
  bool get running => state == 'running' && !_stopping && !_commandPending;
  bool get canSendInput =>
      _process != null && !_stopping && waitingForInput && !_inputPending;

  String _canonical(String file) => _canonicalPaths.putIfAbsent(file, () {
    try {
      return File(file).resolveSymbolicLinksSync();
    } on FileSystemException {
      return file;
    }
  });

  bool? breakpointVerified(String file, int line) {
    final lines = _mappedLines;
    if (lines == null) return null;
    return lines[_canonical(file)]?.contains(line) ?? false;
  }

  Map<String, Set<int>> get breakpoints => Map.unmodifiable({
    for (final entry in _breakpoints.entries)
      entry.key: Set<int>.unmodifiable(entry.value),
  });

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void _append(String text) {
    _retain('$text\n');
    _changed();
  }

  void _retain(String text) {
    if (text.length > _outputLimit) {
      _outputTruncated = true;
      text = text.substring(text.length - _outputLimit);
    }
    output += text;
    if (output.length > _outputLimit) {
      _outputTruncated = true;
      output = output.substring(output.length - _outputLimit);
    }
  }

  void _queueOutput(String text) {
    if (_process == null) {
      _append(text);
      return;
    }
    if (_bufferedOutput.length >= _outputLimit) {
      _bufferedOutput.clear();
      _outputTruncated = true;
    }
    _bufferedOutput.writeln(
      text.length <= _outputLimit
          ? text
          : text.substring(text.length - _outputLimit),
    );
    if (text.length > _outputLimit) _outputTruncated = true;
    _outputTimer ??= Timer(const Duration(milliseconds: 33), () {
      _flushOutput();
      _changed();
    });
  }

  void _flushOutput() {
    _outputTimer?.cancel();
    _outputTimer = null;
    if (_bufferedOutput.isEmpty) return;
    _retain(_bufferedOutput.toString());
    _bufferedOutput.clear();
  }

  void clearOutput() {
    _outputTimer?.cancel();
    _outputTimer = null;
    _bufferedOutput.clear();
    _outputTruncated = false;
    output = '';
    _changed();
  }

  Future<void> restart(
    String sourcePath, {
    Future<bool> Function()? prepare,
  }) async {
    if (!canRestart) return;
    final request = _restartRequest = Object();
    bool ownsRestart() =>
        identical(_restartRequest, request) && !_disposed && !_sourceChanged;
    _changed();
    try {
      await stop(cancelRestart: false);
      if (!ownsRestart()) return;
      if (prepare != null && !await prepare()) return;
      if (!ownsRestart()) return;
      _restartRequest = null;
      unawaited(start(sourcePath));
    } finally {
      if (identical(_restartRequest, request)) {
        _restartRequest = null;
        _changed();
      }
    }
  }

  Future<void> close() => stop();

  Future<void> start(String sourcePath) async {
    if (active || _disposed) return;

    final completion = Completer<void>();
    _sessionCompletion = completion;

    _stopping = false;
    state = 'starting';
    _sourceChanged = false;
    sessionId++;
    _inputPrompt = null;
    _inputPending = false;
    _inputRequest = null;
    _motionRequest = null;
    _commandPending = false;
    _mappedLines = null;
    error = null;
    snapshot = null;
    clearOutput();

    try {
      await restoreBreakpoints();
      if (_disposed || _stopping) {
        state = 'stopped';
        return;
      }
      final executable = await _resolveCompiler();

      if (_disposed || _stopping) {
        state = 'stopped';
        return;
      }

      if (executable == null) {
        throw StateError('Flexx compiler is not installed.');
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
      ], workingDirectory: File(canonical).parent.path);

      if (_disposed || _stopping) {
        process.kill(ProcessSignal.sigkill);

        await process.exitCode;

        state = 'stopped';
        return;
      }

      _process = process;
      unawaited(process.stdin.done.catchError((Object _) {}));

      final stdoutDone = process.stdout
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .forEach((line) {
            if (!_disposed && identical(_process, process)) handleEvent(line);
          });

      final stderrDone = process.stderr
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .forEach((line) {
            if (!_disposed && identical(_process, process)) {
              _queueOutput('[stderr] $line');
            }
          });

      final code = await process.exitCode;

      await Future.wait([stdoutDone, stderrDone])
          .timeout(const Duration(seconds: 2));
      _flushOutput();

      if (identical(_process, process)) {
        _process = null;
      }

      if (state != 'completed' && state != 'stopped' && state != 'failed') {
        state = _stopping
            ? 'stopped'
            : code == 0
            ? 'completed'
            : 'failed';
        if (state == 'failed') {
          error ??= 'Debugger exited unexpectedly ($code).';
        }
      }

      _append('Debugger exited with code $code.');
    } catch (exception) {
      error = exception.toString();
      state = _stopping ? 'stopped' : 'failed';

      _process?.kill();
      _process = null;

      _append(error!);
    } finally {
      for (final watch in _sourceWatches) {
        await watch.cancel();
      }
      _sourceWatches.clear();
      _stopping = false;
      _inputPrompt = null;
      _inputPending = false;
      _commandPending = false;

      if (!completion.isCompleted) {
        completion.complete();
      }

      _sessionCompletion = null;

      _changed();
    }
  }

  void handleEvent(String line) {
    if (_disposed) return;
    try {
      final decoded = jsonDecode(line);

      if (decoded is! Map<String, dynamic>) {
        _append(line);
        return;
      }

      final event = decoded['event'];
      if (event == 'output') {
        if (!_stopping) _queueOutput(decoded['text']?.toString() ?? '');
        return;
      }
      if (_stopping && event != 'terminated') return;
      _flushOutput();
      switch (event) {
        case 'ready':
          state = 'running';
          if (decoded['breakpointLines'] case final Map raw) {
            _mappedLines = {
              for (final entry in raw.entries)
                if (entry.key is String && entry.value is List)
                  _canonical(entry.key as String): (entry.value as List)
                      .whereType<int>()
                      .toSet(),
            };
          }
          final sources = decoded['sources'];
          if (sources is List && _process != null) {
            for (final path in sources.whereType<String>()) {
              try {
                _sourceWatches.add(
                  File(path).watch().listen((_) {
                    if (_sourceChanged || _disposed || !active) return;
                    _sourceChanged = true;
                    error =
                        'Debug source changed on disk: $path. Reopen the source before restarting.';
                    _append(error!);
                    unawaited(stop());
                  }, onError: (Object _) {}),
                );
              } on FileSystemException {
                // Artifacts can refer to source files absent on this computer.
              }
            }
          }

          unawaited(_syncBreakpoints());

          _append('Debugger initialized.');
          break;

        case 'paused':
          state = 'paused';
          _clearPendingCommand();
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
          if (decoded['command'] == null &&
              decoded['requestId'] == null &&
              decoded['success'] == true &&
              decoded['state'] == 'running' &&
              paused) {
            state = 'running';
          }
          if (decoded['requestId'] == _motionRequest &&
              _motionRequest != null) {
            final command = decoded['command'];
            // Pause is acknowledged as running until the next instruction.
            if (command != 'pause' || decoded['success'] == false) {
              _clearPendingCommand();
            }
            if (decoded['success'] == true && command != 'pause' && paused) {
              state = 'running';
            }
          }
          if (decoded['command'] == 'input' ||
              decoded['requestId'] == _inputRequest && _inputRequest != null) {
            if (decoded['requestId'] == _inputRequest) {
              _inputRequest = null;
              _inputPending = false;
              if (decoded['success'] == true && waitingForInput) {
                state = 'running';
                _inputPrompt = null;
              }
            }
          }
          if (decoded['success'] == false) {
            error = decoded['message']?.toString();
            _append(error ?? 'Debugger command failed.');
          }
          break;

        case 'inputPrompt':
          _clearPendingCommand();
          _inputRequest = null;
          _inputPending = false;
          _inputPrompt = decoded['promptId'] as int?;
          if (decoded['waiting'] != false) state = 'waitingForInput';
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
          state = _stopping
              ? 'stopped'
              : decoded['state']?.toString() ?? 'completed';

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

  int? _inputRequest;

  void _clearPendingCommand() {
    _motionRequest = null;
    _commandPending = false;
  }

  Future<void> _syncBreakpoints() async {
    final owner = _sessionCompletion;
    await restoreBreakpoints();
    if (owner == null || !identical(owner, _sessionCompletion) || _stopping) {
      return;
    }
    for (final entry in _breakpoints.entries) {
      for (final line in entry.value) {
        send('setBreakpoint', {'file': entry.key, 'line': line});
      }
    }
  }

  bool sendInput(String text) {
    if (!canSendInput || text.length > 65536) return false;
    _inputPending = true;
    final request = ++_requestId;
    _inputRequest = request;
    if (!_send('input', {'text': text, 'promptId': ?_inputPrompt}, request)) {
      _inputPending = false;
      _inputRequest = null;
      return false;
    }
    _changed();
    return true;
  }

  void send(String command, [Map<String, Object?> arguments = const {}]) {
    if (command == 'input') {
      if (arguments['text'] case final String text) sendInput(text);
      return;
    }
    if (_process == null || _disposed || (_stopping && command != 'stop')) {
      return;
    }
    final motion = const {'continue', 'stepInto', 'stepOver', 'stepOut'};
    if (motion.contains(command) || command == 'pause') {
      if (command == 'pause' ? !running : !canResume) return;
      final request = ++_requestId;
      if (_send(command, arguments, request)) {
        _motionRequest = request;
        _commandPending = true;
        _changed();
      }
      return;
    }
    _send(command, arguments, ++_requestId);
  }

  bool _send(String command, Map<String, Object?> arguments, int request) {
    final process = _process;
    if (process == null || _disposed) return false;
    try {
      process.stdin.writeln(
        jsonEncode({'command': command, ...arguments, 'requestId': request}),
      );
      return true;
    } catch (exception) {
      error = exception.toString();
      _changed();
      return false;
    }
  }

  void _registerBreakpoint(String file, int line, bool enabled) {
    if (enabled) {
      _breakpoints.putIfAbsent(file, () => {}).add(line);
    } else {
      final lines = _breakpoints[file];
      lines?.remove(line);
      if (lines?.isEmpty ?? false) _breakpoints.remove(file);
    }
  }

  void _breakpointChange(void Function() change) {
    change();
    if (persistBreakpoints && !_restored) {
      _earlyChanges.add(change);
      unawaited(restoreBreakpoints());
    }
    _persistBreakpoints();
    _changed();
  }

  void toggleBreakpoint(String file, int line) {
    if (line < 1) return;
    file = _canonical(file);
    final enabled = !(_breakpoints[file]?.contains(line) ?? false);
    final target = file;
    _breakpointChange(() => _registerBreakpoint(target, line, enabled));
    send(enabled ? 'setBreakpoint' : 'removeBreakpoint', {
      'file': target,
      'line': line,
    });
  }

  void relocateBreakpoints(String path, String previous, String current) {
    path = _canonical(path);
    final lines = _breakpoints[path];
    if (lines == null || lines.isEmpty || active) return;
    final before = previous.split('\n');
    final after = current.split('\n');
    final delta = after.length - before.length;
    if (delta == 0) return;

    var prefix = 0;
    while (prefix < before.length &&
        prefix < after.length &&
        before[prefix] == after[prefix]) {
      prefix++;
    }
    var suffix = 0;
    while (suffix < before.length - prefix &&
        suffix < after.length - prefix &&
        before[before.length - 1 - suffix] ==
            after[after.length - 1 - suffix]) {
      suffix++;
    }

    final relocated = {
      for (final line in lines)
        if (line <= prefix)
          line
        else if (line > before.length - suffix)
          line + delta,
    };
    if (setEquals(lines, relocated)) return;
    if (relocated.isEmpty) {
      _breakpoints.remove(path);
    } else {
      _breakpoints[path] = relocated;
    }
    _persistBreakpoints();
    _changed();
  }

  void clearBreakpoints() {
    _breakpointChange(_breakpoints.clear);
    send('clearBreakpoints');
  }

  Future<void> stop({bool cancelRestart = true}) async {
    if (cancelRestart && _restarting) {
      _restartRequest = null;
      _changed();
    }
    final completion = _sessionCompletion;

    if (_stopping) {
      if (completion != null) {
        await completion.future;
      }

      return;
    }

    if (completion == null) return;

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

    await completion.future.timeout(const Duration(seconds: 24));
  }

  @override
  void dispose() {
    _disposed = true;
    _restartRequest = null;
    _outputTimer?.cancel();

    _process?.kill(ProcessSignal.sigkill);
    for (final watch in _sourceWatches) {
      unawaited(watch.cancel());
    }
    _sourceWatches.clear();

    super.dispose();
  }
}
