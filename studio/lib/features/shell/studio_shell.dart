import '../optimizer/optimization_dialog.dart';
import '../../core/services/optimization_service.dart';
import '../../core/services/atomic_file_service.dart';
import '../../core/models/debugger_workspace.dart';
import '../../core/services/debugger_service.dart';
import '../debugger/debugger_panel.dart';

import 'dart:async';
import 'dart:ui' show AppExitResponse;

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

enum _Operation {
  idle,
  preparing,
  checking,
  building,
  running,
  inspecting,
  startingDebugger,
  optimizing,
  stopping,
}

class StudioShell extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool detectCompiler;
  final Future<void> Function()? flushTheme;
  final CompilerSession? compilerSession;
  final StudioDebugger? debugger;

  const StudioShell({
    super.key,
    required this.onToggleTheme,
    this.detectCompiler = true,
    this.flushTheme,
    this.compilerSession,
    this.debugger,
  });

  @override
  State<StudioShell> createState() => _StudioShellState();
}

class _StudioShellState extends State<StudioShell> {
  late final AppLifecycleListener _lifecycle;
  final _terminalKey = GlobalKey<StudioTerminalState>();
  final _replKey = GlobalKey<StudioTerminalState>();

  late final StudioPreferences _preferences = StudioPreferences();

  Timer? _sessionTimer;
  Timer? _outputTimer;
  String _pendingOutput = '';
  Future<void> _sessionSave = Future.value();
  Future<void> _fontSave = Future.value();

  double _editorFontSize = 14;

  bool _restoringSession = false;
  bool _closingApplication = false;

  final List<EditorDocument> _documents = [];

  late final CompilerSession _compilerSession =
      widget.compilerSession ?? CompilerSession();

  List<CompilerDiagnostic> _diagnostics = [];

  String _output = '';
  String _bytecode = '';
  String? _inspectionPath;
  EditorDocument? _checkedDocument;
  String? _diagnosticSource;
  String _operationStatus = 'Ready';

  _Operation _operation = _Operation.idle;
  OptimizationService? _optimizer;
  bool get _executing => _operation != _Operation.idle;
  bool get _canStopOperation => switch (_operation) {
    _Operation.preparing ||
    _Operation.checking ||
    _Operation.building ||
    _Operation.running ||
    _Operation.inspecting ||
    _Operation.startingDebugger => true,
    _ => false,
  };
  bool get _canSave =>
      !_restoringSession &&
      !_executing &&
      !_debugWorkspace.active &&
      !_documents.any((document) => document.isSaving);
  bool get _canCloseTabs =>
      !_executing && !_debugWorkspace.active && !_closingApplication;
  bool get _canEdit =>
      !_executing && !_debugWorkspace.active && !(_active?.isArtifact ?? true);
  bool get _canBuild => _canCompile && (_active?.isSource ?? false);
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
    _lifecycle = AppLifecycleListener(onExitRequested: _onWindowClose);

    _debugWorkspace.addListener(_debugWorkspaceChanged);

    if (widget.detectCompiler) {
      _debugWorkspace.initialize();
    }

