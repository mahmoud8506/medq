import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// A file name that is safe on Windows, Android and macOS.
String safeFileName(String name) => name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');

/// The MedQ Files folder: next to the program on desktop, under Documents on
/// the phone. Everything the doctor adds lands here, sorted by module.
Future<Directory> medqRoot() async {
  if (Platform.isAndroid) {
    try {
      final pub = Directory('/storage/emulated/0/Documents/MedQ Files');
      if (!pub.existsSync()) pub.createSync(recursive: true);
      if (pub.existsSync()) return pub;
    } catch (_) {}
    try {
      final ext = await getExternalStorageDirectory();
      if (ext != null) {
        final d = Directory('${ext.path}${Platform.pathSeparator}MedQ Files');
        if (!d.existsSync()) d.createSync(recursive: true);
        return d;
      }
    } catch (_) {}
    final docs = await getApplicationDocumentsDirectory();
    final d = Directory('${docs.path}${Platform.pathSeparator}MedQ Files');
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }
  final exeDir = File(Platform.resolvedExecutable).parent;
  final d = Directory('${exeDir.path}${Platform.pathSeparator}MedQ Files');
  if (!d.existsSync()) d.createSync(recursive: true);
  return d;
}

Future<Directory> materialsDir([String moduleName = 'Module', String? topicName]) async {
  final root = await medqRoot();
  var path = '${root.path}${Platform.pathSeparator}Materials${Platform.pathSeparator}${safeFileName(moduleName)}';
  if (topicName != null && topicName.trim().isNotEmpty) {
    path = '$path${Platform.pathSeparator}${safeFileName(topicName)}';
  }
  final d = Directory(path);
  if (!d.existsSync()) d.createSync(recursive: true);
  return d;
}

/// Moves a module folder when its name changes, returning the new path.
Future<String?> renameModuleFolder(String oldName, String newName) async {
  try {
    if (oldName == newName) return null;
    final root = await medqRoot();
    final old = Directory('${root.path}${Platform.pathSeparator}Materials${Platform.pathSeparator}${safeFileName(oldName)}');
    final target = Directory('${root.path}${Platform.pathSeparator}Materials${Platform.pathSeparator}${safeFileName(newName)}');
    if (!old.existsSync()) {
      if (!target.existsSync()) target.createSync(recursive: true);
      return target.path;
    }
    if (target.existsSync()) {
      // Merge into the existing folder.
      await for (final e in old.list()) {
        final name = e.path.split(Platform.pathSeparator).last;
        await e.rename('${target.path}${Platform.pathSeparator}$name');
      }
      try {
        old.deleteSync(recursive: true);
      } catch (_) {}
      return target.path;
    }
    final moved = await old.rename(target.path);
    return moved.path;
  } catch (_) {
    return null;
  }
}

Future<String> materialsDirLabel() async {
  try {
    final root = await medqRoot();
    return root.path;
  } catch (e) {
    return 'not available';
  }
}

/// Writes the file into MedQ Files/Materials/<module> and returns its path.
Future<String?> storeMaterialFile(String name, List<int> bytes,
    {String moduleName = 'Module', String? topicName}) async {
  try {
    final dir = await materialsDir(moduleName, topicName);
    final file = File('${dir.path}${Platform.pathSeparator}${safeFileName(name)}');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  } catch (_) {
    return null;
  }
}

/// Asks the desktop launcher to open the folder in the file manager.
Future<bool> openMaterialsFolder() async {
  try {
    final dir = await medqRoot();
    final res = await http.post(
      Uri.parse('/api/open-folder'),
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode({'path': dir.path}),
    );
    return res.statusCode == 200;
  } catch (_) {
    return false;
  }
}


/// Where a book's chapter pictures live: <root>/Book/<book>/<chapter>/.
Future<Directory> bookChapterDir(String bookName, String chapterName) async {
  final root = await medqRoot();
  final d = Directory('${root.path}${Platform.pathSeparator}Book'
      '${Platform.pathSeparator}${safeFileName(bookName)}'
      '${Platform.pathSeparator}${safeFileName(chapterName)}');
  if (!d.existsSync()) d.createSync(recursive: true);
  return d;
}

/// Saves one picture of a chapter into its folder and returns the path.
Future<String?> storeChapterImage(String name, List<int> bytes,
    {required String bookName, required String chapterName}) async {
  try {
    final dir = await bookChapterDir(bookName, chapterName);
    final file =
        File('${dir.path}${Platform.pathSeparator}${safeFileName(name)}');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  } catch (_) {
    return null;
  }
}

/// Removes a chapter's folder, with the pictures inside it.
Future<void> deleteChapterFolder(String bookName, String chapterName) async {
  try {
    final root = await medqRoot();
    final d = Directory('${root.path}${Platform.pathSeparator}Book'
        '${Platform.pathSeparator}${safeFileName(bookName)}'
        '${Platform.pathSeparator}${safeFileName(chapterName)}');
    if (d.existsSync()) d.deleteSync(recursive: true);
  } catch (_) {}
}
