import 'diagnostic.dart';

class DiagnosticRenderer {
  static String render(
    FlexxDiagnostic diagnostic, {
    required String source,
    required String filename,
  }) {
    final lines = source.split('\n');
    final buffer = StringBuffer();

    buffer.writeln('error[${diagnostic.code}]: ${diagnostic.description}');

    buffer.writeln(' --> $filename:${diagnostic.line}:${diagnostic.column}');

    if (diagnostic.line >= 1 && diagnostic.line <= lines.length) {
      final text = lines[diagnostic.line - 1];
      final number = diagnostic.line.toString();
      final padding = ' ' * number.length;

      final index = (diagnostic.column - 1).clamp(0, text.length).toInt();

      final available = text.length - index;

      final markerLength = diagnostic.length
          .clamp(1, available > 0 ? available : 1)
          .toInt();

      final prefix = text.substring(0, index).replaceAll(RegExp(r'[^\t]'), ' ');

      buffer.writeln('$padding |');
      buffer.writeln('$number | $text');
      buffer.writeln('$padding | $prefix${'^' * markerLength}');
      buffer.writeln('$padding |');
    }

    buffer.write('Stage: ${diagnostic.stage.name}');

    return buffer.toString();
  }
}
