import 'package:flutter/material.dart';

import '../../core/models/editor_document.dart';
import '../../core/theme/studio_theme.dart';

class EditorTabs extends StatelessWidget {
  final List<EditorDocument> documents;
  final EditorDocument? active;

  final ValueChanged<EditorDocument> onSelect;
  final ValueChanged<EditorDocument>? onClose;

  const EditorTabs({
    super.key,
    required this.documents,
    required this.active,
    required this.onSelect,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 42,
      child: ColoredBox(
        color: StudioTheme.panel(context),
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: [
            for (final document in documents)
              Material(
                color: identical(document, active)
                    ? StudioTheme.editor(context)
                    : Colors.transparent,
                child: InkWell(
                  onTap: () => onSelect(document),
                  child: Container(
                    constraints: const BoxConstraints(
                      minWidth: 125,
                      maxWidth: 230,
                    ),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(
                          width: 2,
                          color: identical(document, active)
                              ? StudioTheme.accent
                              : Colors.transparent,
                        ),
                        right: BorderSide(
                          color: Theme.of(context).dividerColor,
                        ),
                      ),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.code,
                          color: StudioTheme.accent,
                          size: 17,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Tooltip(
                            message: document.path,
                            child: Text(
                              document.name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                        if (document.isDirty) ...[
                          const SizedBox(width: 8),
                          const Icon(
                            Icons.circle,
                            size: 7,
                            color: StudioTheme.accent,
                          ),
                        ],
                        const SizedBox(width: 5),
                        IconButton(
                          tooltip: 'Close ${document.name}',
                          onPressed: onClose == null || document.isSaving
                              ? null
                              : () => onClose!(document),
                          icon: const Icon(Icons.close, size: 15),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
