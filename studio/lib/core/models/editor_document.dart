import '../services/atomic_file_service.dart';
import '../../features/editor/flexx_highlighter.dart';

import 'dart:io';

import 'package:flutter/material.dart';

class EditorDocument {
  String path;
  final FlexxHighlighter controller;
  final ScrollController scrollController = ScrollController();

  String _savedContent;
  bool _saving = false;

  bool get isSaving => _saving;

  static const _fileService = AtomicFileService();

  EditorDocument({required this.path, required String content})
    : controller = FlexxHighlighter(
        text: content,
        enabled: path.endsWith('.flexx'),
      ),
      _savedContent = content;

  String get name => File(path).uri.pathSegments.last;

  bool get isDirty => controller.text != _savedContent;

  int get lineCount => '\n'.allMatches(controller.text).length + 1;

  int get line {
    final offset = controller.selection.extentOffset
        .clamp(0, controller.text.length)
        .toInt();

    return '\n'.allMatches(controller.text.substring(0, offset)).length + 1;
  }

  int get column {
    final offset = controller.selection.extentOffset
        .clamp(0, controller.text.length)
        .toInt();

    final before = controller.text.substring(0, offset);

    return offset - before.lastIndexOf('\n');
  }

  Future<void> save() async {
    if (_saving) {
      throw StateError('A document save is already active.');
    }

    _saving = true;

    try {
      final content = controller.text;

      await _fileService.write(path, content, expectedContent: _savedContent);

      _savedContent = content;
    } finally {
      _saving = false;
    }
  }

  Future<void> saveAs(String destination) async {
    if (_saving) {
      throw StateError('A document save is already active.');
    }

    _saving = true;

    try {
      final content = controller.text;
      final file = File(destination).absolute;

      final sameDestination = file.path == path;

      final expectedContent = sameDestination
          ? _savedContent
          : await file.exists()
          ? await file.readAsString()
          : null;

      await _fileService.write(
        file.path,
        content,
        expectedContent: expectedContent,
      );

      path = await file.resolveSymbolicLinks();

      controller.enabled = path.endsWith('.flexx');

      _savedContent = content;
    } finally {
      _saving = false;
    }
  }

  void dispose() {
    controller.dispose();
    scrollController.dispose();
  }
}
