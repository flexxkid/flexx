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

  Future<void> write(
    String path,
    String content, {
    String? expectedContent,
  }) async {
    final destination = File(path).absolute;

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

      await temporary.rename(destination.path);
    } finally {
      if (await temporaryDirectory.exists()) {
        await temporaryDirectory.delete(recursive: true);
      }
    }
  }
}
