import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class StudioPreferences {
  static final _preferences = SharedPreferencesAsync();
  static Future<void> _pending = Future.value();

  // The Linux preference backend writes the whole settings file. Serialize
  // updates from the shell, theme and debugger through the same queue.
  static Future<void> _write(Future<void> Function() action) {
    final operation = _pending.then((_) => action());
    _pending = operation.catchError((Object _) {});
    return operation;
  }

  static Future<void> flush() => _pending;

  Future<String?> theme() => _preferences.getString('studio.theme');

  Future<void> setTheme(String theme) =>
      _write(() => _preferences.setString('studio.theme', theme));

  Future<String?> breakpoints() =>
      _preferences.getString('studio.debugger.breakpoints');

  Future<void> setBreakpoints(String data) =>
      _write(() => _preferences.setString('studio.debugger.breakpoints', data));

  Future<double> fontSize() async {
    final value = await _preferences.getDouble('editor.fontSize');
    return (value ?? 14.0).clamp(10.0, 28.0).toDouble();
  }

  Future<void> setFontSize(double value) => _write(
    () => _preferences.setDouble(
      'editor.fontSize',
      value.clamp(10.0, 28.0).toDouble(),
    ),
  );

  Future<({String? workspace, List<String> files, String? active})>
  session() async {
    final saved = await _preferences.getString('workspace.session');
    if (saved != null) {
      final json = jsonDecode(saved) as Map<String, dynamic>;
      return (
        workspace: json['workspace'] as String?,
        files: (json['files'] as List).whereType<String>().toList(),
        active: json['active'] as String?,
      );
    }
    return (
      workspace: await _preferences.getString('workspace.path'),
      files: await _preferences.getStringList('workspace.openFiles') ?? [],
      active: await _preferences.getString('workspace.activeFile'),
    );
  }

  Future<List<String>> recentWorkspaces() async {
    return await _preferences.getStringList('workspace.recent') ?? [];
  }

  Future<void> rememberWorkspace(String path) => _write(() async {
    final recent = await recentWorkspaces();
    recent.removeWhere((item) => item == path);
    recent.insert(0, path);
    await _preferences.setStringList(
      'workspace.recent',
      recent.take(10).toList(),
    );
  });

  Future<void> saveSession({
    required String? workspace,
    required List<String> files,
    required String? activeFile,
  }) => _write(
    () => _preferences.setString(
      'workspace.session',
      jsonEncode({
        'workspace': workspace,
        'files': files,
        'active': activeFile,
      }),
    ),
  );
}
