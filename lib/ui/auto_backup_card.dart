import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../auto_backup.dart';
import '../backup.dart';
import '../db/dao.dart';
import '../state.dart';
import '../theme.dart';
import 'medq_dialog.dart';

/// The copies MedQ keeps on its own, and a one-tap restore from any of them.
class AutoBackupCard extends StatefulWidget {
  const AutoBackupCard({super.key});

  @override
  State<AutoBackupCard> createState() => _AutoBackupCardState();
}

class _AutoBackupCardState extends State<AutoBackupCard> {
  List<BackupCopy>? copies;
  bool busy = false;
  String? message;
  String freq = 'daily';
  String time = '21:00';
  DateTime? last;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await listBackups();
    final f = await backupFrequency();
    final t = await backupTimeOfDay();
    final raw = await Dao.setting('last_auto_backup');
    if (!mounted) return;
    setState(() {
      copies = list;
      freq = f;
      time = t;
      last = raw == null ? null : DateTime.tryParse(raw);
    });
  }

  Future<void> _pickTime() async {
    final bits = time.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.tryParse(bits.first) ?? 21, minute: bits.length > 1 ? (int.tryParse(bits[1]) ?? 0) : 0),
    );
    if (picked == null) return;
    final label = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    await Dao.setSetting('backup_time', label);
    if (mounted) setState(() => time = label);
  }

  Future<void> _exportFile() async {
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final where = await exportBackup();
      if (!mounted) return;
      setState(() {
        busy = false;
        message = 'A copy of the whole database was saved: $where';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        message = 'Could not save the file: $e';
      });
    }
  }

  Future<void> _importFile() async {
    final picked = await FilePicker.pickFiles(type: FileType.any);
    if (picked.isEmpty) return;
    final bytes = await picked.first.readAsBytes();
    if (bytes.isEmpty) return;
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: const Text('Replace everything with this file?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: const Text(
          'Importing a file replaces every module, question, exam and setting on this device with what the file holds. '
          'Anything that is not in the file is removed. A copy of the current state is taken first, so this can be undone.',
          style: TextStyle(fontSize: 13, height: 1.5),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Replace everything')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => busy = true);
    await backupNow(keep: 30);
    try {
      final rows = await importBackup(bytes);
      AppState.I.refresh();
      await AppState.I.loadTerms();
      if (!mounted) return;
      setState(() {
        busy = false;
        message = 'Imported $rows rows from the file.';
      });
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        message = 'Could not import that file: $e';
      });
    }
  }

  Future<void> _backupNow() async {
    setState(() {
      busy = true;
      message = null;
    });
    final copy = await backupNow();
    if (!mounted) return;
    setState(() {
      busy = false;
      message = copy == null
          ? 'This build keeps its data in the browser, so there is no folder for automatic copies here.'
          : 'A copy was saved just now (${copy.sizeLabel}).';
    });
    await _load();
  }

  Future<void> _restore(BackupCopy copy) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: const Text('Restore this copy?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: Text(
          'Everything on this device goes back to how it was on ${_when(copy.at)}. '
          'Anything added after that moment is removed. A copy of the current state is taken first, so this can be undone.',
          style: const TextStyle(fontSize: 13, height: 1.5),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Restore')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => busy = true);
    // Keep the state we are about to replace, so the restore is reversible.
    await backupNow(keep: 30);
    try {
      final rows = await restoreCopy(copy.path);
      AppState.I.refresh();
      await AppState.I.loadTerms();
      if (!mounted) return;
      setState(() {
        busy = false;
        message = 'Restored $rows rows from ${_when(copy.at)}.';
      });
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        message = 'Could not restore that copy: $e';
      });
    }
  }

  static String _when(DateTime at) {
    final now = DateTime.now();
    final sameDay = at.year == now.year && at.month == now.month && at.day == now.day;
    final time = '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    if (sameDay) return 'today at $time';
    final yesterday = now.subtract(const Duration(days: 1));
    if (at.year == yesterday.year && at.month == yesterday.month && at.day == yesterday.day) {
      return 'yesterday at $time';
    }
    return '${at.day}/${at.month}/${at.year} at $time';
  }

  @override
  Widget build(BuildContext context) {
    final list = copies;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'MedQ keeps its own copies of the whole bank on this device, on the rhythm below. '
          'The newest twelve are kept, and restoring one is a single tap.',
          style: TextStyle(fontSize: 13, color: T.inkSoft, height: 1.55),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Text('Frequency', style: TextStyle(fontSize: 12.5, color: T.muted)),
            const Spacer(),
            DropdownButton<String>(
              value: freq,
              underline: const SizedBox.shrink(),
              items: const [
                DropdownMenuItem(value: 'daily', child: Text('Daily', style: TextStyle(fontSize: 13))),
                DropdownMenuItem(value: 'weekly', child: Text('Weekly', style: TextStyle(fontSize: 13))),
                DropdownMenuItem(value: 'monthly', child: Text('Monthly', style: TextStyle(fontSize: 13))),
              ],
              onChanged: (v) async {
                if (v == null) return;
                await Dao.setSetting('backup_freq', v);
                if (mounted) setState(() => freq = v);
              },
            ),
          ],
        ),
        Row(
          children: [
            Text('Time of day', style: TextStyle(fontSize: 12.5, color: T.muted)),
            const Spacer(),
            TextButton.icon(
              onPressed: busy ? null : _pickTime,
              icon: const Icon(Icons.schedule, size: 16),
              label: Text(time, style: const TextStyle(fontSize: 13)),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            last == null ? 'No automatic backup yet.' : 'Last backup: ${_when(last!)}',
            style: TextStyle(fontSize: 12, color: T.faint),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: busy ? null : _backupNow,
              icon: const Icon(Icons.backup_outlined, size: 17),
              label: const Text('Back up now'),
            ),
            OutlinedButton.icon(
              onPressed: busy ? null : _exportFile,
              icon: const Icon(Icons.file_download_outlined, size: 17),
              label: const Text('Export a file'),
            ),
            OutlinedButton.icon(
              onPressed: busy ? null : _importFile,
              icon: const Icon(Icons.file_upload_outlined, size: 17),
              label: const Text('Import a file'),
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
        const SizedBox(height: 14),
        if (list == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (list.isEmpty)
          Text('No copies yet.', style: TextStyle(fontSize: 12.5, color: T.muted))
        else
          for (final c in list)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: T.borderSoft))),
              child: Row(
                children: [
                  Icon(Icons.history, size: 16, color: T.faint),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_when(c.at), style: TextStyle(fontSize: 12.5, color: T.ink)),
                        Text(c.sizeLabel, style: TextStyle(fontSize: 11, color: T.muted)),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: busy ? null : () => _restore(c),
                    child: const Text('Restore'),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}
