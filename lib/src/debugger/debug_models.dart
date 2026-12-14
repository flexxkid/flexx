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

  bool sameStatement(SourceLocation other) =>
      sameLine(other) && column == other.column;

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
  final List<String> parameters;

  DebugFrame({
    required this.function,
    required this.instructionPointer,
    required this.location,
    required Map<String, String> variables,
    this.parameters = const [],
  }) : variables = Map.unmodifiable(variables);

  Map<String, Object?> toJson() => {
    'function': function,
    'instructionPointer': instructionPointer,
    'location': location?.toJson(),
    'variables': variables,
    if (parameters.isNotEmpty) 'parameters': parameters,
  };
}

class DebugSnapshot {
  final DebugState state;
  final DebugPauseReason? reason;
  final SourceLocation? location;
  final int instructionPointer;
  final List<DebugFrame> callStack;
  final List<String> operandStack;
  final int omittedFrames;
  final int operandOffset;

  DebugSnapshot({
    required this.state,
    required this.reason,
    required this.location,
    required this.instructionPointer,
    required List<DebugFrame> callStack,
    required List<String> operandStack,
    this.omittedFrames = 0,
    this.operandOffset = 0,
  }) : callStack = List.unmodifiable(callStack),
       operandStack = List.unmodifiable(operandStack);

  Map<String, Object?> toJson() => {
    'state': state.name,
    'reason': reason?.name,
    'location': location?.toJson(),
    'instructionPointer': instructionPointer,
    'callStack': callStack.map((frame) => frame.toJson()).toList(),
    'operandStack': operandStack,
    if (omittedFrames != 0) 'omittedFrames': omittedFrames,
    if (operandOffset != 0) 'operandOffset': operandOffset,
  };
}
