import '../../features/editor/flexx_highlighter.dart';

import 'dart:io';

import 'package:flutter/material.dart';

class EditorDocument {
  String path;
  final FlexxHighlighter controller;
  final ScrollController scrollController = ScrollController();

  String _savedContent;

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
    final content = controller.text;

    await File(path).writeAsString(content);

    _savedContent = content;
  }

  Future<void> saveAs(String destination) async {
    final content = controller.text;

    final file = File(destination);

    await file.writeAsString(content);

    path = await file.resolveSymbolicLinks();

    controller.enabled = path.endsWith('.flexx');

    _savedContent = content;
  }

  void dispose() {
    controller.dispose();
    scrollController.dispose();
  }
}
