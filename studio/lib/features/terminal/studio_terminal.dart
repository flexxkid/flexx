import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../core/services/terminal_pty.dart';

import 'package:xterm/xterm.dart';

import '../../core/services/compiler_service.dart';

class StudioTerminal extends StatefulWidget {
  final String? workspace;
  final bool visible;
  final bool repl;

  const StudioTerminal({
    super.key,
    required this.workspace,
    required this.visible,
    this.repl = false,
  });

  @override
  State<StudioTerminal> createState() => StudioTerminalState();
}

class StudioTerminalState extends State<StudioTerminal> {
  Terminal _terminal = Terminal(maxLines: 10000);
  TerminalPty? _pty;
  StreamSubscription<String>? _subscription;
  bool _starting = false;
  int _generation = 0;
  Future<void> _cleanup = Future.value();
  Future<void>? _pendingStart;

  @override
  void initState() {
    super.initState();
    if (widget.visible) unawaited(_begin());
  }

  @override
  void didUpdateWidget(covariant StudioTerminal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.workspace != widget.workspace) {
      unawaited(_restart(start: widget.visible));
    } else if (!oldWidget.visible && widget.visible && _generation == 0) {
      unawaited(_begin());
    }
  }

  Future<void> _begin() {
    final launch = _start();
    _pendingStart = launch;
    return launch.whenComplete(() {
      if (identical(_pendingStart, launch)) _pendingStart = null;
    });
  }

  Future<void> _start() async {
    if (_pty != null || _starting) return;

    final generation = ++_generation;
    setState(() => _starting = true);

    try {
      await _cleanup;
      final executable = widget.repl
          ? await CompilerService.executable()
          : '/bin/bash';
      if (!mounted || generation != _generation) return;
      if (executable == null) throw StateError('Flexx compiler was not found.');

      final terminal = Terminal(maxLines: 10000);
      final pty = await TerminalPty.start(
        executable: executable,
        argument: widget.repl ? 'repl' : '-i',
        directory:
            widget.workspace ??
            Platform.environment['HOME'] ??
            Directory.current.path,
      );
      if (!mounted || generation != _generation) {
        await _stopSession(pty);
        return;
      }

      setState(() {
        _pty = pty;
        _terminal = terminal;
      });

      _subscription = pty.output
          .cast<List<int>>()
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen((text) {
            if (identical(_pty, pty)) terminal.write(text);
          });

      terminal.onOutput = (data) {
        if (identical(_pty, pty)) _send(pty, utf8.encode(data));
      };
      terminal.onResize = (width, height, _, _) {
        if (identical(_pty, pty) && width > 0 && height > 0) {
          unawaited(pty.resize(height, width).catchError((Object _) {}));
        }
      };

      unawaited(
        pty.exitCode.then((code) {
          if (!mounted || !identical(_pty, pty)) return;
          terminal.write('\r\n[Process exited with code $code]\r\n');
          unawaited(stop(exited: true));
          setState(() {});
        }),
      );
    } catch (error) {
      if (mounted && generation == _generation) {
        _terminal.write('Unable to start session: $error\r\n');
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _starting = false);
      }
    }
  }

  void _send(TerminalPty terminal, Uint8List bytes) {
    unawaited(
      terminal.write(bytes).catchError((Object error) {
        if (identical(_pty, terminal)) {
          _terminal.write('\r\n[Unable to send terminal input: $error]\r\n');
        }
      }),
    );
  }

  // Bash puts foreground and background jobs in separate process groups.
  // Signal only processes that still belong to this PTY's Linux session.
  static Future<void> _stopSession(
    TerminalPty pty, {
    bool exited = false,
  }) async {
    final session = pty.pid;
    final children = await _signalSessionJobs(session, ProcessSignal.sighup);
    if (!exited) {
      pty.kill(ProcessSignal.sighup);
      try {
        await pty.exitCode.timeout(const Duration(milliseconds: 400));
      } on TimeoutException {
        pty.kill(ProcessSignal.sigkill);
        await pty.exitCode;
      }
    }
    if (children) {
      await _signalSessionJobs(session, ProcessSignal.sigkill);
    }
  }

  static Future<bool> _signalSessionJobs(
    int session,
    ProcessSignal signal,
  ) async {
    if (!Platform.isLinux) return false;
    var signalled = false;
    await for (final entity in Directory('/proc').list(followLinks: false)) {
      final pid = int.tryParse(entity.path.substring('/proc/'.length));
      if (pid == null || pid == session) continue;
      try {
        final stat = await File('/proc/$pid/stat').readAsString();
        final fields = stat.substring(stat.lastIndexOf(')') + 2).split(' ');
        if (fields.length > 3 && int.tryParse(fields[3]) == session) {
          signalled = Process.killPid(pid, signal) || signalled;
        }
      } on FileSystemException {
        // Processes can exit during directory traversal.
      }
    }
    return signalled;
  }

  Future<void> stop({bool exited = false}) {
    _generation++;
    _starting = false;
    final launch = _pendingStart;
    final pty = _pty;
    _pty = null;
    final subscription = _subscription;
    _subscription = null;

    _cleanup = _cleanup.then((_) async {
      if (subscription != null) await subscription.cancel();
      if (pty != null) await _stopSession(pty, exited: exited);
      if (launch != null) await launch;
    });
    return _cleanup;
  }

  Future<void> _restart({bool start = true}) async {
    final completion = stop();
    final generation = _generation;
    await completion;
    if (!mounted || generation != _generation) return;
    setState(() => _terminal = Terminal(maxLines: 10000));
    if (start) {
      await _begin();
    } else {
      _generation = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.repl ? 'REPL' : 'terminal';
    return Column(
      children: [
        SizedBox(
          height: 32,
          child: Row(
            children: [
              const SizedBox(width: 12),
              const Icon(Icons.terminal, size: 15),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.repl ? 'Flexx REPL' : 'Bash',
                  style: const TextStyle(fontSize: 11),
                ),
              ),
              IconButton(
                tooltip: 'Clear $label',
                onPressed: () => _terminal.write('\x1b[2J\x1b[3J\x1b[H'),
                icon: const Icon(Icons.delete_outline, size: 16),
              ),
              if (_pty != null) ...[
                IconButton(
                  tooltip: 'Interrupt $label (Ctrl+C)',
                  onPressed: () => _send(_pty!, Uint8List.fromList([3])),
                  icon: const Icon(Icons.stop, size: 16),
                ),
                IconButton(
                  tooltip: 'Close $label session',
                  onPressed: () {
                    unawaited(stop());
                    setState(() {});
                  },
                  icon: const Icon(Icons.close, size: 16),
                ),
              ],
              IconButton(
                tooltip: _pty == null ? 'Start $label' : 'Restart $label',
                onPressed: _starting ? null : _restart,
                icon: Icon(
                  _pty == null ? Icons.play_arrow : Icons.refresh,
                  size: 16,
                ),
              ),
            ],
          ),
        ),
        Expanded(child: ClipRect(child: TerminalView(_terminal))),
      ],
    );
  }

  @override
  void dispose() {
    unawaited(stop());
    super.dispose();
  }
}
