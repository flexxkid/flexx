import 'dart:io';

import 'package:flexx_studio/core/models/editor_document.dart';
import 'package:flexx_studio/core/services/atomic_file_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory workspace;
  late File file;
  late EditorDocument document;

  setUp(() async {
    workspace = await Directory.systemTemp.createTemp(
      'flexx-editor-integrity-',
    );

    file = File('${workspace.path}/main.flexx');

    await file.writeAsString('original');

    document = EditorDocument(path: file.path, content: 'original');
  });

  tearDown(() async {
    document.dispose();

    await workspace.delete(recursive: true);
  });

  test('saves edited documents atomically', () async {
    document.controller.text = 'updated';

    expect(document.isDirty, isTrue);

    await document.save();

    expect(await file.readAsString(), 'updated');
    expect(document.isDirty, isFalse);
  });

  test('preserves external changes after a conflict', () async {
    document.controller.text = 'editor changes';

    await file.writeAsString('external changes');

    await expectLater(document.save(), throwsA(isA<FileConflictException>()));

    expect(await file.readAsString(), 'external changes');

    expect(document.controller.text, 'editor changes');

    expect(document.isDirty, isTrue);
    expect(document.isSaving, isFalse);
  });

  test('does not recreate an externally deleted document', () async {
    document.controller.text = 'editor changes';

    await file.delete();

    await expectLater(document.save(), throwsA(isA<FileConflictException>()));

    expect(await file.exists(), isFalse);
    expect(document.isDirty, isTrue);
  });

  test('save as preserves the original document', () async {
    document.controller.text = 'new content';

    final destination = '${workspace.path}/copy.flexx';

    await document.saveAs(destination);

    expect(await file.readAsString(), 'original');

    expect(await File(destination).readAsString(), 'new content');

    expect(document.path, destination);
    expect(document.isDirty, isFalse);
  });

  test('rejects concurrent saves', () async {
    document.controller.text = 'updated';

    final pending = document.save();

    await expectLater(document.save(), throwsA(isA<StateError>()));

    await pending;

    expect(await file.readAsString(), 'updated');
    expect(document.isSaving, isFalse);
  });

  test('edits during saving remain marked as unsaved', () async {
    document.controller.text = 'first edit';

    final pending = document.save();

    document.controller.text = 'second edit';

    await pending;

    expect(await file.readAsString(), 'first edit');

    expect(document.controller.text, 'second edit');

    expect(document.isDirty, isTrue);
  });
}
