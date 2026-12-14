import 'dart:io';

import 'package:flutter/material.dart';

import '../../core/services/workspace_service.dart';
import '../../core/theme/studio_theme.dart';

class FileExplorer extends StatefulWidget {
  final String? workspace;
  final String? activeFile;

  final ValueChanged<String> onOpenFile;
  final ValueChanged<String> onNewFile;
  final ValueChanged<String> onNewFolder;
  final VoidCallback onOpenWorkspace;

  final int revision;

  const FileExplorer({
    super.key,
    required this.workspace,
    required this.activeFile,
    required this.onOpenFile,
    required this.onNewFile,
    required this.onNewFolder,
    required this.onOpenWorkspace,
    required this.revision,
  });

  @override
  State<FileExplorer> createState() => _FileExplorerState();
}

class _FileExplorerState extends State<FileExplorer> {
  final Set<String> _expanded = {};

  final _listings = <String, Future<List<FileSystemEntity>>>{};

  @override
  void didUpdateWidget(covariant FileExplorer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.revision != widget.revision) _listings.clear();
  }

  Widget _directory(String path, int depth) {
    return FutureBuilder(
      future: _listings.putIfAbsent(
        path,
        () => WorkspaceService.readDirectory(path),
      ),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              'Unable to read directory.\n${snapshot.error}',
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          );
        }
        final entities = snapshot.data;
        if (entities == null) return const LinearProgressIndicator();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [for (final entity in entities) _entry(entity, depth)],
        );
      },
    );
  }

  Widget _entry(FileSystemEntity entity, int depth) {
    final name = WorkspaceService.nameOf(entity);

    final directory = entity is Directory;
    final expanded = _expanded.contains(entity.path);

    final active = widget.activeFile == entity.path;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: active
              ? StudioTheme.accent.withValues(alpha: 0.15)
              : Colors.transparent,
          child: InkWell(
            onTap: () {
              if (directory) {
                setState(() {
                  if (expanded) {
                    _expanded.remove(entity.path);
                  } else {
                    _expanded.add(entity.path);
                  }
                });
              } else {
                widget.onOpenFile(entity.path);
              }
            },
            child: Padding(
              padding: EdgeInsets.only(
                left: 8 + depth.clamp(0, 5) * 12.0,
                right: 6,
                top: 6,
                bottom: 6,
              ),
              child: Row(
                children: [
                  Icon(
                    directory
                        ? expanded
                              ? Icons.expand_more
                              : Icons.chevron_right
                        : Icons.arrow_right,
                    size: 15,
                    color: StudioTheme.muted(context),
                  ),
                  const SizedBox(width: 3),
                  Icon(
                    directory
                        ? expanded
                              ? Icons.folder_open_outlined
                              : Icons.folder_outlined
                        : name.endsWith('.flexx')
                        ? Icons.code
                        : name.endsWith('.fxb')
                        ? Icons.memory
                        : Icons.description_outlined,
                    color: directory
                        ? const Color(0xFFE1B45A)
                        : name.endsWith('.flexx')
                        ? StudioTheme.accent
                        : StudioTheme.muted(context),
                    size: 17,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      name,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  if (directory)
                    PopupMenuButton<String>(
                      tooltip: 'Folder actions',
                      padding: EdgeInsets.zero,
                      iconSize: 15,
                      onSelected: (action) {
                        if (action == 'file') {
                          widget.onNewFile(entity.path);
                        } else {
                          widget.onNewFolder(entity.path);
                        }

                        setState(() {
                          _expanded.add(entity.path);
                        });
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'file', child: Text('New file')),
                        PopupMenuItem(
                          value: 'folder',
                          child: Text('New folder'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
        if (directory && expanded) _directory(entity.path, depth + 1),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final workspace = widget.workspace;

    return ColoredBox(
      color: StudioTheme.panel(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 10),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'EXPLORER',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.4,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Open workspace',
                  onPressed: widget.onOpenWorkspace,
                  icon: const Icon(Icons.folder_open, size: 17),
                ),
                IconButton(
                  tooltip: 'Refresh explorer',
                  onPressed: () => setState(_listings.clear),
                  icon: const Icon(Icons.refresh, size: 17),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          if (workspace == null)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    const SizedBox(height: 20),
                    Icon(
                      Icons.folder_open_outlined,
                      size: 36,
                      color: StudioTheme.muted(context),
                    ),
                    const SizedBox(height: 16),
                    const Text('No workspace opened'),
                    const SizedBox(height: 10),
                    FilledButton.tonal(
                      onPressed: widget.onOpenWorkspace,
                      child: const Text('Open folder'),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Tooltip(
                      message: workspace,
                      child: Text(
                        WorkspaceService.nameOf(Directory(workspace)),
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'New file',
                    onPressed: () => widget.onNewFile(workspace),
                    icon: const Icon(Icons.note_add_outlined, size: 17),
                  ),
                  IconButton(
                    tooltip: 'New folder',
                    onPressed: () => widget.onNewFolder(workspace),
                    icon: const Icon(
                      Icons.create_new_folder_outlined,
                      size: 17,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(child: _directory(workspace, 0)),
            ),
          ],
        ],
      ),
    );
  }
}
