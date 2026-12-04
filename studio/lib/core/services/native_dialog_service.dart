import 'dart:io';

import 'package:file_selector/file_selector.dart';

class NativeDialogService {
  static const sourceTypes = XTypeGroup(
    label: 'Flexx source files',
    extensions: ['flexx'],
  );

  static const artifactTypes = XTypeGroup(
    label: 'Flexx bytecode files',
    extensions: ['fxb'],
  );

  static String? initialDirectory(String? directory) {
    if (directory != null && Directory(directory).existsSync()) {
      return directory;
    }

    return Platform.environment['HOME'];
  }

  static Future<String?> selectWorkspace({String? directory}) {
    return getDirectoryPath(
      initialDirectory: initialDirectory(directory),
      confirmButtonText: 'Open workspace',
    );
  }

  static Future<List<String>> selectFiles({String? directory}) async {
    final files = await openFiles(
      initialDirectory: initialDirectory(directory),
      acceptedTypeGroups: const [
        sourceTypes,
        artifactTypes,
        XTypeGroup(label: 'All files'),
      ],
    );

    return files.map((file) => file.path).toList();
  }

  static Future<String?> saveLocation({
    String? directory,
    required String filename,
  }) async {
    final location = await getSaveLocation(
      initialDirectory: initialDirectory(directory),
      suggestedName: filename,
      confirmButtonText: 'Save',
    );

    return location?.path;
  }

  static Future<void> revealDirectory(String directory) async {
    final result = await Process.run('xdg-open', [directory]);

    if (result.exitCode != 0) {
      throw StateError(
        'Unable to open the system file manager: '
        '${result.stderr}',
      );
    }
  }
}
