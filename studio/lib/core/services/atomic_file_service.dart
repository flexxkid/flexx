import 'dart:convert';
import 'dart:io';

class FileConflictException implements Exception {
  final String path;

  const FileConflictException(this.path);

  @override
  String toString() {
    return 'The file has changed outside Flexx Studio: $path';
  }
}

class AtomicFileService {
  const AtomicFileService();

  static final _pending = <String, Future<void>>{};

  Future<void> write(
    String path,
    String content, {
    String? expectedContent,
  }) async {
    final file = File(path).absolute;
    final canonicalParent = await file.parent.resolveSymbolicLinks();
    final destination = File('$canonicalParent/${file.uri.pathSegments.last}');
    final previous = _pending[destination.path];
    final queue = previous ?? Future<void>.value();
    final write = queue.then(
      (_) => _write(destination, content, expectedContent),
      onError: (Object _, StackTrace _) =>
          _write(destination, content, expectedContent),
    );
    _pending[destination.path] = write;
    try {
      await write;
    } finally {
      if (identical(_pending[destination.path], write)) {
        _pending.remove(destination.path);
      }
    }
  }

  Future<void> _write(
    File destination,
    String content,
    String? expectedContent,
  ) async {
    final type = await FileSystemEntity.type(
      destination.path,
      followLinks: false,
    );

    if (type != FileSystemEntityType.notFound &&
        type != FileSystemEntityType.file) {
      throw FileSystemException(
        'Destination is not a regular file.',
        destination.path,
      );
    }

    if (type == FileSystemEntityType.file && expectedContent == null) {
      throw FileConflictException(destination.path);
    }

    final parent = destination.parent;

    if (!await parent.exists()) {
      throw FileSystemException(
        'Destination directory does not exist.',
        parent.path,
      );
    }

    final temporaryDirectory = await parent.createTemp('.flexx-save-');

    try {
      final temporary = File('${temporaryDirectory.path}/document');

      await temporary.writeAsBytes(utf8.encode(content), flush: true);

      // Preserve ordinary Unix permission bits when replacing
      // an existing document.
      if (Platform.isLinux && type == FileSystemEntityType.file) {
        final stat = await destination.stat();

        final permissions = (stat.mode & 0x1ff)
            .toRadixString(8)
            .padLeft(3, '0');

        final result = await Process.run('chmod', [
          permissions,
          temporary.path,
        ]);

        if (result.exitCode != 0) {
          throw FileSystemException(
            'Unable to preserve document permissions.',
            destination.path,
          );
        }
      }

      final currentType = await FileSystemEntity.type(
        destination.path,
        followLinks: false,
      );

      if (currentType != type) {
        throw FileConflictException(destination.path);
      }

      if (expectedContent != null) {
        if (!await destination.exists()) {
          throw FileConflictException(destination.path);
        }

        final current = await destination.readAsString();

        if (current != expectedContent) {
          throw FileConflictException(destination.path);
        }
      }

      await temporary.rename(destination.path);
    } finally {
      if (await temporaryDirectory.exists()) {
        await temporaryDirectory.delete(recursive: true);
      }
    }
  }
}
