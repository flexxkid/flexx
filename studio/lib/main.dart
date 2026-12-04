import 'package:flutter/material.dart';

import 'core/theme/studio_theme.dart';
import 'features/shell/studio_shell.dart';

void main() {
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

  void _toggleTheme() {
    setState(() {
      _themeMode = _themeMode == ThemeMode.dark
          ? ThemeMode.light
          : ThemeMode.dark;
    });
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
