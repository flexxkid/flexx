import 'package:shared_preferences/shared_preferences.dart';

class StudioPreferences {
  late final SharedPreferencesAsync _preferences = SharedPreferencesAsync();

  Future<double> fontSize() async {
    final value = await _preferences.getDouble('editor.fontSize');

    return (value ?? 14.0).clamp(10.0, 28.0).toDouble();
  }

  Future<void> setFontSize(double value) async {
    await _preferences.setDouble(
      'editor.fontSize',
      value.clamp(10.0, 28.0).toDouble(),
    );
  }

  Future<String?> workspace() {
    return _preferences.getString('workspace.path');
  }

  Future<List<String>> openFiles() async {
    return await _preferences.getStringList('workspace.openFiles') ?? [];
  }

  Future<String?> activeFile() {
    return _preferences.getString('workspace.activeFile');
  }

  Future<List<String>> recentWorkspaces() async {
    return await _preferences.getStringList('workspace.recent') ?? [];
  }

  Future<void> rememberWorkspace(String path) async {
    final recent = await recentWorkspaces();

    recent.removeWhere((item) => item == path);
    recent.insert(0, path);

    await _preferences.setStringList(
      'workspace.recent',
      recent.take(10).toList(),
    );

    await _preferences.setString('workspace.path', path);
  }

  Future<void> saveSession({
    required String? workspace,
    required List<String> files,
    required String? activeFile,
  }) async {
    if (workspace != null) {
      await _preferences.setString('workspace.path', workspace);
    } else {
      await _preferences.remove('workspace.path');
    }

    await _preferences.setStringList('workspace.openFiles', files);

    if (activeFile != null) {
      await _preferences.setString('workspace.activeFile', activeFile);
    } else {
      await _preferences.remove('workspace.activeFile');
    }
  }
}
