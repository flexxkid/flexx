import 'package:flutter/material.dart';

import '../../core/models/compiler_diagnostic.dart';
import '../../core/theme/studio_theme.dart';

class ProblemsPanel extends StatelessWidget {
  final List<CompilerDiagnostic> diagnostics;
  final bool checked;
  final ValueChanged<CompilerDiagnostic>? onQuickFix;
  final ValueChanged<CompilerDiagnostic> onSelect;

  const ProblemsPanel({
    super.key,
    required this.diagnostics,
    required this.checked,
    required this.onSelect,
    this.onQuickFix,
  });

  @override
  Widget build(BuildContext context) {
    if (diagnostics.isEmpty) {
      return Center(
        child: Text(
          checked
              ? 'No compiler problems found.'
              : 'Run Check to validate your program.',
          style: TextStyle(color: StudioTheme.muted(context), fontSize: 12),
        ),
      );
    }

    return ListView.separated(
      itemCount: diagnostics.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final diagnostic = diagnostics[index];

        return ListTile(
          dense: true,
          leading: Icon(
            diagnostic.severity == 'error'
                ? Icons.error_outline
                : Icons.warning_amber_outlined,
            color: diagnostic.severity == 'error'
                ? Theme.of(context).colorScheme.error
                : Colors.orange,
            size: 19,
          ),
          title: Text(diagnostic.message, style: const TextStyle(fontSize: 12)),
          subtitle: Text(
            '${diagnostic.code}  •  '
            '${diagnostic.file}  '
            '[${diagnostic.line}:${diagnostic.column}]',
            style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
          ),
          onTap: () => onSelect(diagnostic),
          trailing: IconButton(
            tooltip: diagnostic.fix == null
                ? 'No automatic correction is available. Edit the source at the reported location.'
                : 'Preview Quick Fix',
            onPressed: diagnostic.fix == null || onQuickFix == null
                ? null
                : () => onQuickFix!(diagnostic),
            icon: const Icon(Icons.build_circle_outlined, size: 19),
          ),
        );
      },
    );
  }
}
