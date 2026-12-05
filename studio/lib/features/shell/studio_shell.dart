import '../optimizer/optimization_dialog.dart';
import '../../core/models/debugger_workspace.dart';
import '../debugger/debugger_panel.dart';

import 'dart:async';

import 'package:window_manager/legacy.dart';

import '../../core/settings/studio_preferences.dart';
import '../editor/completion_engine.dart';
import '../editor/completion_dialog.dart';
import '../editor/document_search.dart';
import '../editor/search_dialog.dart';

import '../../core/services/native_dialog_service.dart';
import '../../core/models/compiler_diagnostic.dart';
import '../compiler/output_panel.dart';
import '../diagnostics/problems_panel.dart';
import '../terminal/studio_terminal.dart';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models/editor_document.dart';
import '../../core/services/compiler_service.dart';
import '../../core/services/workspace_service.dart';
import '../../core/theme/studio_theme.dart';
import '../editor/code_editor.dart';
import '../editor/editor_tabs.dart';
import '../explorer/file_explorer.dart';

enum _CloseDecision { save, discard, cancel }

class StudioShell extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool detectCompiler;

  const StudioShell({
    super.key,
    required this.onToggleTheme,
    this.detectCompiler = true,
  });

  @override
  State<StudioShell> createState() => _StudioShellState();
}

class _StudioShellState extends State<StudioShell> with WindowListener {
  late final StudioPreferences _preferences = StudioPreferences();

  Timer? _sessionTimer;

  double _editorFontSize = 14;

  bool _restoringSession = false;
  bool _closingApplication = false;

  final List<EditorDocument> _documents = [];

  final CompilerSession _compilerSession = CompilerSession();

  List<CompilerDiagnostic> _diagnostics = [];

  String _output = '';
  String _bytecode = '';
  String _operationStatus = 'Ready';

  bool _executing = false;
  bool _acceptingInput = false;
  bool _checked = false;

  EditorDocument? _active;

  String? _workspace;
  String _compiler = 'Detecting compiler...';

  bool _showExplorer = true;
  bool _showPanel = true;

  double _explorerWidth = 250;
  double _panelHeight = 185;

  int _revision = 0;
  int _panelIndex = 0;

  final List<String> _messages = [
    'Flexx Studio initialized.',
    'Open a workspace to begin development.',
  ];

  static const _panels = ['TERMINAL', 'OUTPUT', 'PROBLEMS', 'BYTECODE', 'REPL'];

  @override
  void initState() {
    super.initState();

    _debugWorkspace.addListener(_debugWorkspaceChanged);

    if (widget.detectCompiler) {
      _debugWorkspace.initialize();
    }

    if (widget.detectCompiler) {
      _detectCompiler();

      windowManager.addListener(this);

      _restoreSession();
    } else {
      _compiler = 'Compiler detection disabled';
    }
  }

  Future<void> _detectCompiler() async {
    final version = await CompilerService.detect();

    if (!mounted) return;

    setState(() {
      _compiler = version ?? 'Compiler not found';
      _messages.add(
        version == null
            ? 'Compiler not found. Install Flexx before running programs.'
            : '$version detected successfully.',
      );
    });
  }

  Future<void> _restoreSession() async {
    _restoringSession = true;

    try {
      final workspace = await _preferences.workspace();
      final files = await _preferences.openFiles();
      final active = await _preferences.activeFile();
      final fontSize = await _preferences.fontSize();

      if (!mounted) return;

      setState(() {
        _editorFontSize = fontSize;

        if (workspace != null && Directory(workspace).existsSync()) {
          _workspace = workspace;
        }
      });

      for (final path in files) {
        if (!mounted) return;

        if (File(path).existsSync()) {
          await _openFile(path);
        }
      }

      if (!mounted) return;

      if (active != null) {
        for (final document in _documents) {
          if (document.path == active) {
            setState(() {
              _active = document;
            });
            break;
          }
        }
      }
    } catch (error) {
      _error(error);
    } finally {
      _restoringSession = false;
    }
  }

  Future<void> _persistSession() async {
    if (!widget.detectCompiler || _restoringSession) {
      return;
    }

    try {
      await _preferences.saveSession(
        workspace: _workspace,
        files: _documents.map((document) {
          return document.path;
        }).toList(),
        activeFile: _active?.path,
      );
    } catch (error) {
      debugPrint('Unable to save Studio session: $error');
    }
  }

  void _scheduleSessionSave() {
    if (!widget.detectCompiler || _restoringSession) {
      return;
    }

    _sessionTimer?.cancel();

    _sessionTimer = Timer(const Duration(milliseconds: 300), _persistSession);
  }

