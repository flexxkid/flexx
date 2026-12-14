import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:flexx_studio/core/services/atomic_file_service.dart';

void main() {
  const service = AtomicFileService();

  late Directory workspace;

  setUp(() async {
    workspace = await Directory.systemTemp.createTemp('flexx-atomic-save-');
  });

  tearDown(() async {
    if (await workspace.exists()) {
      await workspace.delete(recursive: true);
    }
  });

  test('creates a new document', () async {
    final path = '${workspace.path}/main.flexx';

    await service.write(path, 'Flexx { print 42; }');

    expect(await File(path).readAsString(), 'Flexx { print 42; }');
  });

  test('replaces existing document content', () async {
    final file = File('${workspace.path}/main.flexx');

    await file.writeAsString('original');

    await service.write(file.path, 'updated', expectedContent: 'original');

    expect(await file.readAsString(), 'updated');
  });

  test('serializes competing saves and rejects the stale baseline', () async {
    final file = await File('${workspace.path}/main.flexx')
        .writeAsString('original');
    final outcomes = await Future.wait([
      for (final content in ['first', 'second'])
        service
            .write(file.path, content, expectedContent: 'original')
            .then<Object?>((_) => null, onError: (Object error) => error),
    ]);
    expect(outcomes.whereType<FileConflictException>(), hasLength(1));
    expect(await file.readAsString(), anyOf('first', 'second'));
  });

  test('protects an existing document when creating a new file', () async {
    final file = await File('${workspace.path}/main.flexx')
        .writeAsString('original');
    await expectLater(
      service.write(file.path, 'new'),
      throwsA(isA<FileConflictException>()),
    );
    expect(await file.readAsString(), 'original');
  });

  test('preserves Unicode source content', () async {
    final path = '${workspace.path}/unicode.flexx';

    const content = 'Flexx { print "Hello 😀"; }';

    await service.write(path, content);

    expect(await File(path).readAsString(), content);
  });

  test('supports paths containing spaces', () async {
    final path = '${workspace.path}/my source.flexx';

    await service.write(path, 'source');

    expect(await File(path).readAsString(), 'source');
  });

  test('supports empty documents', () async {
    final path = '${workspace.path}/empty.flexx';

    await service.write(path, '');

    expect(await File(path).readAsString(), '');
  });

  test('detects external document modification', () async {
    final file = File('${workspace.path}/main.flexx');

    await file.writeAsString('external changes');

    await expectLater(
      service.write(file.path, 'editor changes', expectedContent: 'original'),
      throwsA(isA<FileConflictException>()),
    );

    expect(await file.readAsString(), 'external changes');
  });

  test('detects externally deleted documents', () async {
    final path = '${workspace.path}/deleted.flexx';

    await expectLater(
      service.write(path, 'editor changes', expectedContent: 'original'),
      throwsA(isA<FileConflictException>()),
    );

    expect(await File(path).exists(), isFalse);
  });

  test('rejects a directory as a document destination', () async {
    await expectLater(
      service.write(workspace.path, 'invalid'),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('rejects missing parent directories', () async {
    final path = '${workspace.path}/missing/main.flexx';

    await expectLater(
      service.write(path, 'source'),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('rejects symbolic link destinations', () async {
    final target = File('${workspace.path}/target.flexx');

    await target.writeAsString('original');

    final link = Link('${workspace.path}/link.flexx');

    await link.create(target.path);

    await expectLater(
      service.write(link.path, 'updated'),
      throwsA(isA<FileSystemException>()),
    );

    expect(await target.readAsString(), 'original');
  }, skip: !Platform.isLinux);

  test('cleans temporary files after successful saves', () async {
    await service.write('${workspace.path}/main.flexx', 'source');

    final entries = await workspace.list().toList();

    expect(entries.length, 1);
    expect(entries.single, isA<File>());
  });

  test('cleans temporary files after save conflicts', () async {
    final file = File('${workspace.path}/main.flexx');

    await file.writeAsString('external changes');

    await expectLater(
      service.write(file.path, 'editor changes', expectedContent: 'original'),
      throwsA(isA<FileConflictException>()),
    );

    final entries = await workspace.list().toList();

    expect(entries.length, 1);
    expect(await file.readAsString(), 'external changes');
  });

  test('preserves existing Unix permission bits', () async {
    final file = File('${workspace.path}/main.flexx');

    await file.writeAsString('original');

    final chmod = await Process.run('chmod', ['640', file.path]);

    expect(chmod.exitCode, 0);

    final before = (await file.stat()).mode & 0x1ff;

    await service.write(file.path, 'updated', expectedContent: 'original');

    final after = (await file.stat()).mode & 0x1ff;

    expect(after, before);
  }, skip: !Platform.isLinux);
}
