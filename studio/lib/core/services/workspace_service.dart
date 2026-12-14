import 'dart:io';

class WorkspaceService {
  static const ignoredNames = {'.git', '.dart_tool', '.idea', 'node_modules'};

  static String nameOf(FileSystemEntity entity) {
    return entity.path
        .split(Platform.pathSeparator)
        .where((part) => part.isNotEmpty)
        .last;
  }

  static List<FileSystemEntity> listDirectory(String path) =>
      _sortedEntries(Directory(path).listSync(followLinks: false));

  static Future<List<FileSystemEntity>> readDirectory(String path) async =>
      _sortedEntries(await Directory(path).list(followLinks: false).toList());

  static List<FileSystemEntity> _sortedEntries(List<FileSystemEntity> entries) {
    final entities = entries
        .where(
          (entity) =>
              !ignoredNames.contains(nameOf(entity)) &&
              (entity is Directory || entity is File),
        )
        .toList();

    entities.sort((first, second) {
      if (first is Directory && second is! Directory) {
        return -1;
      }

      if (first is! Directory && second is Directory) {
        return 1;
      }

      return nameOf(first)
          .toLowerCase()
          .compareTo(nameOf(second).toLowerCase());
    });

    return entities;
  }

  static String validateName(String name) {
    final value = name.trim();

    if (value.isEmpty ||
        value == '.' ||
        value == '..' ||
        value.contains('/') ||
        value.contains('\\') ||
        value.contains('\u0000')) {
      throw const FormatException('Invalid file or folder name.');
    }

    return value;
  }

  static File createFile(String directory, String name) {
    final validated = validateName(name);

    final filename = validated.contains('.') ? validated : '$validated.flexx';

    final path = '$directory${Platform.pathSeparator}$filename';

    if (FileSystemEntity.typeSync(path, followLinks: false) !=
        FileSystemEntityType.notFound) {
      throw StateError('A file or folder already exists: $filename');
    }

    final file = File(path);

    file.writeAsStringSync(filename.endsWith('.flexx') ? 'Flexx {\n\n}\n' : '');

    return file;
  }

  static Directory createFolder(String directory, String name) {
    final validated = validateName(name);

    final path = '$directory${Platform.pathSeparator}$validated';

    if (FileSystemEntity.typeSync(path, followLinks: false) !=
        FileSystemEntityType.notFound) {
      throw StateError('A file or folder already exists: $validated');
    }

    return Directory(path)..createSync();
  }
}
