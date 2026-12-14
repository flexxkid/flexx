import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

class TerminalPty {
  static const _channel = MethodChannel('flexx/terminal');
  static final _sessions = <int, TerminalPty>{};
  static bool _initialized = false;

  final int id;
  final int pid;
  final _output = StreamController<Uint8List>();
  final _exitCode = Completer<int>();

  TerminalPty._(this.id, this.pid);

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
        final id = event['id'] as int;
        final terminal = _sessions[id];
        if (terminal == null) return;
        if (event['bytes'] case final Uint8List bytes) {
          terminal._output.add(bytes);
        } else if (event['exitCode'] case final int code) {
          _sessions.remove(id);
          unawaited(terminal._output.close());
          terminal._exitCode.complete(code);
        }
      });
      _initialized = true;
    }
    final response = await _channel.invokeMapMethod<String, int>('start', {
      'executable': executable,
      'argument': argument,
      'directory': directory,
    });
    if (response == null) throw StateError('The terminal did not start.');
    final terminal = TerminalPty._(response['id']!, response['pid']!);
    _sessions[terminal.id] = terminal;
    try {
      await _channel.invokeMethod<void>('listen', {'id': terminal.id});
    } catch (_) {
      _sessions.remove(terminal.id);
      await terminal.signal(ProcessSignal.sigkill);
      rethrow;
    }
    return terminal;
  }

  Future<void> write(Uint8List bytes) =>
      _channel.invokeMethod<void>('write', {'id': id, 'bytes': bytes});

  Future<void> resize(int rows, int columns) => _channel.invokeMethod<void>(
    'resize',
    {'id': id, 'rows': rows, 'cols': columns},
  );

  Future<void> signal(ProcessSignal signal) async {
    if (_exitCode.isCompleted) return;
    await _channel.invokeMethod<void>('signal', {
      'id': id,
      'signal': signal.signalNumber,
    });
  }
}
