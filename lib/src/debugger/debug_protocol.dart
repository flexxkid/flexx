import 'dart:convert';

import 'debug_controller.dart';
import 'debug_models.dart';

class DebugProtocol {
  final DebugController controller;

  DebugProtocol(this.controller);

  Map<String, Object?> handle(String input) {
    Object? requestId;
    Object? command;
    try {
      final decoded = jsonDecode(input);

      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Expected a JSON command object.');
      }

      command = decoded['command'];
      requestId = decoded['requestId'];

      switch (command) {
        case 'setBreakpoint':
          final file = _file(decoded);
          final line = _line(decoded);

          controller.addBreakpoint(DebugBreakpoint(file: file, line: line));
          break;

        case 'removeBreakpoint':
          controller.removeBreakpoint(_file(decoded), _line(decoded));
          break;

        case 'clearBreakpoints':
          controller.clearBreakpoints();
          break;

        case 'continue':
          controller.resume();
          break;

        case 'stepInto':
          controller.stepInto();
          break;

        case 'stepOver':
          controller.stepOver();
          break;

        case 'stepOut':
          controller.stepOut();
          break;

        case 'pause':
          controller.requestPause();
          break;

        case 'stop':
          controller.requestStop();
          break;

        case 'status':
          break;

        default:
          throw FormatException('Unknown debugger command: $command');
      }

      return {
        'event': 'response',
        'success': true,
        'requestId': decoded['requestId'],
        'command': command,
        'state': controller.state.name,
      };
    } catch (error) {
      return {
        'event': 'response',
        'success': false,
        'message': error.toString(),
        'requestId': ?requestId,
        'command': ?command,
      };
    }
  }

  String _file(Map<String, dynamic> data) {
    final file = data['file'];

    if (file is! String || file.isEmpty) {
      throw const FormatException('A valid source file is required.');
    }

    return file;
  }

  int _line(Map<String, dynamic> data) {
    final line = data['line'];

    if (line is! int || line < 1) {
      throw const FormatException('A positive line number is required.');
    }

    return line;
  }
}
