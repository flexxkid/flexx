import 'package:window_manager/legacy.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/theme/studio_theme.dart';
import 'features/shell/studio_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await windowManager.ensureInitialized();

  await windowManager.setPreventClose(true);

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

  late final SharedPreferencesAsync _preferences = SharedPreferencesAsync();

  @override
  void initState() {
    super.initState();

    if (widget.detectCompiler) {
      _restoreTheme();
    }
  }

  Future<void> _restoreTheme() async {
    try {
      final value = await _preferences.getString('studio.theme');

      if (!mounted) return;

      setState(() {
        _themeMode = value == 'light' ? ThemeMode.light : ThemeMode.dark;
      });
    } catch (error) {
      debugPrint('Unable to restore theme: $error');
    }
  }

  void _toggleTheme() {
    setState(() {
      _themeMode = _themeMode == ThemeMode.dark
          ? ThemeMode.light
          : ThemeMode.dark;
    });

    if (widget.detectCompiler) {
      _persistTheme();
    }
  }

  Future<void> _persistTheme() async {
    try {
      await _preferences.setString(
        'studio.theme',
        _themeMode == ThemeMode.light ? 'light' : 'dark',
      );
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
      ),
    );
  }
}
