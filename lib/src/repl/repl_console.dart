import 'dart:io';

import 'input_tracker.dart';
import 'repl_session.dart';

class ReplConsole {
  static const help = '''
Flexx Interactive Console

Commands:
  :help       Display available commands.
  :reset      Clear variables and functions.
  :clear      Clear the terminal screen.
  :exit       Exit the interactive console.

Examples:
  let value = 25;
  print sqrt(value);
  mean([10, 20, 30])
''';

  void run() {
    final session = ReplSession(
      onPrint: stdout.writeln,
      onInput: (prompt) {
        stdout.write(prompt);
        return stdin.readLineSync();
      },
    );

    stdout.writeln('Flexx Interactive Console');
    stdout.writeln('Type :help for available commands.');
    stdout.writeln();

    final buffer = StringBuffer();

    while (true) {
      stdout.write(buffer.isEmpty ? 'flexx> ' : '   ... ');

      final line = stdin.readLineSync();

      if (line == null) {
        stdout.writeln();
        break;
      }

      final trimmed = line.trim();

      if (buffer.isEmpty) {
        switch (trimmed) {
          case ':exit':
          case ':quit':
            return;

          case ':help':
            stdout.writeln(help);
            continue;

          case ':reset':
            session.reset();
            stdout.writeln('Session cleared.');
            continue;

          case ':clear':
            stdout.write('\x1B[2J\x1B[H');
            continue;
        }
      }

      buffer.writeln(line);

      if (!InputTracker.isComplete(buffer.toString())) {
        continue;
      }

      final source = buffer.toString().trim();

      buffer.clear();

      if (source.isEmpty) continue;

      try {
        session.execute(_prepare(source));
      } catch (error) {
        stderr.writeln('Error: $error');
      }
    }
  }

  String _prepare(String source) {
    if (source.endsWith(';') ||
        source.endsWith('}') ||
        ReplSession.isProgram(source)) {
      return source;
    }

    final statement = RegExp(r'^(let|const|print|return|import|export)\b');

    if (statement.hasMatch(source)) {
      return '$source;';
    }

    return 'print $source;';
  }
}
