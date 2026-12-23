import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:share_plus/share_plus.dart';

import '../db/dao.dart';

/// Saving a generated file where the user can actually reach it.
///
/// On a phone the app's own folders sit under Android/data, which the file
/// manager hides, so the file goes to the public Download folder when the
/// system allows it and otherwise opens the share sheet (Files, Drive,
/// WhatsApp) so it can be kept or sent. On desktop it is written to Downloads.
/// [folders] puts the file in a subfolder chain under the MedQ folder, so the
/// term's own files sit together: MedQ / First term / Topics.
const _exportFolderKey = 'export_folder';
const _askedAllFilesKey = 'asked_all_files';

/// The MedQ folder at the root of the phone's storage, where every export goes
/// unless he picked another folder himself.
const medqRootFolder = '/storage/emulated/0/MedQ';
const _downloadFolder = '/storage/emulated/0/Download/MedQ';

/// The folder exports go to right now: his own choice if he made one, the MedQ
/// folder at the root of storage otherwise.
Future<String> exportFolderPath() async {
  if (!Platform.isAndroid) return '';
  try {
    final chosen = await Dao.setting(_exportFolderKey);
    if (chosen != null && chosen.trim().isNotEmpty) return chosen.trim();
  } catch (_) {}
  return medqRootFolder;
}

/// Remembers the folder he chose, or clears it back to the MedQ folder.
Future<void> setExportFolderPath(String? path) async {
  try {
    await Dao.setSetting(_exportFolderKey, path ?? '');
  } catch (_) {}
}

/// Writing to the root of storage needs "All files access" on Android 11 and
/// later. Asked once, on the first export; refused means Download instead.
Future<bool> _rootAccess() async {
  try {
    if (await Permission.manageExternalStorage.isGranted) return true;
    final asked = await Dao.setting(_askedAllFilesKey);
    if (asked == '1') return false;
    await Dao.setSetting(_askedAllFilesKey, '1');
    final status = await Permission.manageExternalStorage.request();
    return status.isGranted;
  } catch (_) {
    return false;
  }
}

/// Forgets that the permission was ever asked, so the next export asks again.
Future<void> allowAllFilesAgain() async {
  try {
    await Dao.setSetting(_askedAllFilesKey, '');
  } catch (_) {}
}

Future<String> saveBytes(String name, Uint8List bytes, {List<String> folders = const []}) async {
  if (Platform.isAndroid || Platform.isIOS) {
    if (Platform.isAndroid) {
      var base = await exportFolderPath();
      var note = '';
      if (base == medqRootFolder) {
        final ok = await _rootAccess();
        if (!ok) {
          base = _downloadFolder;
          note = ' (saved inside Download because All files access was not allowed)';
        }
      }
      try {
        var dir = Directory(base);
        for (final f in folders) {
          final clean = f.replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ').trim();
          if (clean.isEmpty) continue;
          dir = Directory('${dir.path}${Platform.pathSeparator}$clean');
        }
        if (!await dir.exists()) await dir.create(recursive: true);
        final target = File('${dir.path}${Platform.pathSeparator}$name');
        await target.writeAsBytes(bytes, flush: true);
        return '${target.path}$note';
      } catch (_) {
        // Fall through to the share sheet so the file is never simply lost.
      }
    }
    final tmp = await getTemporaryDirectory();
    final file = File('${tmp.path}${Platform.pathSeparator}$name');
    await file.writeAsBytes(bytes, flush: true);
    await Share.shareXFiles([XFile(file.path)], text: name);
    return 'the share sheet - pick Files, Drive or WhatsApp to keep $name';
  }

  Directory dir;
  try {
    dir = await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
  } catch (_) {
    dir = await getApplicationDocumentsDirectory();
  }
  var outDir = dir;
  if (folders.isNotEmpty) {
    for (final f in folders) {
      final clean = f.replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ').trim();
      if (clean.isEmpty) continue;
      outDir = Directory('${outDir.path}${Platform.pathSeparator}$clean');
    }
    if (!await outDir.exists()) await outDir.create(recursive: true);
  }
  final file = File('${outDir.path}${Platform.pathSeparator}$name');
  await file.writeAsBytes(bytes, flush: true);
  // Open it straight away with whatever program handles that file type, so he
  // sees the exported paper or sheet instead of only a path.
  await openSavedFile(file.path);
  return file.path;
}

/// Opens a saved file in the system's default program. Best effort: a failure
/// here never affects the saved file itself.
Future<void> openSavedFile(String path) async {
  try {
    if (Platform.isWindows) {
      await Process.run('explorer.exe', [path]);
    } else if (Platform.isMacOS) {
      await Process.run('open', [path]);
    } else if (Platform.isLinux) {
      await Process.run('xdg-open', [path]);
    }
  } catch (_) {
    // No default program, or the system refused: the file is still saved.
  }
}
