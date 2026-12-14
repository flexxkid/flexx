import 'package:flutter/services.dart';

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/services/debugger_service.dart';

class DebuggerPanel extends StatefulWidget {
  final String sourcePath;
  final StudioDebugger? session;
  final bool autoStart;
  final bool embedded;
  final VoidCallback? onClose;
  final VoidCallback? onHide;
  final VoidCallback? onRestart;

  const DebuggerPanel({
    super.key,
    required this.sourcePath,
    this.session,
    this.autoStart = true,
    this.embedded = false,
    this.onClose,
    this.onHide,
    this.onRestart,
  });

  @override
  State<DebuggerPanel> createState() => _DebuggerPanelState();
}

class _DebuggerPanelState extends State<DebuggerPanel> {
  late final StudioDebugger debugger;

  bool get _ownsDebugger => widget.session == null;

  final input = TextEditingController();

  final sourceScroll = ScrollController();

  String? displayedFile;
  List<String> sourceLines = [];

  int selectedFrame = 0;

  Map<String, dynamic>? previousSnapshot;
  int _sessionId = 0;

  @override
  void initState() {
    super.initState();

    debugger = widget.session ?? StudioDebugger(persistBreakpoints: true);

    debugger.addListener(_changed);

    _loadSource(widget.sourcePath);

    if (widget.autoStart) {
      unawaited(_initializeDebugger());
    }
  }

