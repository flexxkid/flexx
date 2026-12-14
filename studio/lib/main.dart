import 'package:flutter/material.dart';

import 'core/settings/studio_preferences.dart';

import 'core/theme/studio_theme.dart';
import 'features/shell/studio_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  runApp(const FlexxStudio());
}

class FlexxStudio extends StatefulWidget {
  final bool detectCompiler;

  const FlexxStudio({super.key, this.detectCompiler = true});

  @override
  State<FlexxStudio> createState() => _FlexxStudioState();
}

class _FlexxStudioState extends State<FlexxStudio> {
  ThemeMode _themeMode = ThemeMode.dark;

  final _preferences = StudioPreferences();

  @override
  void initState() {
    super.initState();

    if (widget.detectCompiler) {
      _restoreTheme();
    }
  }

  int _themeRevision = 0;
  Future<void> _pendingThemeSave = Future.value();

  Future<void> _restoreTheme() async {
    final revision = _themeRevision;
    try {
      final value = await _preferences.theme();

      if (!mounted || revision != _themeRevision) return;

      setState(() {
        _themeMode = value == 'light' ? ThemeMode.light : ThemeMode.dark;
      });
    } catch (error) {
      debugPrint('Unable to restore theme: $error');
    }
  }

  void _toggleTheme() {
    _themeRevision++;
    setState(() {
      _themeMode = _themeMode == ThemeMode.dark
          ? ThemeMode.light
          : ThemeMode.dark;
    });

    if (widget.detectCompiler) {
      final mode = _themeMode;
      _pendingThemeSave = _pendingThemeSave.then((_) => _persistTheme(mode));
    }
  }

  Future<void> _persistTheme(ThemeMode mode) async {
    try {
      await _preferences.setTheme(mode == ThemeMode.light ? 'light' : 'dark');
    } catch (error) {
      debugPrint('Unable to save theme: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flexx Studio',
      debugShowCheckedModeBanner: false,
      theme: StudioTheme.light(),
      darkTheme: StudioTheme.dark(),
      themeMode: _themeMode,
      home: StudioShell(
        onToggleTheme: _toggleTheme,
        detectCompiler: widget.detectCompiler,
        flushTheme: () => _pendingThemeSave,
      ),
    );
  }
}
