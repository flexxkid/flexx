import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

class TerminalPty {
  static const _channel = MethodChannel('flexx/terminal');
  static final _sessions = <int, TerminalPty>{};
  static bool _initialized = false;

  final int pid;
  final _output = StreamController<Uint8List>();
  final _exitCode = Completer<int>();

  TerminalPty._(this.pid);

  Stream<Uint8List> get output => _output.stream;
  Future<int> get exitCode => _exitCode.future;

  static Future<TerminalPty> start({
    required String executable,
    required String argument,
    required String directory,
  }) async {
    if (!_initialized) {
      _channel.setMethodCallHandler((call) async {
        if (call.method != 'terminalEvent') return;
        final event = call.arguments as Map;
        final pid = event['pid'] as int;
        final terminal = _sessions[pid];
        if (terminal == null) return;
        if (event['bytes'] case final Uint8List bytes) {
          terminal._output.add(bytes);
        } else if (event['exitCode'] case final int code) {
          _sessions.remove(pid);
          unawaited(terminal._output.close());
          terminal._exitCode.complete(code);
        }
      });
      _initialized = true;
    }
    final pid = await _channel.invokeMethod<int>('start', {
      'executable': executable,
      'argument': argument,
      'directory': directory,
    });
    if (pid == null) throw StateError('The terminal did not start.');
    final terminal = TerminalPty._(pid);
    _sessions[pid] = terminal;
    await _channel.invokeMethod<void>('listen', {'pid': pid});
    return terminal;
  }

  Future<void> write(Uint8List bytes) =>
      _channel.invokeMethod<void>('write', {'pid': pid, 'bytes': bytes});

  Future<void> resize(int rows, int columns) => _channel.invokeMethod<void>(
    'resize',
    {'pid': pid, 'rows': rows, 'cols': columns},
  );

  bool kill(ProcessSignal signal) => Process.killPid(pid, signal);
}
