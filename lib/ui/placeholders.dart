import 'dart:convert';

import 'package:flutter/material.dart';

import '../backup.dart';
import '../db/dao.dart';
import '../db/db.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'groups.dart';
import 'widgets.dart';

class ExamsPage extends StatefulWidget {
  const ExamsPage({super.key});

  @override
  State<ExamsPage> createState() => _ExamsPageState();
}

class _ExamsPageState extends State<ExamsPage> {
  int tick = 0;
  int assignTick = 0;

  @override
  void initState() {
    super.initState();
    AppState.I.addListener(_onState);
  }

  @override
  void dispose() {
    AppState.I.removeListener(_onState);
    super.dispose();
  }

  void _onState() {
    if (AppState.I.tick != tick) {
      tick = AppState.I.tick;
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: 'Exams',
            subtitle: 'Build a paper, send it, and export it',
            actions: [
              if (AppState.I.canEdit)
                FilledButton.icon(
                  onPressed: () => AppState.I.newExam(),
                  icon: const Icon(Icons.add, size: 17),
                  label: const Text('New exam'),
                ),
            ],
          ),
          FutureBuilder<List<ExamRow>>(
            future: Dao.exams(),
            builder: (context, snap) {
              final list = snap.data ?? [];
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppCard(
                    title: 'Exams in the bank',
                    subtitle: '${list.length} exams',
                    child: Column(
                      children: [
                        for (final e in list)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                Container(
                                  width: 30,
                                  height: 30,
                                  decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(8)),
                                  child: const Icon(Icons.description_outlined, size: 15, color: T.indigo),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(e.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: T.ink)),
                                      Text('${e.code ?? ''} · ${e.questionCount} questions · ${e.durationMin} min',
                                          style: const TextStyle(fontSize: 10.5, color: T.muted)),
                                    ],
                                  ),
                                ),
                                Pill(e.status == 'published' ? 'Published' : 'Draft',
                                    color: e.status == 'published' ? T.green : T.amber,
                                    bg: e.status == 'published' ? T.greenSoft : T.amberSoft),
                                const SizedBox(width: 8),
                                TextButton.icon(
                                  onPressed: () => AppState.I.openPaper(e.id),
                                  icon: const Icon(Icons.description_outlined, size: 15),
                                  label: const Text('Paper'),
                                ),
                                if (AppState.I.canEdit)
                                  TextButton.icon(
                                    onPressed: () => AppState.I.openExam(e.id),
                                    icon: const Icon(Icons.edit_outlined, size: 15),
                                    label: const Text('Edit'),
                                  ),
                                if (AppState.I.canEdit)
                                  TextButton.icon(
                                    onPressed: () async {
                                      final ok = await showAssignDialog(context, e);
                                      if (ok && mounted) setState(() => assignTick++);
                                    },
                                    icon: const Icon(Icons.send_outlined, size: 15),
                                    label: const Text('Assign'),
                                  ),
                              ],
                            ),
                          ),
                        if (list.isEmpty)
                          const EmptyState(
                            icon: Icons.description_outlined,
                            title: 'No exams yet',
                            message: 'Use New exam to build your first paper.',
                          ),
                        const Divider(height: 20),
                        const Text(
                          'New exam builds a paper: pick the modules, pull in questions, set the marks, then open the paper for the A4 preview and the Word/Excel export.',
                          style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  AssignmentsCard(key: ValueKey('assignments-$tick-$assignTick')),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class MaterialsPage extends StatefulWidget {
  const MaterialsPage({super.key});

  @override
  State<MaterialsPage> createState() => _MaterialsPageState();
}

class _MaterialsPageState extends State<MaterialsPage> {
  List<MaterialItem>? items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await Dao.materials();
    if (mounted) setState(() => items = list);
  }

  Future<void> _open(MaterialItem m) async {
    final bytes = await Dao.materialBytes(m.id);
    if (!mounted) return;
    final isText = (m.mimeType ?? '').startsWith('text/');
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(m.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: SizedBox(
          width: 520,
          child: isText && bytes != null
              ? SingleChildScrollView(
                  child: Text(utf8.decode(bytes, allowMalformed: true),
                      style: const TextStyle(fontSize: 12.5, height: 1.6, fontFamily: 'monospace')),
                )
              : const Text(
                  'This file is stored in the database. The in-app viewer for PDF, slides and images comes with the Materials screen in the next build.',
                  style: TextStyle(fontSize: 13, height: 1.5),
                ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = items;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: 'Materials',
            subtitle: list == null ? 'Loading...' : '${list.length} files stored with the modules',
          ),
          AppCard(
            title: 'Files',
            subtitle: 'Module and topic material stored inside medq.db',
            child: list == null
                ? const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
                : list.isEmpty
                    ? const EmptyState(
                        icon: Icons.folder_outlined,
                        title: 'No files yet',
                        message: 'Upload material from a module page.',
                      )
                    : Column(
                        children: [
                          for (final m in list)
                            InkWell(
                              onTap: () => _open(m),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 9),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 30,
                                      height: 30,
                                      decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(8)),
                                      child: const Icon(Icons.insert_drive_file_outlined, size: 15, color: T.indigo),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(m.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: T.ink)),
                                          Text('${m.moduleName ?? ''} · ${m.topicName ?? 'No topic'} · ${(m.sizeBytes / 1024).toStringAsFixed(0)} KB',
                                              style: const TextStyle(fontSize: 10.5, color: T.muted)),
                                        ],
                                      ),
                                    ),
                                    const Icon(Icons.chevron_right, size: 18, color: T.faint),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
          ),
        ],
      ),
    );
  }
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  String? location;

  @override
  void initState() {
    super.initState();
    Db.backend().then((b) async {
      final d = await b.describe();
      if (mounted) setState(() => location = d);
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PageHeader(title: 'Settings', subtitle: 'Database, backup and appearance'),
          AppCard(
            title: 'Database',
            subtitle: 'One local SQLite file: medq.db',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Everything lives in a single SQLite database on this device.',
                  style: TextStyle(fontSize: 13, color: T.inkSoft, height: 1.55),
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFFF7F8FC), borderRadius: BorderRadius.circular(10), border: Border.all(color: T.border)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Database location', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: T.muted)),
                      const SizedBox(height: 4),
                      SelectableText(location ?? 'Loading...',
                          style: const TextStyle(fontSize: 12.5, color: T.ink, fontFamily: 'monospace')),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    OutlinedButton(onPressed: () => AppState.I.go(5), child: const Text('Import & Export')),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const AppCard(
            title: 'Backup',
            subtitle: 'One file with everything inside it',
            child: BackupButtons(),
          ),
          const SizedBox(height: 16),
          AppCard(
            title: 'This device',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'On Windows the whole database is the medq.db file that sits next to MedQ.exe, so copying that file is also a full backup.',
                  style: TextStyle(fontSize: 13, color: T.inkSoft, height: 1.55),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