  Future<void> _recentWorkspaces() async {
    try {
      final recent = await _preferences.recentWorkspaces();

      if (!mounted) return;

      final valid = recent.where((path) {
        return Directory(path).existsSync();
      }).toList();

      final selected = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Recent workspaces'),
          children: [
            if (valid.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('No recent workspaces.'),
              ),
            for (final path in valid)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, path),
                child: Text(path),
              ),
          ],
        ),
      );

      if (selected == null || !mounted) return;

      setState(() {
        _workspace = selected;
        _showExplorer = true;
        _revision++;
      });

      await _preferences.rememberWorkspace(selected);

      _scheduleSessionSave();
    } catch (error) {
      _error(error);
    }
  }

  Future<void> _autocomplete() async {
    if (_debugSource != null || _executing) return;

    final document = _active;

    if (document == null || !document.name.endsWith('.flexx')) {
      return;
    }

    final controller = document.controller;

    final offset = controller.selection.extentOffset
        .clamp(0, controller.text.length)
        .toInt();

    final source = controller.text;

    final prefix = CompletionEngine.prefix(source, offset);

    final selected = await showCompletionDialog(
      context,
      CompletionEngine.suggestions(source, offset),
    );

    if (selected == null ||
        !mounted ||
        _debugSource != null ||
        _executing ||
        !_documents.contains(document) ||
        controller.text != source) {
      return;
    }

    final start = offset - prefix.length;

    controller.value = TextEditingValue(
      text: source.replaceRange(start, offset, selected.name),
      selection: TextSelection.collapsed(offset: start + selected.name.length),
    );
  }

  Future<void> _search({bool replaceMode = false}) async {
    if (replaceMode && (_debugSource != null || _executing)) {
      return;
    }

    final document = _active;

    if (document == null) return;

    await showDialog<void>(
      context: context,
      builder: (_) =>
          SearchDialog(document: document, replaceMode: replaceMode),
    );
  }

  Future<void> _goToLine() async {
    final document = _active;

    if (document == null) return;

    final value = await _prompt(
      title: 'Go to line',
      label: 'Line number (1-${document.lineCount})',
      initial: '${document.line}',
    );

    if (value == null || !mounted || !_documents.contains(document)) {
      return;
    }

    final line = int.tryParse(value);

    if (line == null || line < 1 || line > document.lineCount) {
      _error('Invalid line number.');
      return;
    }

    document.controller.selection = TextSelection.collapsed(
      offset: DocumentSearch.lineOffset(document.controller.text, line),
    );
  }

  void _changeFontSize(double value) {
    setState(() {
      _editorFontSize = value.clamp(10.0, 28.0).toDouble();
    });

    if (widget.detectCompiler) {
      _preferences.setFontSize(_editorFontSize).catchError((Object error) {
        debugPrint('Unable to save editor font: $error');
      });
    }
  }

  Future<void> _settings() async {
    await showDialog<void>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, refresh) {
            return AlertDialog(
              title: const Text('Studio settings'),
              content: SizedBox(
                width: 450,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Editor font size: '
                      '${_editorFontSize.toInt()} px',
                    ),
                    Slider(
                      min: 10,
                      max: 28,
                      divisions: 18,
                      value: _editorFontSize,
                      onChanged: (value) {
                        _changeFontSize(value);
                        refresh(() {});
                      },
                    ),
                    const Divider(),
                    ListTile(
                      leading: const Icon(Icons.contrast),
                      title: const Text('Switch appearance'),
                      onTap: widget.onToggleTheme,
                    ),
                    ListTile(
                      leading: const Icon(Icons.restore),
                      title: const Text('Reset editor font'),
                      onTap: () {
                        _changeFontSize(14);
                        refresh(() {});
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Done'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Future<void> onWindowClose() async {
    if (_closingApplication || !mounted) return;

    if (_documents.any((document) => document.isSaving)) {
      _message('Wait for the current save operation to finish.');
      return;
    }

    _closingApplication = true;

    try {
      final dirty = _documents.where((document) => document.isDirty).toList();

      if (dirty.isNotEmpty || _executing || _debugWorkspace.active) {
        final decision = await showDialog<_CloseDecision>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Close Flexx Studio?'),
            content: Text(
              '${dirty.length} unsaved document(s).'
              '${_executing ? "\nA compiler operation is active." : ""}',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, _CloseDecision.cancel),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, _CloseDecision.discard),
                child: const Text('Discard and close'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, _CloseDecision.save),
                child: const Text('Save all and close'),
              ),
            ],
          ),
        );

        if (decision == null || decision == _CloseDecision.cancel) {
          return;
        }

        if (decision == _CloseDecision.save) {
          for (final document in dirty) {
            if (!await _saveDocument(document)) {
              return;
            }
          }
        }
      }

      _sessionTimer?.cancel();

      await _persistSession();

      if (_debugWorkspace.active) {
        await _debugWorkspace.stop();
      }

      await _compilerSession.stop();

      await windowManager.destroy();
    } finally {
      _closingApplication = false;
    }
  }

  void _changed() {
    if (mounted) {
      setState(() {});
    }
  }

  void _message(String message) {
    if (!mounted) return;

    setState(() {
      _messages.add(message);
    });
  }

  void _error(Object error) {
    _message('Error: $error');

    if (!mounted) return;

    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(error.toString())));
  }

  Future<String?> _prompt({
    required String title,
    required String label,
    String initial = '',
  }) async {
    final controller = TextEditingController(text: initial);

    try {
      return await showDialog<String>(
        context: context,
        builder: (dialogContext) {
          void submit() {
            Navigator.pop(dialogContext, controller.text.trim());
          }

          return AlertDialog(
            title: Text(title),
            content: SizedBox(
              width: 520,
              child: TextField(
                controller: controller,
                autofocus: true,
                onSubmitted: (_) => submit(),
                decoration: InputDecoration(
                  labelText: label,
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              FilledButton(onPressed: submit, child: const Text('Confirm')),
            ],
          );
        },
      );
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        controller.dispose();
      });
    }
  }

  Future<void> _openWorkspace() async {
    try {
      final path = await NativeDialogService.selectWorkspace(
        directory: _workspace,
      );

      if (path == null || !mounted) return;

      final canonical = await Directory(path).resolveSymbolicLinks();

      if (!mounted) return;

      setState(() {
        _workspace = canonical;
        _showExplorer = true;
        _revision++;
        _messages.add('Workspace opened: $canonical');
      });

      if (widget.detectCompiler) {
        await _preferences.rememberWorkspace(canonical);
      }

      _scheduleSessionSave();
    } catch (error) {
      _error(error);
    }
  }

  Future<void> _openFilePrompt() async {
    try {
      final files = await NativeDialogService.selectFiles(
        directory: _active == null
            ? _workspace
            : File(_active!.path).parent.path,
      );

      if (!mounted) return;

      for (final path in files) {
        await _openFile(path);
      }
    } catch (error) {
      _error(error);
    }
  }

  Future<void> _openFile(String path) async {
    try {
      final file = File(path);

      if (!await file.exists()) {
        throw StateError('File does not exist: $path');
      }

      final canonical = await file.resolveSymbolicLinks();

      if (!mounted) return;

      for (final document in _documents) {
        if (document.path == canonical) {
          setState(() {
            _active = document;
          });

          _scheduleSessionSave();

          return;
        }
      }

      if (await file.length() > 5 * 1024 * 1024) {
        throw StateError(
          'Files larger than 5 MB are not supported by this editor.',
        );
      }

      final content = await file.readAsString();

      if (!mounted) return;

      final document = EditorDocument(path: canonical, content: content);

      document.controller.addListener(_changed);

      setState(() {
        _documents.add(document);
        _active = document;
      });

      _scheduleSessionSave();
    } catch (error) {
      _error(error);
    }
  }

  Future<void> _newFile([String? directory]) async {
    try {
      final destination = await NativeDialogService.saveLocation(
        directory: directory ?? _workspace,
        filename: 'main.flexx',
      );

      if (destination == null || !mounted) return;

      final path = destination.endsWith('.flexx')
          ? destination
          : '$destination.flexx';

      final file = File(path);

      if (await file.exists()) {
        throw StateError('A file already exists at this location.');
      }

      await file.writeAsString('Flexx {\n\n}\n');

      if (!mounted) return;

      setState(() {
        _revision++;
      });

      await _openFile(file.path);

      _message('Created: ${file.path}');
    } catch (error) {
      _error(error);
    }
  }

  Future<void> _newFolder(String directory) async {
    final name = await _prompt(
      title: 'Create new folder',
      label: 'Folder name',
    );

    if (name == null || name.isEmpty || !mounted) return;

    try {
      final folder = WorkspaceService.createFolder(directory, name);

      setState(() {
        _revision++;
      });

      _message('Created: ${folder.path}');
    } catch (error) {
      _error(error);
    }
  }

  Future<bool> _saveDocument(EditorDocument document) async {
    if (document.isSaving || _debugSource != null) {
      return false;
    }

    try {
      await document.save();

      if (mounted) {
        setState(() {
          _messages.add('Saved: ${document.name}');
        });
      }

      return true;
    } catch (error) {
      _error(error);
      return false;
    }
  }

  Future<void> _saveActive() async {
    final document = _active;

    if (document != null) {
      await _saveDocument(document);
    }
  }

  Future<void> _saveAs() async {
    final document = _active;

    if (document == null ||
        document.isSaving ||
        _executing ||
        _debugSource != null) {
      return;
    }

    try {
      final destination = await NativeDialogService.saveLocation(
        directory: File(document.path).parent.path,
        filename: document.name,
      );

      if (destination == null || !mounted || !_documents.contains(document)) {
        return;
      }

      final target = File(destination);

      final canonical = await target.exists()
          ? await target.resolveSymbolicLinks()
          : target.absolute.path;

      for (final other in _documents) {
        if (!identical(other, document) && other.path == canonical) {
          throw StateError('The destination is already open in another tab.');
        }
      }

      await document.saveAs(destination);

      if (!mounted) return;

      setState(() {
        _revision++;
        _messages.add('Saved as: ${document.path}');
      });

      _scheduleSessionSave();
    } catch (error) {
      _error(error);
    }
  }

  Future<void> _revealWorkspace() async {
    final directory =
        _workspace ??
        (_active == null ? null : File(_active!.path).parent.path);

    if (directory == null) return;

    try {
      await NativeDialogService.revealDirectory(directory);
    } catch (error) {
      _error(error);
    }
  }

  Future<void> _saveAll() async {
    for (final document in List.of(_documents)) {
      if (document.isDirty) {
        if (!await _saveDocument(document)) return;
      }
    }
  }

  Future<void> _closeDocument(EditorDocument document) async {
    if (document.isSaving || _executing || _debugSource != null) {
      return;
    }

    if (document.isDirty) {
      final decision = await showDialog<_CloseDecision>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Unsaved changes'),
          content: Text('Save changes to ${document.name} before closing?'),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, _CloseDecision.cancel),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, _CloseDecision.discard),
              child: const Text('Discard'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, _CloseDecision.save),
              child: const Text('Save'),
            ),
          ],
        ),
      );

      if (decision == null || decision == _CloseDecision.cancel) {
        return;
      }

      if (decision == _CloseDecision.save) {
        if (!await _saveDocument(document) || document.isDirty) {
          return;
        }
      }
    }

    if (!mounted || !_documents.contains(document)) return;

    final index = _documents.indexOf(document);

    setState(() {
      _documents.remove(document);

      if (identical(_active, document)) {
        _active = _documents.isEmpty
            ? null
            : _documents[index.clamp(0, _documents.length - 1).toInt()];
      }
    });

    _scheduleSessionSave();

    document.controller.removeListener(_changed);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      document.dispose();
    });
  }

  void _closeActive() {
    final document = _active;

    if (document != null) {
      _closeDocument(document);
    }
  }

  bool get _canCompile => _debugSource == null && _canCompileWithoutDebugger;

  bool get _canCompileWithoutDebugger {
    final document = _active;

    return !_executing &&
        document != null &&
        (document.name.endsWith('.flexx') || document.name.endsWith('.fxb'));
  }

  void _appendOutput(String text) {
    if (!mounted) return;

    setState(() {
      _output += text;

      // Bound the retained process output.
      if (_output.length > 500000) {
        _output = _output.substring(_output.length - 500000);
      }
    });
  }

  Future<bool> _saveForExecution() async {
    for (final document in List.of(_documents)) {
      if (document.isDirty) {
        if (!await _saveDocument(document) || document.isDirty) {
          return false;
        }
      }
    }

    return true;
  }

  Future<void> _compilerOperation(String command, {String? outputPath}) async {
    if (!_canCompile) return;

    final document = _active!;

    setState(() {
      _executing = true;
      _acceptingInput = false;
      _showPanel = true;
      _panelIndex = 1;
      _operationStatus = 'Preparing $command...';
      _output = '';
    });

    try {
      if (!await _saveForExecution() || !mounted) {
        return;
      }

      final directory = File(document.path).parent.path;

      final isArtifact = document.path.endsWith('.fxb');

      if (command == 'build' && isArtifact) {
        throw StateError('Build requires a Flexx source file.');
      }

      if (command != 'inspect') {
        final diagnosticBuffer = StringBuffer();
        final diagnosticErrors = StringBuffer();

        final checkStatus = await _compilerSession.execute(
          arguments: ['check', document.path, '--json'],
          workingDirectory: directory,
          onOutput: diagnosticBuffer.write,
          onError: diagnosticErrors.write,
        );

        if (!mounted) return;

        if (_compilerSession.wasStopped) {
          setState(() {
            _operationStatus = 'Stopped';
          });

          return;
        }

        final diagnostics = CompilerDiagnostic.parse(
          diagnosticBuffer.toString(),
        );

        setState(() {
          _diagnostics = diagnostics;
          _checked = checkStatus == 0;
        });

        if (checkStatus != 0) {
          setState(() {
            _panelIndex = 2;
            _operationStatus = 'Validation failed';
          });

          _appendOutput(
            'Compiler validation failed.\n'
            '${diagnosticErrors.toString()}',
          );

          return;
        }
      }

      if (command == 'check') {
        setState(() {
          _operationStatus = 'Validation successful';
          _panelIndex = 2;
        });

        return;
      }

      final arguments = <String>[command, document.path];

      if (command == 'build') {
        final outputName = document.name.replaceFirst(
          RegExp(r'\.flexx$'),
          '.fxb',
        );

        final destination =
            outputPath ?? '${_workspace ?? directory}/build/$outputName';

        final output = File(destination);

        await output.parent.create(recursive: true);

        arguments.addAll(['-o', output.absolute.path]);
      }

      if (!mounted) return;

      setState(() {
        _operationStatus = command == 'run' ? 'Running' : 'Executing $command';

        _acceptingInput = command == 'run';
      });

      _appendOutput('\$ flexx ${arguments.join(' ')}\n\n');

      final inspection = StringBuffer();

      final status = await _compilerSession.execute(
        arguments: arguments,
        workingDirectory: directory,
        onOutput: (text) {
          if (command == 'inspect' && inspection.length < 500000) {
            final remaining = 500000 - inspection.length;

            inspection.write(
              text.length <= remaining ? text : text.substring(0, remaining),
            );
          }

          _appendOutput(text);
        },
        onError: _appendOutput,
      );

      if (!mounted) return;

      final stopped = _compilerSession.wasStopped;

      _appendOutput('\n[Process exited with code $status]\n');

      setState(() {
        _operationStatus = stopped
            ? 'Stopped'
            : status == 0
            ? 'Successful'
            : 'Failed ($status)';

        if (command == 'inspect' && status == 0) {
          _bytecode = inspection.toString();
          _panelIndex = 3;
        }

        if (command == 'build' && status == 0) {
          _revision++;
        }
      });
    } catch (error) {
      if (!mounted) return;

      _appendOutput('\nError: $error\n');

      setState(() {
        _operationStatus = 'Failed';
      });
    } finally {
      if (mounted) {
        setState(() {
          _executing = false;
          _acceptingInput = false;
        });
      }
    }
  }

  Future<void> _buildAs() async {
    final document = _active;

    if (!_canCompile || document == null || !document.name.endsWith('.flexx')) {
      return;
    }

    try {
      final destination = await NativeDialogService.saveLocation(
        directory: _workspace ?? File(document.path).parent.path,
        filename: document.name.replaceFirst(RegExp(r'\.flexx$'), '.fxb'),
      );

      if (destination == null || !mounted || !identical(document, _active)) {
        return;
      }

      final output = destination.endsWith('.fxb')
          ? destination
          : '$destination.fxb';

      if (output != destination && await File(output).exists()) {
        throw StateError('The generated artifact destination already exists.');
      }

      await _compilerOperation('build', outputPath: output);
    } catch (error) {
      _error(error);
    }
  }

  Future<void> _stopExecution() async {
    await _compilerSession.stop();
  }

  void _sendProgramInput(String text) {
    try {
      _compilerSession.sendInput(text);
      _appendOutput('$text\n');
    } catch (error) {
      _error(error);
    }
  }

  Future<void> _selectDiagnostic(CompilerDiagnostic diagnostic) async {
    if (diagnostic.file.isEmpty) return;

    await _openFile(diagnostic.file);

    final document = _active;

    if (!mounted || document == null) return;

    final lines = document.controller.text.split('\n');

    final line = diagnostic.line.clamp(1, lines.length).toInt();

    var offset = 0;

    for (var index = 0; index < line - 1; index++) {
      offset += lines[index].length + 1;
    }

    offset += (diagnostic.column - 1).clamp(0, lines[line - 1].length).toInt();

    document.controller.selection = TextSelection.collapsed(offset: offset);
  }

  final _debugWorkspace = DebuggerWorkspace();

  String? _debugSource;

  String? _lastDebugLocation;

  int _debugNavigationRevision = 0;

  void _debugWorkspaceChanged() {
    if (!mounted) return;

    setState(() {});

    final file = _debugWorkspace.executionFile;
    final line = _debugWorkspace.executionLine;
    final column = _debugWorkspace.executionColumn ?? 1;

    if (!_debugWorkspace.paused || file == null || line == null) {
      _lastDebugLocation = null;
      _debugNavigationRevision++;
      return;
    }

    final location = '$file:$line:$column';

    if (_lastDebugLocation == location) return;

    _lastDebugLocation = location;

    final revision = ++_debugNavigationRevision;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || revision != _debugNavigationRevision) {
        return;
      }

      _navigateDebugLocation(file, line, column, revision);
    });
  }

  Future<void> _navigateDebugLocation(
    String file,
    int line,
    int column,
    int revision,
  ) async {
    if (!mounted ||
        !_debugWorkspace.paused ||
        revision != _debugNavigationRevision) {
      return;
    }

    if (!File(file).existsSync()) return;

    if (_active?.path != file) {
      await _openFile(file);
    }

    if (!mounted ||
        !_debugWorkspace.paused ||
        revision != _debugNavigationRevision) {
      return;
    }

    final document = _active;

    if (document == null || document.path != file) {
      return;
    }

    final text = document.controller.text;
    final lines = text.split('\n');

    final targetLine = (line - 1).clamp(0, lines.length - 1).toInt();

    var offset = 0;

    for (var i = 0; i < targetLine; i++) {
      offset += lines[i].length + 1;
    }

    offset += (column - 1).clamp(0, lines[targetLine].length).toInt();

    document.controller.selection = TextSelection.collapsed(
      offset: offset.clamp(0, text.length).toInt(),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          revision != _debugNavigationRevision ||
          _active != document ||
          !document.scrollController.hasClients) {
        return;
      }

      final controller = document.scrollController;

      final position = ((targetLine - 3) * _editorFontSize * 1.5)
          .clamp(0.0, controller.position.maxScrollExtent)
          .toDouble();

      controller.jumpTo(position);
    });
  }

  void _toggleEditorBreakpoint() {
    final document = _active;

    if (document == null || !document.name.toLowerCase().endsWith('.flexx')) {
      return;
    }

    _debugWorkspace.toggleBreakpoint(document.path, document.line);
  }

  Future<void> _startDebugging() async {
    if (!_canCompile || _debugSource != null) return;

    final document = _active;

    if (document == null) return;

    if (!document.name.toLowerCase().endsWith('.flexx')) {
      _error('Open a Flexx source file to debug.');
      return;
    }

    if (!await _saveForExecution()) return;

    if (!mounted || _debugSource != null) return;

    setState(() {
      _debugSource = document.path;
    });
  }

  Future<void> _closeDebugging() async {
    await _debugWorkspace.stop();

    if (!mounted) return;

    _debugNavigationRevision++;
    _lastDebugLocation = null;

    setState(() {
      _debugSource = null;
    });
  }

  bool _optimizerOpen = false;

  Future<void> _optimizeActive() async {
    if (!_canCompile || _optimizerOpen) return;

    final document = _active;

    if (document == null) return;

    final name = document.name.toLowerCase();

    if (!name.endsWith('.flexx') && !name.endsWith('.fxb')) {
      _error('Open a Flexx source or bytecode file.');
      return;
    }

    _optimizerOpen = true;

    try {
      if (!await _saveForExecution()) return;

      if (!mounted) return;

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => OptimizationDialog(sourcePath: document.path),
      );

      if (mounted) {
        setState(() {
          _revision++;
        });
      }
    } finally {
      _optimizerOpen = false;
    }
  }

  Widget _toolbar() {
    final toolbarContent = SizedBox(
      height: 55,
      child: ColoredBox(
        color: StudioTheme.panel(context),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              const SizedBox(width: 14),
              Container(
                width: 31,
                height: 31,
                decoration: BoxDecoration(
                  color: StudioTheme.accent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.code, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 10),
              const Text(
                'Flexx Studio',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
              const SizedBox(width: 18),
              PopupMenuButton<String>(
                tooltip: 'File operations',
                child: const Padding(
                  padding: EdgeInsets.all(10),
                  child: Text('File'),
                ),
                onSelected: (value) {
                  switch (value) {
                    case 'recent':
                      _recentWorkspaces();
                      break;
                    case 'workspace':
                      _openWorkspace();
                      break;
                    case 'open':
                      _openFilePrompt();
                      break;
                    case 'new':
                      _newFile();
                      break;
                    case 'save':
                      _saveActive();
                      break;
                    case 'saveAs':
                      _saveAs();
                      break;
                    case 'buildAs':
                      _buildAs();
                      break;
                    case 'reveal':
                      _revealWorkspace();
                      break;
                    case 'saveAll':
                      _saveAll();
                      break;
                    case 'close':
                      _closeActive();
                      break;
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'recent',
                    child: Text('Recent workspaces'),
                  ),
                  PopupMenuItem(
                    value: 'workspace',
                    child: Text('Open workspace   Ctrl+Shift+O'),
                  ),
                  PopupMenuItem(
                    value: 'open',
                    child: Text('Open file   Ctrl+O'),
                  ),
                  PopupMenuItem(value: 'new', child: Text('New file   Ctrl+N')),
                  PopupMenuDivider(),
                  PopupMenuItem(value: 'save', child: Text('Save   Ctrl+S')),
                  PopupMenuItem(
                    value: 'saveAs',
                    child: Text('Save As   Ctrl+Alt+S'),
                  ),
                  PopupMenuItem(
                    value: 'buildAs',
                    child: Text('Build As   Shift+F7'),
                  ),
                  PopupMenuItem(
                    value: 'reveal',
                    child: Text('Reveal in file manager'),
                  ),
                  PopupMenuItem(
                    value: 'saveAll',
                    child: Text('Save all   Ctrl+Shift+S'),
                  ),
                  PopupMenuItem(
                    value: 'close',
                    child: Text('Close tab   Ctrl+W'),
                  ),
                ],
              ),
              PopupMenuButton<String>(
                tooltip: 'Editor operations',
                child: const Padding(
                  padding: EdgeInsets.all(10),
                  child: Text('Edit'),
                ),
                onSelected: (value) {
                  switch (value) {
                    case 'find':
                      _search();
                      break;
                    case 'replace':
                      _search(replaceMode: true);
                      break;
                    case 'line':
                      _goToLine();
                      break;
                    case 'completion':
                      _autocomplete();
                      break;
                    case 'zoomIn':
                      _changeFontSize(_editorFontSize + 1);
                      break;
                    case 'zoomOut':
                      _changeFontSize(_editorFontSize - 1);
                      break;
                    case 'settings':
                      _settings();
                      break;
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'find', child: Text('Find   Ctrl+F')),
                  PopupMenuItem(
                    value: 'replace',
                    child: Text('Replace   Ctrl+H'),
                  ),
                  PopupMenuItem(
                    value: 'line',
                    child: Text('Go to line   Ctrl+G'),
                  ),
                  PopupMenuItem(
                    value: 'completion',
                    child: Text('Suggestions   Ctrl+Space'),
                  ),
                  PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'zoomIn',
                    child: Text('Increase editor font'),
                  ),
                  PopupMenuItem(
                    value: 'zoomOut',
                    child: Text('Decrease editor font'),
                  ),
                  PopupMenuItem(
                    value: 'settings',
                    child: Text('Studio settings'),
                  ),
                ],
              ),
              PopupMenuButton<String>(
                tooltip: 'View options',
                child: const Padding(
                  padding: EdgeInsets.all(10),
                  child: Text('View'),
                ),
                onSelected: (value) {
                  setState(() {
                    if (value == 'explorer') {
                      _showExplorer = !_showExplorer;
                    } else {
                      _showPanel = !_showPanel;
                    }
                  });
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(
                    value: 'explorer',
                    child: Text('Toggle explorer'),
                  ),
                  PopupMenuItem(
                    value: 'panel',
                    child: Text('Toggle bottom panel'),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              const VerticalDivider(indent: 12, endIndent: 12),
              IconButton(
                tooltip: 'Save file',
                onPressed: _active == null ? null : _saveActive,
                icon: const Icon(Icons.save_outlined, size: 19),
              ),
              const SizedBox(width: 10),
              TextButton.icon(
                onPressed: _canCompile ? () => _compilerOperation('run') : null,
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Run'),
              ),

              TextButton.icon(
                onPressed: _canCompile ? _startDebugging : null,
                icon: const Icon(Icons.bug_report_outlined, size: 19),
                label: const Text('Debug'),
              ),

              TextButton.icon(
                onPressed: _canCompile ? _optimizeActive : null,
                icon: const Icon(Icons.speed, size: 19),
                label: const Text('Optimize'),
              ),

              TextButton.icon(
                onPressed: _canCompile
                    ? () => _compilerOperation('build')
                    : null,
                icon: const Icon(Icons.build_outlined, size: 18),
                label: const Text('Build'),
              ),
              TextButton.icon(
                onPressed: _executing ? _stopExecution : null,
                icon: const Icon(Icons.stop_rounded),
                label: const Text('Stop'),
              ),
              TextButton.icon(
                onPressed: _canCompile
                    ? () => _compilerOperation('check')
                    : null,
                icon: const Icon(Icons.rule, size: 18),
                label: const Text('Check'),
              ),
              TextButton.icon(
                onPressed: _canCompile
                    ? () => _compilerOperation('inspect')
                    : null,
                icon: const Icon(Icons.memory, size: 18),
                label: const Text('Inspect'),
              ),
              const SizedBox(width: 12),
              const VerticalDivider(indent: 12, endIndent: 12),

              const SizedBox(width: 12),
            ],
          ),
        ),
      ),
    );

    return Row(
      children: [
        Expanded(child: toolbarContent),
        SizedBox(
          width: 48,
          child: IconButton(
            tooltip: 'Switch theme',
            onPressed: widget.onToggleTheme,
            icon: Icon(
              Theme.of(context).brightness == Brightness.dark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
              size: 20,
            ),
          ),
        ),
      ],
    );
  }

  Widget _activityBar() {
    return SizedBox(
      width: 48,
      child: ColoredBox(
        color: StudioTheme.panel(context),
        child: Column(
          children: [
            const SizedBox(height: 8),
            IconButton(
              tooltip: 'Explorer',
              color: _showExplorer
                  ? StudioTheme.accent
                  : StudioTheme.muted(context),
              onPressed: () {
                setState(() {
                  _showExplorer = !_showExplorer;
                });
              },
              icon: const Icon(Icons.file_copy_outlined),
            ),
            IconButton(
              tooltip: 'Open workspace',
              onPressed: _openWorkspace,
              icon: const Icon(Icons.folder_open_outlined),
            ),
            IconButton(
              tooltip: 'Toggle bottom panel',
              onPressed: () {
                setState(() {
                  _showPanel = !_showPanel;
                });
              },
              icon: const Icon(Icons.terminal),
            ),
            const Spacer(),
          ],
        ),
      ),
    );
  }

  Widget _welcome() {
    return ColoredBox(
      color: StudioTheme.editor(context),
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(30),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.code_rounded,
                size: 76,
                color: StudioTheme.accent.withValues(alpha: 0.75),
              ),
              const SizedBox(height: 20),
              const Text(
                'Flexx Studio',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.0,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'The development environment for Flexx.',
                style: TextStyle(color: StudioTheme.muted(context)),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 30),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: _openWorkspace,
                    icon: const Icon(Icons.folder_open),
                    label: const Text('Open workspace'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _openFilePrompt,
                    icon: const Icon(Icons.description_outlined),
                    label: const Text('Open file'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _newFile(),
                    icon: const Icon(Icons.add),
                    label: const Text('New file'),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              Text(
                _compiler,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  color: StudioTheme.accent,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Ctrl+O to open a file  •  Ctrl+S to save',
                style: TextStyle(
                  fontSize: 11,
                  color: StudioTheme.muted(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bottomPanel() {
    return ColoredBox(
      color: StudioTheme.panel(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 39,
            child: Row(
              children: [
                Expanded(
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (var index = 0; index < _panels.length; index++)
                        InkWell(
                          onTap: () {
                            setState(() {
                              _panelIndex = index;
                            });
                          },
                          child: Container(
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: _panelIndex == index
                                      ? StudioTheme.accent
                                      : Colors.transparent,
                                  width: 2,
                                ),
                              ),
                            ),
                            child: Text(
                              _panels[index],
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: _panelIndex == index
                                    ? StudioTheme.accent
                                    : StudioTheme.muted(context),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close bottom panel',
                  onPressed: () {
                    setState(() {
                      _showPanel = false;
                    });
                  },
                  icon: const Icon(Icons.close, size: 16),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: IndexedStack(
              index: _panelIndex,
              children: [
                if (widget.detectCompiler)
                  StudioTerminal(
                    key: ValueKey('terminal:$_workspace'),
                    workspace: _workspace,
                  )
                else
                  const Center(child: Text('Terminal disabled for testing')),
                OutputPanel(
                  output: _output.isEmpty ? _messages.join('\\n') : _output,
                  running: _acceptingInput,
                  onClear: () {
                    setState(() {
                      _output = '';
                      _messages.clear();
                    });
                  },
                  onInput: _sendProgramInput,
                ),
                ProblemsPanel(
                  diagnostics: _diagnostics,
                  checked: _checked,
                  onSelect: _selectDiagnostic,
                ),
                SelectionArea(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      _bytecode.isEmpty
                          ? 'Use Inspect to view bytecode.'
                          : _bytecode,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
                if (widget.detectCompiler)
                  StudioTerminal(
                    key: ValueKey('repl:$_workspace'),
                    workspace: _workspace,
                    startupCommand: 'flexx repl',
                  )
                else
                  const Center(child: Text('REPL disabled for testing')),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusBar() {
    final document = _active;

    return Container(
      height: 27,
      color: StudioTheme.panel(context),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Flexible(
            child: Text(
              _compiler,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: StudioTheme.accent),
            ),
          ),
          const Spacer(),
          Text(_operationStatus, style: const TextStyle(fontSize: 11)),
          const SizedBox(width: 14),
          if (document != null) ...[
            Text(
              'Ln ${document.line}, Col ${document.column}',
              style: const TextStyle(fontSize: 11),
            ),
            const SizedBox(width: 18),
            const Text('UTF-8', style: TextStyle(fontSize: 11)),
            const SizedBox(width: 18),
            Text(
              document.name.endsWith('.flexx') ? 'Flexx' : 'Plain text',
              style: const TextStyle(fontSize: 11),
            ),
            const SizedBox(width: 18),
          ],
          const Text('Studio 0.4.0-dev', style: TextStyle(fontSize: 11)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final workspace = _buildWorkspace(context);

    final source = _debugSource;

    if (source == null) return workspace;

    final debugger = DebuggerPanel(
      key: ValueKey('debugger:$source'),
      sourcePath: source,
      session: _debugWorkspace.debugger,
      embedded: true,
      onClose: _closeDebugging,
    );

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 1100;

            return Flex(
              direction: wide ? Axis.horizontal : Axis.vertical,
              children: [
                Expanded(flex: wide ? 5 : 2, child: workspace),
                SizedBox(
                  width: wide ? 1 : null,
                  height: wide ? null : 1,
                  child: ColoredBox(color: Theme.of(context).dividerColor),
                ),
                Expanded(flex: wide ? 6 : 3, child: debugger),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildWorkspace(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(
          LogicalKeyboardKey.keyO,
          control: true,
          alt: true,
        ): () {
          if (_canCompile) {
            _optimizeActive();
          }
        },

        const SingleActivator(LogicalKeyboardKey.f9): _toggleEditorBreakpoint,

        const SingleActivator(LogicalKeyboardKey.f5, control: true): () {
          if (_canCompile) {
            _startDebugging();
          }
        },

        const SingleActivator(LogicalKeyboardKey.space, control: true):
            _autocomplete,
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () =>
            _search(),
        const SingleActivator(LogicalKeyboardKey.keyH, control: true): () =>
            _search(replaceMode: true),
        const SingleActivator(LogicalKeyboardKey.keyG, control: true):
            _goToLine,
        const SingleActivator(LogicalKeyboardKey.equal, control: true): () =>
            _changeFontSize(_editorFontSize + 1),
        const SingleActivator(LogicalKeyboardKey.minus, control: true): () =>
            _changeFontSize(_editorFontSize - 1),
        const SingleActivator(LogicalKeyboardKey.digit0, control: true): () =>
            _changeFontSize(14),
        const SingleActivator(LogicalKeyboardKey.f7, shift: true): _buildAs,
        const SingleActivator(
          LogicalKeyboardKey.keyS,
          control: true,
          alt: true,
        ): _saveAs,
        const SingleActivator(LogicalKeyboardKey.f5): () =>
            _compilerOperation('run'),
        const SingleActivator(LogicalKeyboardKey.f5, shift: true):
            _stopExecution,
        const SingleActivator(LogicalKeyboardKey.f7): () =>
            _compilerOperation('build'),
        const SingleActivator(LogicalKeyboardKey.f8): () =>
            _compilerOperation('check'),
        const SingleActivator(LogicalKeyboardKey.f9, shift: true): () =>
            _compilerOperation('inspect'),
        const SingleActivator(
          LogicalKeyboardKey.keyO,
          control: true,
          shift: true,
        ): _openWorkspace,
        const SingleActivator(LogicalKeyboardKey.keyO, control: true):
            _openFilePrompt,
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): () =>
            _newFile(),
        const SingleActivator(LogicalKeyboardKey.keyS, control: true):
            _saveActive,
        const SingleActivator(
          LogicalKeyboardKey.keyS,
          control: true,
          shift: true,
        ): _saveAll,
        const SingleActivator(LogicalKeyboardKey.keyW, control: true):
            _closeActive,
        const SingleActivator(LogicalKeyboardKey.keyB, control: true): () {
          setState(() {
            _showExplorer = !_showExplorer;
          });
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                _toolbar(),
                const Divider(height: 1),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final explorerWidth = _explorerWidth
                          .clamp(
                            180.0,
                            constraints.maxWidth * 0.5 > 180
                                ? constraints.maxWidth * 0.5
                                : 180.0,
                          )
                          .toDouble();

                      final panelHeight = _panelHeight
                          .clamp(
                            100.0,
                            constraints.maxHeight * 0.5 > 100
                                ? constraints.maxHeight * 0.5
                                : 100.0,
                          )
                          .toDouble();

                      return Row(
                        children: [
                          _activityBar(),
                          const VerticalDivider(width: 1),
                          if (_showExplorer && constraints.maxWidth >= 620) ...[
                            SizedBox(
                              width: explorerWidth,
                              child: FileExplorer(
                                key: ValueKey(_workspace),
                                workspace: _workspace,
                                activeFile: _active?.path,
                                revision: _revision,
                                onOpenFile: _openFile,
                                onNewFile: (path) => _newFile(path),
                                onNewFolder: _newFolder,
                                onOpenWorkspace: _openWorkspace,
                              ),
                            ),
                            MouseRegion(
                              cursor: SystemMouseCursors.resizeColumn,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onHorizontalDragUpdate: (details) {
                                  setState(() {
                                    _explorerWidth =
                                        (explorerWidth + details.delta.dx)
                                            .clamp(180.0, 500.0)
                                            .toDouble();
                                  });
                                },
                                child: const SizedBox(
                                  width: 5,
                                  child: VerticalDivider(width: 1),
                                ),
                              ),
                            ),
                          ],
                          Expanded(
                            child: Column(
                              children: [
                                if (_documents.isNotEmpty)
                                  EditorTabs(
                                    documents: _documents,
                                    active: _active,
                                    onSelect: (document) {
                                      setState(() {
                                        _active = document;
                                      });
                                    },
                                    onClose: _closeDocument,
                                  ),
                                Expanded(
                                  child: _active == null
                                      ? _welcome()
                                      : CodeEditor(
                                          readOnly: _debugSource != null,

                                          key: ValueKey(_active!.path),

                                          breakpoints: _debugWorkspace
                                              .breakpointsFor(_active!.path),
                                          executionLine:
                                              _debugWorkspace.executionFile ==
                                                  _active!.path
                                              ? _debugWorkspace.executionLine
                                              : null,
                                          onToggleBreakpoint: (line) {
                                            final document = _active;

                                            if (document == null ||
                                                !document.name
                                                    .toLowerCase()
                                                    .endsWith('.flexx')) {
                                              return;
                                            }

                                            _debugWorkspace.toggleBreakpoint(
                                              document.path,
                                              line,
                                            );
                                          },
                                          document: _active!,
                                          fontSize: _editorFontSize,
                                          diagnostics: _diagnostics,
                                        ),
                                ),
                                if (_showPanel &&
                                    constraints.maxHeight >= 300) ...[
                                  MouseRegion(
                                    cursor: SystemMouseCursors.resizeRow,
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onVerticalDragUpdate: (details) {
                                        setState(() {
                                          _panelHeight =
                                              (panelHeight - details.delta.dy)
                                                  .clamp(100.0, 450.0)
                                                  .toDouble();
                                        });
                                      },
                                      child: const SizedBox(
                                        height: 5,
                                        child: Divider(height: 1),
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    height: panelHeight,
                                    child: _bottomPanel(),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                const Divider(height: 1),
                _statusBar(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _debugWorkspace.removeListener(_debugWorkspaceChanged);
    _debugWorkspace.dispose();

    _sessionTimer?.cancel();

    if (widget.detectCompiler) {
      windowManager.removeListener(this);
    }

    _compilerSession.dispose();

    for (final document in _documents) {
      document.controller.removeListener(_changed);
      document.dispose();
    }

    super.dispose();
  }
}