    if (widget.detectCompiler) {
      _detectCompiler();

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
      final (:workspace, :files, :active) = await _preferences.session();
      final fontSize = await _preferences.fontSize();
      final restoredWorkspace =
          workspace != null && await Directory(workspace).exists()
          ? workspace
          : null;

      if (!mounted) return;

      setState(() {
        _editorFontSize = fontSize;

        if (restoredWorkspace != null && _workspace == null) {
          _workspace = restoredWorkspace;
        }
      });

      for (final path in files) {
        if (!mounted) return;

        if (await File(path).exists()) {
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
      if (mounted) setState(() {});
    }
  }

  Future<void> _persistSession() {
    if (!widget.detectCompiler || _restoringSession) return _sessionSave;
    final workspace = _workspace;
    final files = _documents.map((document) => document.path).toList();
    final active = _active?.path;
    _sessionSave = _sessionSave.then((_) async {
      try {
        await _preferences.saveSession(
          workspace: workspace,
          files: files,
          activeFile: active,
        );
      } catch (error) {
        debugPrint('Unable to save Studio session: $error');
      }
    });
    return _sessionSave;
  }

  void _scheduleSessionSave() {
    if (!widget.detectCompiler || _restoringSession) {
      return;
    }

    _sessionTimer?.cancel();

    _sessionTimer = Timer(const Duration(milliseconds: 300), _persistSession);
  }

  Future<void> _recentWorkspaces() async {
    if (_restoringSession) return;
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
    if (!_canEdit) return;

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
        _debugWorkspace.active ||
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
    if (replaceMode && !_canEdit) {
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
    _revealLine(document, line);
  }

  void _changeFontSize(double value) {
    setState(() {
      _editorFontSize = value.clamp(10.0, 28.0).toDouble();
    });

    if (widget.detectCompiler) {
      final size = _editorFontSize;
      _fontSave = _fontSave
          .then((_) => _preferences.setFontSize(size))
          .catchError((Object error) {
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

  Future<AppExitResponse> _onWindowClose() async {
    if (_closingApplication || !mounted) return AppExitResponse.cancel;

    if (_restoringSession || _documents.any((document) => document.isSaving)) {
      _message('Wait for the current save operation to finish.');
      return AppExitResponse.cancel;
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
          return AppExitResponse.cancel;
        }

        if (decision == _CloseDecision.save) {
          for (final document in dirty) {
            if (!await _saveDocument(document) || document.isDirty) {
              return AppExitResponse.cancel;
            }
          }
        }
      }

      _sessionTimer?.cancel();

      await _persistSession();

      if (_debugWorkspace.active) {
        await _debugWorkspace.debugger.close();
      }

      await _compilerSession.stop();
      if (_optimizer case final optimizer?) {
        await optimizer.cancel();
        optimizer.dispose();
      }

      await Future.wait([
        if (_terminalKey.currentState case final terminal?) terminal.stop(),
        if (_replKey.currentState case final repl?) repl.stop(),
        if (widget.flushTheme case final flush?) flush(),
        _fontSave,
      ]);
      await _debugWorkspace.debugger.flushBreakpoints();
      await StudioPreferences.flush();
      return AppExitResponse.exit;
    } catch (error) {
      _error(error);
      return AppExitResponse.cancel;
    } finally {
      _closingApplication = false;
    }
  }

  void _documentChanged(EditorDocument document) {
    if (!mounted) return;
    setState(() {
      if (_checkedDocument != null) {
        _diagnostics = [];
        _checked = false;
        _checkedDocument = null;
      }
    });
  }

  void _message(String message) {
    if (!mounted) return;

    setState(() {
      _messages.add(message);
      if (_messages.length > 100) _messages.removeAt(0);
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
    if (_restoringSession) return;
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
    if (_restoringSession) return;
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

  Future<EditorDocument?> _openFile(
    String path, {
    bool Function()? activate,
  }) async {
    try {
      final file = File(await File(path).resolveSymbolicLinks());
      if (!mounted || !(activate?.call() ?? true)) return null;

      if (!_documents.any((document) => document.path == file.path)) {
        final artifact = file.path.toLowerCase().endsWith('.fxb');
        final length = await file.length();
        if (!artifact && length > 5 * 1024 * 1024) {
          throw StateError(
            'Files larger than 5 MB are not supported by this editor.',
          );
        }
        final content = artifact && length > 65536
            ? 'Bytecode artifact ($length bytes). Use Inspect to view its instructions.'
            : await file.readAsString();
        if (!mounted || !(activate?.call() ?? true)) return null;

        // Recheck after I/O because another request may have opened this file.
        if (!_documents.any((document) => document.path == file.path)) {
          final document = EditorDocument(path: file.path, content: content);
          var lastText = content;
          document.controller.addListener(() {
            final current = document.controller.text;
            if (current != lastText) {
              final previous = lastText;
              lastText = current;
              _debugWorkspace.debugger.relocateBreakpoints(
                document.path,
                previous,
                current,
              );
              _documentChanged(document);
            } else if (mounted && _active == document) {
              setState(() {});
            }
          });
          _documents.add(document);
        }
      }

      final document = _documents.firstWhere((item) => item.path == file.path);
      _activate(document);
      return document;
    } catch (error) {
      _error(error);
      return null;
    }
  }

  void _activate(EditorDocument document) {
    setState(() => _active = document);
    _scheduleSessionSave();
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

      await const AtomicFileService().write(file.path, 'Flexx {\n\n}\n');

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
    if (document.isSaving || _debugWorkspace.debugger.hasSession) {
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

    if (_canSave && document != null && !document.isArtifact) {
      await _saveDocument(document);
    }
  }

  Future<void> _saveAs() async {
    final document = _active;

    if (!_canSave || document == null || document.isArtifact) {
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

      if (!_canSave) return;
      final target = File(destination);
      if (target.path.toLowerCase().endsWith('.fxb')) {
        throw StateError('Use Build As to create a bytecode artifact.');
      }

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
    if (!_canSave) return;
    for (final document in List.of(_documents)) {
      if (document.isDirty) {
        if (!await _saveDocument(document)) return;
      }
    }
  }

  Future<void> _closeDocument(EditorDocument document) async {
    if (document.isSaving || !_canCloseTabs) {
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

    if (!mounted ||
        !_canCloseTabs ||
        document.isSaving ||
        !_documents.contains(document)) {
      return;
    }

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

  bool get _canCompile => !_debugWorkspace.active && _canCompileWithoutDebugger;

  bool get _canCompileWithoutDebugger =>
      !_executing &&
      !_closingApplication &&
      !_restoringSession &&
      !_documents.any((document) => document.isSaving) &&
      ((_active?.isSource ?? false) || (_active?.isArtifact ?? false));

  static const _outputLimit = 500000;

  void _appendOutput(String text) {
    if (!mounted) return;
    _pendingOutput += text;
    if (_pendingOutput.length > _outputLimit) {
      _pendingOutput = _pendingOutput.substring(
        _pendingOutput.length - _outputLimit,
      );
    }
    _outputTimer ??= Timer(const Duration(milliseconds: 32), _flushOutput);
  }

  void _flushOutput() {
    _outputTimer?.cancel();
    _outputTimer = null;
    if (!mounted || _pendingOutput.isEmpty) return;
    setState(() {
      _output += _pendingOutput;
      _pendingOutput = '';
      if (_output.length > _outputLimit) {
        _output = _output.substring(_output.length - _outputLimit);
      }
    });
  }

  Future<bool> _saveForExecution(EditorDocument entry) async {
    for (final document in List.of(_documents)) {
      if (document.isDirty) {
        if (!await _saveDocument(document) || document.isDirty) return false;
      } else if (identical(document, entry)) {
        await document.verifyDiskContent();
      }
      if (!mounted ||
          _operation == _Operation.stopping ||
          _closingApplication) {
        return false;
      }
    }
    return true;
  }

  Future<bool> _confirmBuildDestination(String path) async {
    final type = await FileSystemEntity.type(path, followLinks: false);
    if (type == FileSystemEntityType.notFound) return true;
    if (type != FileSystemEntityType.file) {
      throw FileSystemException(
        'Artifact destination must be a regular file.',
        path,
      );
    }
    if (!mounted || _operation == _Operation.stopping) return false;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Replace compiled artifact?'),
            content: Text(path),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Replace'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _compilerOperation(
    String command, {
    bool chooseDestination = false,
    EditorDocument? entry,
  }) async {
    if (!_canCompile || (command == 'build' && !_canBuild)) return;

    final document = entry ?? _active!;
    final workspace = _workspace;
    final directory = File(document.path).parent.path;

    setState(() {
      _operation = _Operation.preparing;
      _acceptingInput = false;
      _showPanel = true;
      _panelIndex = 1;
      _operationStatus = 'Preparing $command…';
      _output = '';
      _pendingOutput = '';
      if (command == 'check') {
        _diagnosticSource = null;
        _diagnostics = [];
        _checked = false;
        _checkedDocument = null;
      }
      if (command == 'inspect') {
        _inspectionPath = null;
        _bytecode = '';
      }
    });

    try {
      final arguments = [command, document.path];
      if (command == 'build') {
        final outputName = document.name.replaceFirst(
          RegExp(r'\.flexx$', caseSensitive: false),
          '.fxb',
        );
        final String destination;
        if (chooseDestination) {
          final chosen = await NativeDialogService.saveLocation(
            directory: workspace ?? directory,
            filename: outputName,
          );
          if (chosen == null || !mounted || _operation == _Operation.stopping) {
            return;
          }
          destination = chosen.toLowerCase().endsWith('.fxb')
              ? chosen
              : '$chosen.fxb';
        } else {
          destination = '${workspace ?? directory}/build/$outputName';
        }
        if (!await _confirmBuildDestination(destination)) return;
        arguments.addAll(['-o', File(destination).absolute.path]);
      } else if (command == 'check') {
        arguments.add('--json');
      }

      if (!mounted ||
          _operation == _Operation.stopping ||
          _closingApplication) {
        return;
      }
      if (!await _saveForExecution(document) || !mounted) return;

      setState(() {
        _operation = switch (command) {
          'check' => _Operation.checking,
          'build' => _Operation.building,
          'run' => _Operation.running,
          _ => _Operation.inspecting,
        };
        _operationStatus = switch (command) {
          'check' => 'Checking',
          'build' => 'Building',
          'run' => 'Running',
          _ => 'Inspecting',
        };
      });

      if (command != 'check') {
        _appendOutput('\$ flexx ${arguments.join(' ')}\n\n');
      }

      final captured = StringBuffer();
      const limit = 500000;
      var truncated = false;
      final status = await _compilerSession.execute(
        arguments: arguments,
        workingDirectory: directory,
        onStarted: command == 'run'
            ? () {
                if (mounted && _operation == _Operation.running) {
                  setState(() => _acceptingInput = true);
                }
              }
            : null,
        onOutput: (text) {
          if (command == 'check' || command == 'inspect') {
            final remaining = limit - captured.length;
            if (text.length > remaining) truncated = true;
            captured.write(
              text.length <= remaining ? text : text.substring(0, remaining),
            );
          } else {
            _appendOutput(text);
          }
        },
        onError: _appendOutput,
        timeout: command == 'run' ? null : const Duration(minutes: 2),
      );

      if (!mounted) return;
      if (_operation == _Operation.stopping || _compilerSession.wasStopped) {
        return;
      }

      if (command == 'check') {
        if (truncated) {
          throw StateError('Compiler diagnostics exceeded the display limit.');
        }
        if (captured.isEmpty) {
          throw StateError(
            'The compiler did not return diagnostics (exit $status).',
          );
        }
        final diagnostics = CompilerDiagnostic.parse(captured.toString());
        String? fixSource;
        final fixable = diagnostics
            .where((item) => item.fix != null)
            .firstOrNull;
        if (fixable != null) {
          try {
            final file = File(fixable.file);
            if (await file.length() <= 5 * 1024 * 1024) {
              fixSource = await file.readAsString();
            }
          } on FileSystemException {
            // The compiler diagnostic remains available for navigation.
          }
        }
        if (!mounted || _operation == _Operation.stopping) return;
        setState(() {
          _diagnosticSource = fixSource;
          _diagnostics = diagnostics;
          _checked = status == 0;
          _checkedDocument = document;
          _panelIndex = 2;
          _operationStatus = status == 0
              ? 'Validation successful'
              : 'Validation failed';
        });
        return;
      }

      if (command == 'inspect' && status == 0) {
        // Keep the view selectable without laying out a single huge paragraph.
        setState(() {
          _bytecode =
              '${captured.toString()}${truncated ? "\n[Inspection truncated]" : ""}';
          _inspectionPath = document.path;
          _panelIndex = 3;
        });
      }
      if (command == 'run' || status != 0) {
        _appendOutput('\n[Process exited with code $status]\n');
      }
      setState(() {
        _operationStatus = status == 0 ? 'Successful' : 'Failed ($status)';
        if (command == 'build' && status == 0) _revision++;
      });
    } catch (error) {
      _appendOutput('\nError: $error\n');
      if (mounted) setState(() => _operationStatus = 'Failed');
    } finally {
      if (mounted) {
        _flushOutput();
        setState(() {
          if (_operation == _Operation.stopping) {
            _operationStatus = 'Stopped';
          } else if (_operation == _Operation.preparing) {
            _operationStatus = 'Cancelled';
          }
          _operation = _Operation.idle;
          _acceptingInput = false;
        });
      }
    }
  }

  Future<void> _buildAs() =>
      _compilerOperation('build', chooseDestination: true);

  Future<void> _stopExecution() async {
    if (_debugWorkspace.active) {
      await _debugWorkspace.stop();
      return;
    }
    if (!_canStopOperation) return;
    setState(() {
      _operation = _Operation.stopping;
      _operationStatus = 'Stopping…';
      _acceptingInput = false;
    });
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
    final document = await _openFile(diagnostic.file);
    if (!mounted || document == null) return;

    final text = document.controller.text;
    final lineStart = DocumentSearch.lineOffset(text, diagnostic.line);
    final newline = text.indexOf('\n', lineStart);
    final lineEnd = newline < 0 ? text.length : newline;
    final offset = (lineStart + diagnostic.column - 1).clamp(
      lineStart,
      lineEnd,
    );
    document.controller.selection = TextSelection.collapsed(offset: offset);
    _revealLine(document, diagnostic.line);
  }

  Future<void> _quickFix(CompilerDiagnostic diagnostic) async {
    final entry = _checkedDocument;
    final source = _diagnosticSource;
    final fix = diagnostic.fix;
    if (!_canSave || entry == null || source == null || fix == null) return;
    final offset = fix.offsetIn(source);
    if (offset == null) return;
    final document = await _openFile(diagnostic.file);
    if (!mounted || document == null || !_canEdit) return;

    try {
      await document.verifyDiskContent();
      if (!mounted) return;
      if (document.controller.text != source ||
          !_diagnostics.contains(diagnostic)) {
        _error(
          'The source has changed. Run Check again before applying a correction.',
        );
        return;
      }
      document.controller.selection = TextSelection.collapsed(offset: offset);
      _revealLine(document, fix.line);
      final start = DocumentSearch.lineOffset(source, fix.line);
      final newline = source.indexOf('\n', offset);
      final end = newline < 0 ? source.length : newline;
      final before = source.substring(start, end);
      final after = before.replaceRange(
        offset - start,
        offset - start,
        fix.text,
      );
      final apply = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Insert missing semicolon?'),
          content: SingleChildScrollView(
            child: SelectableText(
              '${document.name}:${fix.line}:${fix.column}\n\nBefore\n$before\n\nAfter\n$after',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Apply and check'),
            ),
          ],
        ),
      );
      if (apply != true || !mounted || !_canEdit || _active != document) return;
      await document.verifyDiskContent();
      if (!mounted ||
          !_canEdit ||
          _active != document ||
          document.controller.text != source ||
          !_diagnostics.contains(diagnostic)) {
        return;
      }
      document.controller.value = TextEditingValue(
        text: source.replaceRange(offset, offset, fix.text),
        selection: TextSelection.collapsed(offset: offset + fix.text.length),
      );
      _revealLine(document, fix.line);
      await _compilerOperation('check', entry: entry);
    } catch (error) {
      _error(error);
    }
  }

  void _revealLine(EditorDocument document, int line) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          _active != document ||
          !document.scrollController.hasClients) {
        return;
      }
      final controller = document.scrollController;
      final top =
          document.lineTop?.call(line) ?? ((line - 1) * _editorFontSize * 1.5);
      final position = (top - 2 * _editorFontSize * 1.5)
          .clamp(0.0, controller.position.maxScrollExtent)
          .toDouble();
      controller.jumpTo(position);
    });
  }

  late final _debugWorkspace = DebuggerWorkspace(debugger: widget.debugger);

  String? _debugSource;
  bool _showDebugger = true;
  bool _wasDebugging = false;

  String? _lastDebugLocation;

  int _debugNavigationRevision = 0;

  void _debugWorkspaceChanged() {
    if (!mounted) return;

    final active = _debugWorkspace.active;
    if (_wasDebugging != active) {
      _wasDebugging = active;
      for (final document in _documents) {
        document.controller.readOnly = active || document.isArtifact;
      }
    }
    if (_operation == _Operation.idle) {
      setState(() {
        if (_debugSource != null) {
          final debugger = _debugWorkspace.debugger;
          _operationStatus = debugger.waitingForInput
              ? 'Debugger waiting for input'
              : 'Debugger ${debugger.state}';
        }
      });
    }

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

    if (!await File(file).exists()) return;

    if (_active?.path != file) {
      await _openFile(
        file,
        activate: () =>
            mounted &&
            _debugWorkspace.paused &&
            revision == _debugNavigationRevision,
      );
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

    _revealLine(document, targetLine + 1);
  }

  void _toggleEditorBreakpoint() {
    final document = _active;

    if (document == null || !document.name.toLowerCase().endsWith('.flexx')) {
      return;
    }

    _debugWorkspace.toggleBreakpoint(document.path, document.line);
  }

  Future<void> _startDebugging() async {
    if (!_canCompile) return;
    final document = _active!;
    setState(() {
      _operation = _Operation.startingDebugger;
      _operationStatus = 'Preparing debugger…';
    });

    try {
      if (!await _saveForExecution(document) || !mounted) return;
      setState(() {
        _debugSource = document.path;
        _showDebugger = true;
      });
      unawaited(_debugWorkspace.debugger.start(document.path));
    } catch (error) {
      _error(error);
    } finally {
      if (mounted) {
        setState(() {
          if (_operation == _Operation.stopping) _operationStatus = 'Stopped';
          _operation = _Operation.idle;
        });
      }
    }
  }

  Future<void> _restartDebugging() async {
    final path = _debugSource;
    if (path == null || _executing || _closingApplication) return;
    final entry = _documents
        .where((document) => document.path == path)
        .firstOrNull;
    if (entry == null) {
      _error('Reopen the program before restarting the debugger.');
      return;
    }
    try {
      await _debugWorkspace.debugger.restart(
        path,
        prepare: () async {
          if (!mounted || _closingApplication || _debugSource != path) {
            return false;
          }
          return _saveForExecution(entry);
        },
      );
    } catch (error) {
      if (mounted) _error(error);
    }
  }

  Future<void> _closeDebugging() async {
    await _debugWorkspace.debugger.close();

    if (!mounted) return;

    _debugNavigationRevision++;
    _lastDebugLocation = null;

    setState(() {
      _debugSource = null;
      _operationStatus = 'Ready';
    });
  }

  Future<void> _optimizeActive() async {
    if (!_canCompile) return;

    final document = _active;

    if (document == null) return;

    final name = document.name.toLowerCase();

    if (!name.endsWith('.flexx') && !name.endsWith('.fxb')) {
      _error('Open a Flexx source or bytecode file.');
      return;
    }

    final optimizer = _optimizer = OptimizationService();
    setState(() => _operation = _Operation.optimizing);

    try {
      if (!await _saveForExecution(document)) return;

      if (!mounted) return;

      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) =>
            OptimizationDialog(sourcePath: document.path, service: optimizer),
      );

      if (mounted) {
        setState(() {
          _revision++;
        });
      }
    } catch (error) {
      _error(error);
    } finally {
      optimizer.dispose();
      _optimizer = null;
      if (mounted) setState(() => _operation = _Operation.idle);
    }
  }

  Widget _toolbar() => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxWidth < 950;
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
                if (!compact)
                  const Text(
                    'Flexx Studio',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                const SizedBox(width: 8),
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
                      case 'detach':
                        setState(() {
                          _workspace = null;
                          _revision++;
                        });
                        _scheduleSessionSave();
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
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'recent',
                      child: Text('Recent workspaces'),
                    ),
                    PopupMenuItem(
                      value: 'workspace',
                      enabled: !_restoringSession,
                      child: const Text('Open workspace   Ctrl+Shift+O'),
                    ),
                    PopupMenuItem(
                      value: 'open',
                      child: Text('Open file   Ctrl+O'),
                    ),
                    PopupMenuItem(
                      value: 'new',
                      child: Text('New file   Ctrl+N'),
                    ),
                    PopupMenuDivider(),
                    PopupMenuItem(
                      value: 'save',
                      enabled:
                          _canSave && _active != null && !_active!.isArtifact,
                      child: const Text('Save   Ctrl+S'),
                    ),
                    PopupMenuItem(
                      value: 'saveAs',
                      enabled:
                          _canSave && _active != null && !_active!.isArtifact,
                      child: Text('Save As   Ctrl+Alt+S'),
                    ),
                    PopupMenuItem(
                      value: 'buildAs',
                      enabled: _canBuild,
                      child: Text('Build As   Shift+F7'),
                    ),
                    PopupMenuItem(
                      value: 'reveal',
                      enabled: _workspace != null || _active != null,
                      child: Text('Reveal in file manager'),
                    ),
                    PopupMenuItem(
                      value: 'saveAll',
                      enabled:
                          _canSave &&
                          _documents.any((document) => document.isDirty),
                      child: Text('Save all   Ctrl+Shift+S'),
                    ),
                    PopupMenuItem(
                      value: 'close',
                      enabled: _canCloseTabs && _active != null,
                      child: const Text('Close tab   Ctrl+W'),
                    ),
                    PopupMenuItem(
                      value: 'detach',
                      enabled: _workspace != null && !_restoringSession,
                      child: const Text('Close workspace folder'),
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
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'find',
                      enabled: _active != null,
                      child: Text('Find   Ctrl+F'),
                    ),
                    PopupMenuItem(
                      value: 'replace',
                      enabled: _canEdit,
                      child: Text('Replace   Ctrl+H'),
                    ),
                    PopupMenuItem(
                      value: 'line',
                      enabled: _active != null,
                      child: Text('Go to line   Ctrl+G'),
                    ),
                    PopupMenuItem(
                      value: 'completion',
                      enabled: _canEdit && (_active?.isSource ?? false),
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
                const SizedBox(width: 4),
                if (!compact)
                  IconButton(
                    tooltip: 'Save file',
                    onPressed:
                        _canSave && _active != null && !_active!.isArtifact
                        ? _saveActive
                        : null,
                    icon: const Icon(Icons.save_outlined, size: 19),
                  ),
                const SizedBox(width: 2),
                TextButton.icon(
                  onPressed: _canCompile
                      ? () => _compilerOperation('run')
                      : null,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Run'),
                ),

                if (compact)
                  PopupMenuButton<VoidCallback>(
                    tooltip: 'Compiler actions',
                    icon: const Icon(Icons.more_horiz),
                    onSelected: (action) => action(),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: _startDebugging,
                        enabled: _canCompile,
                        child: const Text('Debug   Ctrl+F5'),
                      ),
                      PopupMenuItem(
                        value: _optimizeActive,
                        enabled: _canCompile,
                        child: const Text('Optimize   Ctrl+Alt+O'),
                      ),
                      PopupMenuItem(
                        value: () => _compilerOperation('build'),
                        enabled: _canBuild,
                        child: const Text('Build   F7'),
                      ),
                      PopupMenuItem(
                        value: () => _compilerOperation('check'),
                        enabled: _canCompile,
                        child: const Text('Check   F8'),
                      ),
                      PopupMenuItem(
                        value: () => _compilerOperation('inspect'),
                        enabled: _canCompile,
                        child: const Text('Inspect   Shift+F9'),
                      ),
                    ],
                  ),
                if (!compact)
                  TextButton.icon(
                    onPressed: _canCompile ? _startDebugging : null,
                    icon: const Icon(Icons.bug_report_outlined, size: 19),
                    label: const Text('Debug'),
                  ),

                if (!compact)
                  TextButton.icon(
                    onPressed: _canCompile ? _optimizeActive : null,
                    icon: const Icon(Icons.speed, size: 19),
                    label: const Text('Optimize'),
                  ),

                if (!compact)
                  TextButton.icon(
                    onPressed: _canBuild
                        ? () => _compilerOperation('build')
                        : null,
                    icon: const Icon(Icons.build_outlined, size: 18),
                    label: const Text('Build'),
                  ),
                TextButton.icon(
                  onPressed: _canStopOperation || _debugWorkspace.active
                      ? _stopExecution
                      : null,
                  icon: const Icon(Icons.stop_rounded),
                  label: const Text('Stop'),
                ),
                if (!compact)
                  TextButton.icon(
                    onPressed: _canCompile
                        ? () => _compilerOperation('check')
                        : null,
                    icon: const Icon(Icons.rule, size: 18),
                    label: const Text('Check'),
                  ),
                if (!compact)
                  TextButton.icon(
                    onPressed: _canCompile
                        ? () => _compilerOperation('inspect')
                        : null,
                    icon: const Icon(Icons.memory, size: 18),
                    label: const Text('Inspect'),
                  ),
                const SizedBox(width: 4),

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
    },
  );

  Widget _activityBar() {
    return SizedBox(
      width: 48,
      child: ColoredBox(
        color: StudioTheme.panel(context),
        child: SingleChildScrollView(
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
              if (_debugSource != null && !_showDebugger)
                IconButton(
                  tooltip: 'Show debugger',
                  onPressed: () => setState(() => _showDebugger = true),
                  icon: const Icon(Icons.bug_report_outlined),
                ),
            ],
          ),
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
    return Material(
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
                    key: _terminalKey,
                    workspace: _workspace,
                    visible: _showPanel && _panelIndex == 0,
                  )
                else
                  const Center(child: Text('Terminal disabled for testing')),
                OutputPanel(
                  output: _output.isEmpty ? _messages.join('\n') : _output,
                  running: _acceptingInput,
                  onClear: () {
                    setState(() {
                      _output = '';
                      _pendingOutput = '';
                      _messages.clear();
                    });
                  },
                  onInput: _sendProgramInput,
                ),
                ProblemsPanel(
                  diagnostics: _diagnostics,
                  checked: _checked && identical(_checkedDocument, _active),
                  onSelect: _selectDiagnostic,
                  onQuickFix: _canSave && _diagnosticSource != null
                      ? _quickFix
                      : null,
                ),
                if (_inspectionPath == null)
                  const Center(child: Text('Use Inspect to view bytecode.'))
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Tooltip(
                        message: _inspectionPath!,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          child: Text(
                            'Inspection of $_inspectionPath',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      Expanded(
                        child: SelectionArea(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(12),
                            child: Text(
                              _bytecode,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                if (widget.detectCompiler)
                  StudioTerminal(
                    key: _replKey,
                    workspace: _workspace,
                    visible: _showPanel && _panelIndex == 4,
                    repl: true,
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
          Flexible(
            flex: 2,
            child: Text(
              _operationStatus,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11),
            ),
          ),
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

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 1100;
            final width = wide
                ? constraints.maxWidth * 6 / 11
                : constraints.maxWidth;
            final height = wide
                ? constraints.maxHeight
                : constraints.maxHeight * 3 / 5;
            final visible = source != null && _showDebugger;

            return Stack(
              children: [
                Positioned.fill(
                  right: visible && wide ? width + 1 : 0,
                  bottom: visible && !wide ? height + 1 : 0,
                  child: workspace,
                ),
                if (source != null)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    width: width,
                    height: height,
                    child: Offstage(
                      offstage: !visible,
                      child: ExcludeFocus(
                        excluding: !visible,
                        child: DebuggerPanel(
                          key: ValueKey('debugger:$source'),
                          sourcePath: source,
                          session: _debugWorkspace.debugger,
                          autoStart: false,
                          embedded: true,
                          onClose: _closeDebugging,
                          onRestart: _restartDebugging,
                          onHide: () => setState(() => _showDebugger = false),
                        ),
                      ),
                    ),
                  ),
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
        const SingleActivator(LogicalKeyboardKey.f5): () {
          if (!_debugWorkspace.active) {
            _compilerOperation('run');
          } else if (_debugWorkspace.debugger.canResume) {
            _debugWorkspace.debugger.send('continue');
          }
        },
        const SingleActivator(LogicalKeyboardKey.f6): () {
          if (_debugWorkspace.debugger.canResume) {
            _debugWorkspace.debugger.send('continue');
          } else if (_debugWorkspace.running) {
            _debugWorkspace.debugger.send('pause');
          }
        },
        const SingleActivator(LogicalKeyboardKey.f10): () {
          if (_debugWorkspace.paused) _debugWorkspace.debugger.send('stepOver');
        },
        const SingleActivator(LogicalKeyboardKey.f11): () {
          if (_debugWorkspace.paused) _debugWorkspace.debugger.send('stepInto');
        },
        const SingleActivator(LogicalKeyboardKey.f11, shift: true): () {
          if (_debugWorkspace.paused) _debugWorkspace.debugger.send('stepOut');
        },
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
                                    onSelect: _activate,
                                    onClose: _canCloseTabs
                                        ? _closeDocument
                                        : null,
                                  ),
                                Expanded(
                                  child: _active == null
                                      ? _welcome()
                                      : CodeEditor(
                                          readOnly: !_canEdit,

                                          key: ValueKey(_active!.path),

                                          breakpoints: _debugWorkspace
                                              .breakpointsFor(_active!.path),
                                          unresolvedBreakpoints: {
                                            for (final line
                                                in _debugWorkspace
                                                    .breakpointsFor(
                                                      _active!.path,
                                                    ))
                                              if (_debugWorkspace.debugger
                                                      .breakpointVerified(
                                                        _active!.path,
                                                        line,
                                                      ) ==
                                                  false)
                                                line,
                                          },
                                          executionLine:
                                              _debugWorkspace.executionFile ==
                                                  _active!.path
                                              ? _debugWorkspace.executionLine
                                              : null,
                                          onToggleBreakpoint: !_active!.isSource
                                              ? null
                                              : (line) {
                                                  final document = _active;

                                                  if (document == null ||
                                                      !document.name
                                                          .toLowerCase()
                                                          .endsWith('.flexx')) {
                                                    return;
                                                  }

                                                  _debugWorkspace
                                                      .toggleBreakpoint(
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
                                ],
                                Offstage(
                                  offstage:
                                      !_showPanel ||
                                      constraints.maxHeight < 300,
                                  child: SizedBox(
                                    height: panelHeight,
                                    child: _bottomPanel(),
                                  ),
                                ),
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

    _lifecycle.dispose();

    _outputTimer?.cancel();
    _compilerSession.dispose();
    _optimizer?.dispose();

    for (final document in _documents) {
      document.dispose();
    }

    super.dispose();
  }
}
