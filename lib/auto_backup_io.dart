import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'backup.dart';
import 'db/dao.dart';

/// One copy of the bank sitting on the device.
class BackupCopy {
  final String path;
  final DateTime at;
  final int bytes;

  const BackupCopy({required this.path, required this.at, required this.bytes});

  String get name => path.split(Platform.pathSeparator).last;

  String get sizeLabel {
    if (bytes >= 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    if (bytes >= 1024) return '${(bytes / 1024).round()} KB';
    return '$bytes B';
  }
}

const _folder = 'medq_backups';
const _lastRunKey = 'last_auto_backup';

Future<Directory?> _dir() async {
  if (kIsWeb) return null;
  try {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}${Platform.pathSeparator}$_folder');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  } catch (e) {
    debugPrint('BACKUP FOLDER FAILED: $e');
    return null;
  }
}

/// The copies already on the device, newest first.
Future<List<BackupCopy>> listBackups() async {
  final dir = await _dir();
  if (dir == null) return const [];
  final out = <BackupCopy>[];
  try {
    await for (final f in dir.list()) {
      if (f is! File || !f.path.endsWith('.json')) continue;
      final stat = await f.stat();
      out.add(BackupCopy(path: f.path, at: stat.modified, bytes: stat.size));
    }
  } catch (e) {
    debugPrint('BACKUP LIST FAILED: $e');
  }
  out.sort((a, b) => b.at.compareTo(a.at));
  return out;
}

/// Writes a copy now and keeps the newest [keep] of them.
Future<BackupCopy?> backupNow({int keep = 12}) async {
  final dir = await _dir();
  if (dir == null) return null;
  try {
    final payload = await backupPayload();
    final now = DateTime.now();
    final stamp = '${now.year.toString().padLeft(4, '0')}'
        '${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}'
        '-${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}'
        '${now.second.toString().padLeft(2, '0')}';
    final file = File('${dir.path}${Platform.pathSeparator}medq-$stamp.json');
    await file.writeAsString(jsonEncode(payload), flush: true);
    await Dao.setSetting(_lastRunKey, now.toIso8601String());
    final copies = await listBackups();
    for (var i = keep; i < copies.length; i++) {
      try {
        await File(copies[i].path).delete();
      } catch (_) {}
    }
    final stat = await file.stat();
    return BackupCopy(path: file.path, at: stat.modified, bytes: stat.size);
  } catch (e) {
    debugPrint('BACKUP FAILED: $e');
    return null;
  }
}

/// Called when the app opens: a copy every [every] at most, quietly, without
/// asking and without opening anything.
Future<void> backupIfDue({Duration every = const Duration(hours: 12)}) async {
  if (kIsWeb) return;
  try {
    final last = await Dao.setting(_lastRunKey);
    final at = last == null ? null : DateTime.tryParse(last);
    if (at != null && DateTime.now().difference(at) < every) return;
    await backupNow();
  } catch (e) {
    debugPrint('BACKUP CHECK FAILED: $e');
  }
}

/// One-tap restore: puts the rows of that copy back and reports how many.
Future<int> restoreCopy(String path) async {
  final text = await File(path).readAsString();
  final decoded = jsonDecode(text);
  if (decoded is! Map) throw const FormatException('Not a MedQ backup');
  return restorePayload(decoded);
}

Future<void> deleteCopy(String path) async {
  try {
    await File(path).delete();
  } catch (_) {}
}
