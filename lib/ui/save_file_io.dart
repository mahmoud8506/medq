import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Saving a generated file where the user can actually reach it.
///
/// On a phone the app's own folders sit under Android/data, which the file
/// manager hides, so the file goes to the public Download folder when the
/// system allows it and otherwise opens the share sheet (Files, Drive,
/// WhatsApp) so it can be kept or sent. On desktop it is written to Downloads.
/// [folders] puts the file in a subfolder chain under the MedQ folder, so the
/// term's own files sit together: MedQ / First term / Topics.
Future<String> saveBytes(String name, Uint8List bytes, {List<String> folders = const []}) async {
  if (Platform.isAndroid || Platform.isIOS) {
    // Public Download first: a real folder he can open from any file manager.
    try {
      final publicDir = Directory(Platform.isAndroid ? '/storage/emulated/0/Download' : '');
      if (publicDir.path.isNotEmpty && await publicDir.exists()) {
        var dir = Directory('${publicDir.path}${Platform.pathSeparator}MedQ');
        for (final f in folders) {
          final clean = f.replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ').trim();
          if (clean.isEmpty) continue;
          dir = Directory('${dir.path}${Platform.pathSeparator}$clean');
        }
        if (!await dir.exists()) await dir.create(recursive: true);
        final target = File('${dir.path}${Platform.pathSeparator}$name');
        await target.writeAsBytes(bytes, flush: true);
        return target.path;
      }
    } catch (_) {
      // Not allowed on this Android version; fall through to the share sheet.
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
