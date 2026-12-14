import 'debug_models.dart';

class DebugController {
  DebugState _state = DebugState.idle;
  DebugMode _mode = DebugMode.continuous;

  DebugPauseReason? _reason;

  final List<DebugBreakpoint> _breakpoints = [];

  SourceLocation? _previousLocation;

  int _previousDepth = 0;
  int? _previousAddress;

  SourceLocation? _pausedLocation;
  int _pausedDepth = 0;

  bool _pauseRequested = false;
  bool _stopRequested = false;
  bool _pauseOnEntry = false;

  DebugState get state => _state;
  DebugMode get mode => _mode;
  DebugPauseReason? get reason => _reason;

  bool get isPaused => _state == DebugState.paused;

  bool get stopRequested => _stopRequested;

  List<DebugBreakpoint> get breakpoints => List.unmodifiable(_breakpoints);

  void start({bool pauseOnEntry = false}) {
    if (_state == DebugState.running || _state == DebugState.paused) {
      throw StateError('A debugging session is already active.');
    }

    _state = DebugState.running;
    _mode = DebugMode.continuous;
    _reason = null;

    _previousLocation = null;
    _previousDepth = 0;
    _previousAddress = null;

    _pausedLocation = null;
    _pausedDepth = 0;

    _pauseRequested = false;
    _stopRequested = false;
    _pauseOnEntry = pauseOnEntry;
  }

  void addBreakpoint(DebugBreakpoint breakpoint) {
    if (breakpoint.line < 1) {
      throw ArgumentError('Breakpoint line must be positive.');
    }

    removeBreakpoint(breakpoint.file, breakpoint.line);

    _breakpoints.add(breakpoint);
  }

  void removeBreakpoint(String file, int line) {
    _breakpoints.removeWhere(
      (breakpoint) => breakpoint.file == file && breakpoint.line == line,
    );
  }

  void clearBreakpoints() {
    _breakpoints.clear();
  }

  void requestPause() {
    if (_state == DebugState.running) {
      _pauseRequested = true;
    }
  }

  void requestStop() {
    if (_state == DebugState.running || _state == DebugState.paused) {
      _stopRequested = true;
      _state = DebugState.stopped;
      _reason = null;
    }
  }

  void resume() {
    _resume(DebugMode.continuous);
  }

  void stepInto() {
    _resume(DebugMode.stepInto);
  }

  void stepOver() {
    _resume(DebugMode.stepOver);
  }

  void stepOut() {
    _resume(DebugMode.stepOut);
  }

  void _resume(DebugMode mode) {
    if (_state != DebugState.paused) {
      throw StateError('Execution must be paused before resuming.');
    }

    _mode = mode;
    _state = DebugState.running;
    _reason = null;
    _pauseRequested = false;
  }

  bool beforeInstruction({
    required SourceLocation? location,
    required int callDepth,
    int? instructionAddress,
  }) {
    if (_state == DebugState.paused) {
      return true;
    }

    if (_state != DebugState.running || _stopRequested) {
      return false;
    }

    final revisited =
        instructionAddress != null &&
        _previousAddress != null &&
        callDepth == _previousDepth &&
        instructionAddress < _previousAddress!;

    final changedLocation =
        location != null &&
        (_previousLocation == null ||
            !location.sameLine(_previousLocation!) ||
            callDepth != _previousDepth ||
            revisited);

    final changedSincePause =
        location != null &&
        (_pausedLocation == null ||
            !location.sameStatement(_pausedLocation!) ||
            callDepth != _pausedDepth ||
            revisited);

    _previousAddress = instructionAddress;

    if (location != null) {
      _previousLocation = location;
      _previousDepth = callDepth;
    }

    if (_pauseRequested) {
      _pauseRequested = false;

      return _pause(DebugPauseReason.manual, location, callDepth);
    }

    if (_pauseOnEntry && location != null) {
      _pauseOnEntry = false;

      return _pause(DebugPauseReason.entry, location, callDepth);
    }

    final returningToStepOverLine =
        _mode == DebugMode.stepOver &&
        location != null &&
        _pausedLocation != null &&
        location.sameStatement(_pausedLocation!) &&
        callDepth == _pausedDepth &&
        !revisited;

    if (location != null && changedLocation && !returningToStepOverLine) {
      for (final breakpoint in _breakpoints) {
        if (breakpoint.matches(location)) {
          return _pause(DebugPauseReason.breakpoint, location, callDepth);
        }
      }
    }

    if (location == null) return false;

    final shouldStep = switch (_mode) {
      DebugMode.continuous => false,
      DebugMode.stepInto => changedSincePause,
      DebugMode.stepOver => changedSincePause && callDepth <= _pausedDepth,
      DebugMode.stepOut => callDepth < _pausedDepth,
    };

    if (shouldStep) {
      return _pause(DebugPauseReason.step, location, callDepth);
    }

    return false;
  }

  bool _pause(
    DebugPauseReason reason,
    SourceLocation? location,
    int callDepth,
  ) {
    _state = DebugState.paused;
    _reason = reason;
    _pausedLocation = location;
    _pausedDepth = callDepth;

    return true;
  }

  void complete() {
    if (_state == DebugState.running) {
      _state = DebugState.completed;
      _reason = null;
    }
  }

  void fail() {
    if (_state == DebugState.running || _state == DebugState.paused) {
      _state = DebugState.failed;
      _reason = DebugPauseReason.exception;
    }
  }
}
