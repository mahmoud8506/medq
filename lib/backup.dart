import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'db/backend.dart';
import 'db/db.dart';
import 'state.dart';
import 'theme.dart';
import 'ui/save_file.dart';
import 'chapter_files.dart';
import 'ui/medq_dialog.dart';

/// Tables in the order they must be written back, so foreign keys resolve.
const _tables = [
  'semesters',
  'modules',
  'topics',
  'materials',
  'questions',
  'question_options',
  'question_subparts',
  'users',
  'groups',
  'group_members',
  'exams',
  'exam_questions',
  'exam_assignments',
  'attempts',
  'attempt_answers',
  'reviews',
  'settings',
];

/// Every table the database actually has, parents first so a restore can
/// write them back in order. Tables added later are picked up automatically
/// instead of being silently left out of the backup.
Future<List<String>> allTables() async {
  final db = await Db.backend();
  final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%'");
  final names = rows.map((r) => '${r['name']}').toList();
  final ordered = <String>[for (final t in _tables) if (names.contains(t)) t];
  for (final n in names) {
    if (!ordered.contains(n)) ordered.add(n);
  }
  return ordered;
}

/// The whole bank as one map: every table, every row, binary columns kept as
/// base64. Both the saved backup file and the automatic copies use this.
Future<Map<String, Object?>> backupPayload() async {
  final db = await Db.backend();
  final data = <String, Object?>{};
  for (final t in await allTables()) {
    final rows = await db.rawQuery('SELECT * FROM $t');
    data[t] = rows
        .map((r) => r.map((k, v) => MapEntry(k, v is List<int> ? {'\$b64': base64Encode(v)} : v)))
        .toList();
  }
  return {
    'app': 'MedQ',
    'version': 1,
    'exported_at': DateTime.now().toIso8601String(),
    'tables': data,
  };
}

/// Writes every table into one JSON file the user can keep or move to another
/// machine. The desktop launcher also keeps the real medq.db beside the exe;
/// this is the portable copy that works on the phone and in the browser too.
Future<String> exportBackup() async {
  final payload = await backupPayload();
  final bytes = Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent('  ').convert(payload)));
  final stamp = DateTime.now().toIso8601String().substring(0, 10);
  return saveBytes('MedQ backup $stamp.json', bytes);
}

/// Reads a backup and replaces the contents of the database with it.
Future<int> importBackup(List<int> bytes) async {
  final decoded = jsonDecode(utf8.decode(bytes));
  if (decoded is! Map || decoded['tables'] is! Map) {
    throw const FormatException('Not a MedQ backup');
  }
  return restorePayload(decoded as Map);
}

/// Puts a backup's rows back in place, replacing what is on this device.
Future<int> restorePayload(Map decoded) async {
  if (decoded['tables'] is! Map) {
    throw const FormatException('Not a MedQ backup');
  }
  final tables = decoded['tables'] as Map;
  final db = await Db.backend();
  final order = await allTables();
  var total = 0;
  // Delete children first, then write parents first.
  for (final t in order.reversed) {
    await db.execute('DELETE FROM $t');
  }
  for (final t in order) {
    final rows = tables[t];
    if (rows is! List) continue;
    for (final row in rows) {
      if (row is! Map) continue;
      final values = <String, Object?>{};
      row.forEach((k, v) {
        if (v is Map && v['\$b64'] is String) {
          values['$k'] = base64Decode(v['\$b64'] as String);
        } else {
          values['$k'] = v;
        }
      });
      await db.insert(t, values);
      total++;
    }
  }
  return total;
}

/// Small dialog that runs the backup and shows where the file went.
class BackupButtons extends StatefulWidget {
  const BackupButtons({super.key});

  @override
  State<BackupButtons> createState() => _BackupButtonsState();
}

class _BackupButtonsState extends State<BackupButtons> {
  bool busy = false;
  String? message;

  Future<void> _export() async {
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final where = await exportBackup();
      if (mounted) setState(() => message = 'Backup saved to $where');
    } catch (e) {
      if (mounted) setState(() => message = 'Could not save the backup: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'A backup holds every module, question, exam, account and result in one file. Keep it on a flash drive or send it to your new machine, then restore it there.',
          style: TextStyle(fontSize: 13, color: T.inkSoft, height: 1.55),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            FilledButton.icon(
              onPressed: busy ? null : _export,
              icon: const Icon(Icons.save_alt, size: 17),
              label: const Text('Save a backup'),
            ),
            const SizedBox(width: 10),
            OutlinedButton.icon(
              onPressed: busy ? null : () => restoreFlow(context),
              icon: const Icon(Icons.restore, size: 17),
              label: const Text('Restore from a backup'),
            ),
          ],
        ),
        if (message != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(color: T.greenSoft, borderRadius: BorderRadius.circular(10)),
              child: Text(message!, style: TextStyle(fontSize: 12, color: T.green)),
            ),
          ),
      ],
    );
  }
}

/// Picks a backup file, warns that it replaces everything, then restores it.
Future<void> restoreFlow(BuildContext context) async {
  final picked = await pickBackupFile();
  if (picked == null || !context.mounted) return;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => MedqAlertDialog(
      title: const Text('Replace everything with this backup?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      content: const Text(
        'The modules, books and their chapters, questions, exams, accounts and results on this device will be replaced by what is inside the backup file, and the chapters pictures are written back to their folders. This cannot be undone.',
        style: TextStyle(fontSize: 13, height: 1.5),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Restore')),
      ],
    ),
  );
  if (ok != true) return;
  final n = await importBackup(picked);
  // The books' pictures live in folders on the phone as well as in the backup,
  // so the folders are written back from the rows that were just restored.
  final pictures = await rebuildChapterImageFolders();
  AppState.I.refresh();
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(pictures == 0
          ? 'Restored $n rows from the backup.'
          : 'Restored $n rows from the backup, with $pictures chapter pictures written to their folders.')));
}

/// Lets the user pick the backup file on the browser or on a phone.
Future<List<int>?> pickBackupFile() async {
  final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['json']);
  final file = picked.firstOrNull;
  if (file == null) return null;
  try {
    return await file.readAsBytes();
  } catch (_) {
    return null;
  }
}
