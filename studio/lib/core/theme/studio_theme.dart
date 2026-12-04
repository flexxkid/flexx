import 'package:flutter/material.dart';

class StudioTheme {
  static const accent = Color(0xFF548DFA);

  static ThemeData dark() {
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: Brightness.dark,
    ).copyWith(surface: const Color(0xFF171A21), primary: accent);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: const Color(0xFF171A21),
      visualDensity: VisualDensity.compact,
      dividerColor: const Color(0xFF303640),
      tooltipTheme: const TooltipThemeData(
        waitDuration: Duration(milliseconds: 500),
      ),
    );
  }

  static ThemeData light() {
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: accent,
        brightness: Brightness.light,
      ),
      scaffoldBackgroundColor: const Color(0xFFF6F8FC),
      visualDensity: VisualDensity.compact,
    );
  }

  static Color panel(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF1D222B)
        : const Color(0xFFEDF1F7);
  }

  static Color editor(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFF14171D)
        : Colors.white;
  }

  static Color muted(BuildContext context) {
    return Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.60);
  }
}
