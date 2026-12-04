import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_pty/flutter_pty.dart';
import 'package:xterm/xterm.dart';

class StudioTerminal extends StatefulWidget {
  final String? workspace;
  final String? startupCommand;

  const StudioTerminal({super.key, required this.workspace, this.startupCommand,});

  @override
  State<StudioTerminal> createState() => _StudioTerminalState();
}

class _StudioTerminalState extends State<StudioTerminal> {
  late Terminal _terminal;

  Pty? _pty;
  StreamSubscription<String>? _subscription;

  @override
  void initState() {
    super.initState();

    _start();
  }

  void _start() {
    _terminal = Terminal(maxLines: 10000);

    try {
      final pty = Pty.start(
        '/bin/bash',
        arguments: ['-i'],
        workingDirectory:
            widget.workspace ??
            Platform.environment['HOME'] ??
            Directory.current.path,
        environment: {...Platform.environment, 'TERM': 'xterm-256color'},
      );

      _pty = pty;

      final command = widget.startupCommand;

      if (command != null) {
        pty.write(utf8.encode('$command\n'));
      }

      _subscription = pty.output
          .cast<List<int>>()
          .transform(const Utf8Decoder(allowMalformed: true))
          .listen((text) {
            _terminal.write(text);
          });

      _terminal.onOutput = (data) {
        pty.write(utf8.encode(data));
      };

      _terminal.onResize = (width, height, _, _) {
        if (width > 0 && height > 0) {
          pty.resize(height, width);
        }
      };

      pty.exitCode.then((code) {
        if (!mounted || !identical(_pty, pty)) return;

        _terminal.write('\r\n[Terminal exited with code $code]\r\n');
      });
    } catch (error) {
      _terminal.write('Unable to start terminal: $error\r\n');
    }
  }

  void _restart() {
    _subscription?.cancel();
    _pty?.kill(ProcessSignal.sigkill);

    setState(_start);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 30,
          child: Row(
            children: [
              const SizedBox(width: 12),
              const Icon(Icons.terminal, size: 15),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Bash', style: TextStyle(fontSize: 11)),
              ),
              IconButton(
                tooltip: 'Restart terminal',
                onPressed: _restart,
                icon: const Icon(Icons.refresh, size: 16),
              ),
            ],
          ),
        ),
        Expanded(child: TerminalView(_terminal)),
      ],
    );
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _pty?.kill(ProcessSignal.sigkill);

    super.dispose();
  }
}
