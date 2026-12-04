enum DebugState { idle, running, paused, completed, stopped, failed }

enum DebugMode { continuous, stepInto, stepOver, stepOut }

enum DebugPauseReason { entry, breakpoint, step, manual, exception }

class SourceLocation {
  final String file;
  final int line;
  final int column;

  const SourceLocation({
    required this.file,
    required this.line,
    this.column = 1,
  });

  bool sameLine(SourceLocation other) {
    return file == other.file && line == other.line;
  }

  Map<String, Object?> toJson() => {
    'file': file,
    'line': line,
    'column': column,
  };
}

class DebugBreakpoint {
  final String file;
  final int line;
  final bool enabled;

  const DebugBreakpoint({
    required this.file,
    required this.line,
    this.enabled = true,
  });

  bool matches(SourceLocation location) {
    return enabled && file == location.file && line == location.line;
  }

  Map<String, Object?> toJson() => {
    'file': file,
    'line': line,
    'enabled': enabled,
  };
}

class DebugFrame {
  final String function;
  final int instructionPointer;
  final SourceLocation? location;
  final Map<String, String> variables;

  DebugFrame({
    required this.function,
    required this.instructionPointer,
    required this.location,
    required Map<String, String> variables,
  }) : variables = Map.unmodifiable(variables);

  Map<String, Object?> toJson() => {
    'function': function,
    'instructionPointer': instructionPointer,
    'location': location?.toJson(),
    'variables': variables,
  };
}

class DebugSnapshot {
  final DebugState state;
  final DebugPauseReason? reason;
  final SourceLocation? location;
  final int instructionPointer;
  final List<DebugFrame> callStack;
  final List<String> operandStack;

  DebugSnapshot({
    required this.state,
    required this.reason,
    required this.location,
    required this.instructionPointer,
    required List<DebugFrame> callStack,
    required List<String> operandStack,
  }) : callStack = List.unmodifiable(callStack),
       operandStack = List.unmodifiable(operandStack);

  Map<String, Object?> toJson() => {
    'state': state.name,
    'reason': reason?.name,
    'location': location?.toJson(),
    'instructionPointer': instructionPointer,
    'callStack': callStack.map((frame) => frame.toJson()).toList(),
    'operandStack': operandStack,
  };
}