  void _closeDebugger() {
    if (widget.embedded) {
      widget.onClose?.call();
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _initializeDebugger() async {
    await debugger.restoreBreakpoints();

    if (!mounted) return;

    await debugger.start(widget.sourcePath);
  }

  void _debugCommand(String command) {
    if (debugger.canResume) {
      debugger.send(command);
    }
  }

  void _toggleCurrentBreakpoint() {
    final location = _selectedLocation;

    if (location is Map &&
        location['file'] is String &&
        location['line'] is int) {
      debugger.toggleBreakpoint(
        location['file'] as String,
        location['line'] as int,
      );
    }
  }

  int _sourceRequest = 0;

  Future<void> _loadSource(String path, [int? line]) async {
    final request = ++_sourceRequest;
    var filePath = path;
    var lines = ['Source file is unavailable.'];
    try {
      final file = File(path);
      filePath = await file.resolveSymbolicLinks();
      if (!path.toLowerCase().endsWith('.fxb') &&
          await file.length() <= 5 * 1024 * 1024) {
        lines = await file.readAsLines();
      }
    } on FileSystemException {
      // Keep the requested path visible when the source cannot be opened.
    }
    if (!mounted || request != _sourceRequest) return;
    setState(() {
      displayedFile = filePath;
      sourceLines = lines;
    });
    if (line != null) _scrollTo(line);
  }

  void _changed() {
    if (!mounted) return;

    final snapshot = debugger.snapshot;

    if (_sessionId != debugger.sessionId) {
      _sessionId = debugger.sessionId;
      input.clear();
      _sourceRequest++;
    }
    if (!identical(previousSnapshot, snapshot)) {
      previousSnapshot = snapshot;
      selectedFrame = 0;
      _navigateFrame();
    }
    setState(() {});
  }

  Map? get _selectedLocation {
    final currentFrames = frames;
    if (selectedFrame < currentFrames.length) {
      final location = currentFrames[selectedFrame]['location'];
      if (location is Map) return location;
    }
    final location = debugger.snapshot?['location'];
    return selectedFrame == 0 && location is Map ? location : null;
  }

  void _navigateFrame() {
    final location = _selectedLocation;
    if (location == null || location['file'] is! String) return;
    final file = location['file'] as String;
    final line = location['line'] is int ? location['line'] as int : null;
    if (file != displayedFile) {
      unawaited(_loadSource(file, line));
    } else {
      _sourceRequest++;
      if (line != null) _scrollTo(line);
    }
  }

  void _scrollTo(int line) {
    final request = _sourceRequest;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || request != _sourceRequest || !sourceScroll.hasClients) {
        return;
      }

      final target = ((line - 4) * 26.0)
          .clamp(0.0, sourceScroll.position.maxScrollExtent)
          .toDouble();

      sourceScroll.jumpTo(target);
    });
  }

  List<Map> get frames {
    final value = debugger.snapshot?['callStack'];

    return value is List ? value.whereType<Map>().toList() : [];
  }

  Map get variables {
    if (frames.isEmpty || selectedFrame >= frames.length) {
      return {};
    }

    final value = frames[selectedFrame]['variables'];

    return value is Map ? value : {};
  }

  Widget _control(
    IconData icon,
    String label,
    bool enabled,
    VoidCallback action,
  ) {
    return IconButton(
      onPressed: enabled ? action : null,
      tooltip: label,
      icon: Icon(icon, size: 19),
    );
  }

  Widget _toolbar() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _control(
            Icons.play_arrow,
            'Continue',
            debugger.canResume,
            () => debugger.send('continue'),
          ),
          _control(
            Icons.pause,
            'Pause',
            debugger.running,
            () => debugger.send('pause'),
          ),
          _control(
            Icons.arrow_downward,
            'Step Into',
            debugger.canResume,
            () => debugger.send('stepInto'),
          ),
          _control(
            Icons.arrow_forward,
            'Step Over',
            debugger.canResume,
            () => debugger.send('stepOver'),
          ),
          _control(
            Icons.arrow_upward,
            'Step Out',
            debugger.canResume,
            () => debugger.send('stepOut'),
          ),
          _control(
            Icons.stop,
            'Stop',
            debugger.canStop,
            () => unawaited(debugger.stop()),
          ),
          _control(Icons.restart_alt, 'Restart', debugger.canRestart, () {
            if (widget.onRestart case final restart?) {
              restart();
            } else {
              unawaited(debugger.restart(widget.sourcePath));
            }
          }),
          _control(
            Icons.clear_all,
            'Clear Breakpoints',
            debugger.breakpoints.isNotEmpty,
            debugger.clearBreakpoints,
          ),
        ],
      ),
    );
  }

  Widget _sourceView() {
    final location = _selectedLocation;

    final activeLine =
        (debugger.paused || debugger.state == 'failed') &&
            location != null &&
            location['file'] == displayedFile
        ? location['line']
        : null;

    final breakpoints = debugger.breakpoints[displayedFile] ?? <int>{};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 2),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          child: Text(
            displayedFile ?? widget.sourcePath,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.builder(
            controller: sourceScroll,
            itemExtent: 26,
            itemCount: sourceLines.length,
            itemBuilder: (context, index) {
              final line = index + 1;

              final isActive = activeLine == line;

              final marked = breakpoints.contains(line);
              final verified = displayedFile == null
                  ? null
                  : debugger.breakpointVerified(displayedFile!, line);

              return ColoredBox(
                color: isActive
                    ? Colors.amber.withValues(alpha: 0.16)
                    : Colors.transparent,
                child: Row(
                  children: [
                    InkWell(
                      onTap: () {
                        final file = displayedFile;

                        if (file != null) {
                          debugger.toggleBreakpoint(file, line);
                        }
                      },
                      child: SizedBox(
                        width: 30,
                        child: Icon(
                          marked && verified != false
                              ? Icons.circle
                              : isActive
                              ? Icons.arrow_right
                              : Icons.circle_outlined,
                          color: marked
                              ? Colors.redAccent
                              : isActive
                              ? Colors.amber
                              : Colors.grey,
                          size: 13,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 40,
                      child: Text(
                        '$line',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                        ),
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Text(
                          sourceLines[index],
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _variables() {
    final currentFrames = frames;
    final parameters = selectedFrame < currentFrames.length
        ? currentFrames[selectedFrame]['parameters']
        : null;
    return ListView(
      children: [
        for (final entry in variables.entries)
          ListTile(
            dense: true,
            title: Text(
              parameters is List && parameters.contains(entry.key)
                  ? '${entry.key} (parameter)'
                  : entry.key.toString(),
            ),
            subtitle: SelectableText(
              entry.value.toString(),
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        if (variables.isEmpty)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('No variables available.'),
          ),
      ],
    );
  }

  Widget _callStack() {
    final currentFrames = frames;
    final omitted = debugger.snapshot?['omittedFrames'] as int? ?? 0;
    return ListView.builder(
      itemCount: currentFrames.length + (omitted == 0 ? 0 : 1),
      itemBuilder: (context, index) {
        if (index == currentFrames.length) {
          return ListTile(
            dense: true,
            title: Text('$omitted older frames omitted'),
          );
        }
        final frame = currentFrames[index];

        final location = frame['location'];

        return ListTile(
          dense: true,
          selected: selectedFrame == index,
          leading: const Icon(Icons.account_tree_outlined, size: 18),
          title: Text('#$index  ${frame['function']}'),
          subtitle: Text(
            location is Map
                ? 'Line ${location['line']}'
                : 'Instruction '
                      '${frame['instructionPointer']}',
          ),
          onTap: () {
            setState(() => selectedFrame = index);
            _navigateFrame();
          },
        );
      },
    );
  }

  Widget _operandStack() {
    final values = debugger.snapshot?['operandStack'];
    final offset = debugger.snapshot?['operandOffset'] as int? ?? 0;

    return ListView(
      children: [
        if (offset > 0)
          ListTile(
            dense: true,
            title: Text('$offset earlier operands omitted'),
          ),
        if (values is List)
          for (var i = 0; i < values.length; i++)
            ListTile(
              dense: true,
              title: SelectableText('${i + offset}: ${values[i]}'),
            ),
      ],
    );
  }

  Widget _breakpoints() {
    return ListView(
      children: [
        for (final entry in debugger.breakpoints.entries)
          for (final line in entry.value)
            ListTile(
              dense: true,
              leading: const Icon(
                Icons.circle,
                color: Colors.redAccent,
                size: 13,
              ),
              title: Text(
                debugger.breakpointVerified(entry.key, line) == false
                    ? 'Line $line — no executable location'
                    : 'Line $line',
              ),
              subtitle: Text(entry.key, overflow: TextOverflow.ellipsis),
              trailing: IconButton(
                tooltip: 'Remove breakpoint',
                icon: const Icon(Icons.close),
                onPressed: () {
                  debugger.toggleBreakpoint(entry.key, line);
                },
              ),
            ),
      ],
    );
  }

  Widget _inspectionPanel() {
    return DefaultTabController(
      length: 4,
      child: Column(
        children: [
          const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'Variables'),
              Tab(text: 'Call Stack'),
              Tab(text: 'Operands'),
              Tab(text: 'Breakpoints'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _variables(),
                _callStack(),
                _operandStack(),
                _breakpoints(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _sendInput() {
    if (debugger.sendInput(input.text)) input.clear();
  }

  Widget _outputPanel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                debugger.waitingForInput ? 'WAITING FOR INPUT' : 'DEBUG OUTPUT',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
            if (debugger.outputTruncated) const Text('Earlier output omitted'),
            IconButton(
              tooltip: 'Clear debug output',
              onPressed: debugger.output.isEmpty ? null : debugger.clearOutput,
              icon: const Icon(Icons.delete_outline, size: 16),
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints.tightFor(width: 36, height: 28),
            ),
          ],
        ),
        Expanded(
          child: SingleChildScrollView(
            reverse: true,
            padding: const EdgeInsets.all(12),
            child: SelectableText(
              debugger.output,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          child: TextField(
            controller: input,
            enabled: debugger.canSendInput,
            onSubmitted: (_) => _sendInput(),
            inputFormatters: [LengthLimitingTextInputFormatter(65536)],
            decoration: InputDecoration(
              hintText: 'Enter program input',
              isDense: true,
              suffixIcon: IconButton(
                tooltip: 'Send debug input',
                onPressed: debugger.canSendInput ? _sendInput : null,
                icon: const Icon(Icons.send),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = LayoutBuilder(
      builder: (context, viewport) => Column(
        children: [
          ListTile(
            dense: true,
            leading: const Icon(Icons.bug_report_outlined),
            title: const Text('Flexx Debugger'),
            subtitle: Text('Session: ${debugger.state}'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.onHide != null)
                  IconButton(
                    tooltip: 'Hide debugger',
                    icon: const Icon(Icons.visibility_off_outlined),
                    onPressed: widget.onHide,
                  ),
                IconButton(
                  tooltip: 'Close debugger',
                  icon: const Icon(Icons.close),
                  onPressed: _closeDebugger,
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          _toolbar(),
          const Divider(height: 1),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final stacked =
                    constraints.maxWidth < 600 && constraints.maxHeight >= 300;
                return Flex(
                  direction: stacked ? Axis.vertical : Axis.horizontal,
                  children: [
                    Expanded(flex: 3, child: _sourceView()),
                    if (stacked)
                      const Divider(height: 1)
                    else
                      const VerticalDivider(width: 1),
                    Expanded(flex: 2, child: _inspectionPanel()),
                  ],
                );
              },
            ),
          ),
          const Divider(height: 1),
          SizedBox(
            height: (viewport.maxHeight * 0.36).clamp(80.0, 180.0),
            child: _outputPanel(),
          ),
        ],
      ),
    );

    final keyboardContent = CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.f5): () =>
            _debugCommand('continue'),
        const SingleActivator(LogicalKeyboardKey.f6): () {
          if (debugger.running) {
            debugger.send('pause');
          } else {
            _debugCommand('continue');
          }
        },

        const SingleActivator(LogicalKeyboardKey.f9): _toggleCurrentBreakpoint,

        const SingleActivator(LogicalKeyboardKey.f10): () =>
            _debugCommand('stepOver'),

        const SingleActivator(LogicalKeyboardKey.f11): () =>
            _debugCommand('stepInto'),

        const SingleActivator(LogicalKeyboardKey.f11, shift: true): () =>
            _debugCommand('stepOut'),

        const SingleActivator(LogicalKeyboardKey.f5, shift: true): () =>
            unawaited(debugger.stop()),
      },
      child: Focus(autofocus: true, child: content),
    );

    return widget.embedded
        ? Material(child: keyboardContent)
        : Dialog.fullscreen(child: keyboardContent);
  }

  @override
  void dispose() {
    debugger.removeListener(_changed);

    if (_ownsDebugger) {
      debugger.dispose();
    }

    input.dispose();
    sourceScroll.dispose();

    super.dispose();
  }
}
