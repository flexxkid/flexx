import 'package:flutter/foundation.dart';

import '../services/debugger_service.dart';

class DebuggerWorkspace extends ChangeNotifier {
  final StudioDebugger debugger;

  String? _executionFile;
  int? _executionLine;
  int? _executionColumn;

  bool _disposed = false;

  DebuggerWorkspace({StudioDebugger? debugger})
    : debugger = debugger ?? StudioDebugger(persistBreakpoints: true) {
    this.debugger.addListener(_synchronize);
  }

  String? get executionFile => _executionFile;

  int? get executionLine => _executionLine;

  int? get executionColumn => _executionColumn;

  bool get active => debugger.active;

  bool get paused => debugger.paused;

  bool get running => debugger.running;

  Set<int> breakpointsFor(String path) {
    return debugger.breakpoints[path] ?? const <int>{};
  }

  bool isExecutionLine(String path, int line) {
    return paused && _executionFile == path && _executionLine == line;
  }

  void toggleBreakpoint(String path, int line) {
    debugger.toggleBreakpoint(path, line);
  }

  void clearBreakpoints() {
    debugger.clearBreakpoints();
  }

  void _synchronize() {
    if (_disposed) return;

    final location = debugger.snapshot?['location'];

    if (debugger.paused && location is Map) {
      _executionFile = location['file'] is String
          ? location['file'] as String
          : null;

      _executionLine = location['line'] is int ? location['line'] as int : null;

      _executionColumn = location['column'] is int
          ? location['column'] as int
          : null;
    } else {
      _executionFile = null;
      _executionLine = null;
      _executionColumn = null;
    }

    notifyListeners();
  }

  Future<void> initialize() async {
    await debugger.restoreBreakpoints();
  }

  Future<void> stop() async {
    await debugger.stop();
  }

  @override
  void dispose() {
    _disposed = true;

    debugger.removeListener(_synchronize);
    debugger.dispose();

    super.dispose();
  }
}
