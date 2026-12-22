import 'package:flutter/material.dart';

import '../auto_backup.dart';
import '../state.dart';
import '../theme.dart';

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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await listBackups();
    if (mounted) setState(() => copies = list);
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
      builder: (ctx) => AlertDialog(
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
        const Text(
          'MedQ keeps its own copies of the whole bank on this device: one when the app opens, at most twice a day, '
          'and the newest twelve are kept. Restoring one is a single tap, and the state it replaces is saved first.',
          style: TextStyle(fontSize: 13, color: T.inkSoft, height: 1.55),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: busy ? null : _backupNow,
            icon: const Icon(Icons.backup_outlined, size: 17),
            label: const Text('Back up now'),
          ),
        ),
        if (message != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Container(
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(color: T.greenSoft, borderRadius: BorderRadius.circular(10)),
              child: Text(message!, style: const TextStyle(fontSize: 12, color: T.green)),
            ),
          ),
        const SizedBox(height: 14),
        if (list == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (list.isEmpty)
          const Text('No copies yet.', style: TextStyle(fontSize: 12.5, color: T.muted))
        else
          for (final c in list)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 4),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: T.borderSoft))),
              child: Row(
                children: [
                  const Icon(Icons.history, size: 16, color: T.faint),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_when(c.at), style: const TextStyle(fontSize: 12.5, color: T.ink)),
                        Text(c.sizeLabel, style: const TextStyle(fontSize: 11, color: T.muted)),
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
