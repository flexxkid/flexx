import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flexx_studio/core/models/editor_document.dart';
import 'package:flexx_studio/core/services/workspace_service.dart';

void main() {
  late Directory workspace;

  setUp(() {
    workspace = Directory.systemTemp.createTempSync('flexx-studio-test-');
  });

  tearDown(() {
    if (workspace.existsSync()) {
      workspace.deleteSync(recursive: true);
    }
  });

  test('creates a Flexx source file', () {
    final file = WorkspaceService.createFile(workspace.path, 'main');

    expect(file.existsSync(), isTrue);
    expect(file.path.endsWith('main.flexx'), isTrue);

    expect(file.readAsStringSync(), 'Flexx {\n\n}\n');
  });

  test('creates workspace directories', () {
    final folder = WorkspaceService.createFolder(workspace.path, 'modules');

    expect(folder.existsSync(), isTrue);
  });

  test('rejects duplicate files', () {
    WorkspaceService.createFile(workspace.path, 'main.flexx');

    expect(
      () => WorkspaceService.createFile(workspace.path, 'main.flexx'),
      throwsStateError,
    );
  });

  test('rejects directory traversal in file names', () {
    expect(
      () => WorkspaceService.createFile(workspace.path, '../outside.flexx'),
      throwsFormatException,
    );
  });

  test('lists directories before files', () {
    WorkspaceService.createFile(workspace.path, 'main.flexx');

    WorkspaceService.createFolder(workspace.path, 'modules');

    final entries = WorkspaceService.listDirectory(workspace.path);

    expect(entries.first, isA<Directory>());
    expect(entries.last, isA<File>());
  });

  test('tracks unsaved document changes', () {
    final document = EditorDocument(
      path: '${workspace.path}/main.flexx',
      content: 'Flexx {}',
    );

    addTearDown(document.dispose);

    expect(document.isDirty, isFalse);

    document.controller.text = 'Flexx { print "Hello"; }';

    expect(document.isDirty, isTrue);
  });

  test('saves document content to disk', () async {
    final file = WorkspaceService.createFile(workspace.path, 'main.flexx');

    final document = EditorDocument(
      path: file.path,
      content: file.readAsStringSync(),
    );

    addTearDown(document.dispose);

    document.controller.text = 'Flexx { print "Hello Flexx Studio"; }';

    await document.save();

    expect(document.isDirty, isFalse);

    expect(file.readAsStringSync(), document.controller.text);
  });

  test('calculates document line count', () {
    final document = EditorDocument(
      path: '${workspace.path}/main.flexx',
      content: 'Flexx {\n  print 10;\n}',
    );

    addTearDown(document.dispose);

    expect(document.lineCount, 3);
  });
}
