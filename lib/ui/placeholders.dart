import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'package:url_launcher/url_launcher.dart';

import '../backup.dart';
import 'auto_backup_card.dart';
import '../db/dao.dart';
import '../material_store.dart';
import '../db/db.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../bank_export.dart';
import 'blueprint.dart';
import 'medq_dialog.dart';
import 'groups.dart';
import 'material_viewer.dart';
import 'save_file.dart';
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

  /// Questions, not exams: one row per question with its type, marks, its
  /// options, the correct answer and its code, for every exam or for one.
  Future<void> _questionsToExcel() async {
    final list = await Dao.exams();
    if (!mounted) return;
    if (list.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No exams yet, so there are no exam questions to export.')));
      return;
    }
    var scope = -1;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => MedqDialog(
          title: 'Questions to Excel',
          subtitle: 'One row per question: its type, marks, options, the correct answer and its code.',
          saveLabel: 'Export',
          onCancel: () => Navigator.pop(ctx, false),
          onSave: () => Navigator.pop(ctx, true),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                initialValue: scope,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Which questions'),
                items: [
                  const DropdownMenuItem<int>(
                      value: -1, child: Text('All exams', style: TextStyle(fontSize: 13))),
                  for (final e in list)
                    DropdownMenuItem<int>(
                        value: e.id,
                        child: Text(e.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13))),
                ],
                onChanged: (v) => setLocal(() => scope = v ?? -1),
              ),
            ],
          ),
        ),
      ),
    );
    if (go != true) return;
    final questions = <Question>[];
    final seen = <int>{};
    final exams = scope == -1 ? list : list.where((e) => e.id == scope).toList();
    for (final e in exams) {
      for (final q in await Dao.examQuestions(e.id)) {
        if (seen.add(q.id)) questions.add(q);
      }
    }
    if (!mounted) return;
    if (questions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Those exams have no questions yet.')));
      return;
    }
    final name = scope == -1
        ? 'MedQ-all-exam-questions.xlsx'
        : 'MedQ-${exams.first.title.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-').toLowerCase()}-questions.xlsx';
    final where = await exportBankExcel(questions, fileName: name);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Saved ${questions.length} questions: $where')));
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PageHeader(
            title: 'Exams',
            subtitle: 'Build a paper, send it, and export it',
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: _questionsToExcel,
                icon: const Icon(Icons.grid_on_outlined, size: 16),
                label: const Text('Questions to Excel',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  side: BorderSide(color: T.border),
                  foregroundColor: T.inkSoft,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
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
                        for (final e in list) _examBlock(e),
                        if (list.isEmpty)
                          const EmptyState(
                            icon: Icons.description_outlined,
                            title: 'No exams yet',
                            message: 'Use New exam to build your first paper.',
                          ),
                        const SizedBox(height: 6),
                        Text(
                          'New exam builds a paper: pick the modules, pull in questions, set the marks, then open the paper for the A4 preview and the Word/Excel export.',
                          style: TextStyle(fontSize: 12, color: T.faint, height: 1.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  AssignmentsCard(key: ValueKey('assignments-$tick-$assignTick')),
                  const SizedBox(height: 16),
                  if (AppState.I.canEdit)
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: FilledButton.icon(
                        onPressed: () => AppState.I.newExam(),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('New exam',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  /// One exam as its own block: the title and the line under it, the draft or
  /// published pill, then the four labelled actions. Nothing here is a bare
  /// icon, and the four fit a 360dp screen by wrapping when they must.
  Widget _examBlock(ExamRow e) {
    final published = e.status == 'published';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: T.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 30,
                height: 30,
                decoration:
                    BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(8)),
                child: Icon(Icons.description_outlined, size: 15, color: T.indigo),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: T.ink)),
                    const SizedBox(height: 2),
                    Text(
                      [
                        if ((e.code ?? '').trim().isNotEmpty) e.code!.trim(),
                        '${e.questionCount} questions',
                        '${e.durationMin} min',
                      ].join(' · '),
                      style: TextStyle(fontSize: 10.5, color: T.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Pill(published ? 'Published' : 'Draft',
                  small: true,
                  color: published ? T.green : T.amber,
                  bg: published ? T.greenSoft : T.amberSoft),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _examAction('Paper', Icons.description_outlined, () => AppState.I.openPaper(e.id)),
              _examAction('Blueprint', Icons.table_chart_outlined,
                  () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => BlueprintPage(examId: e.id)))),
              if (AppState.I.canEdit)
                _examAction('Edit', Icons.edit_outlined, () => AppState.I.openExam(e.id)),
              if (AppState.I.canEdit)
                _examAction('Assign', Icons.send_outlined, () async {
                  final ok = await showAssignDialog(context, e);
                  if (ok && mounted) setState(() => assignTick++);
                }),
            ],
          ),
        ],
      ),
    );
  }

  Widget _examAction(String label, IconData icon, VoidCallback onTap) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 14),
      label: Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
        minimumSize: const Size(0, 34),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        side: BorderSide(color: T.border),
        foregroundColor: T.inkSoft,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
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
    if (bytes != null && bytes.isNotEmpty) {
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => MaterialViewerPage(
          title: m.title,
          filename: m.filename,
          mimeType: m.mimeType,
          bytes: Uint8List.fromList(bytes),
        ),
      ));
      return;
    }
    final link = m.link;
    if (link != null && link.isNotEmpty) {
      final uri = Uri.tryParse(link);
      if (uri != null) {
        final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (!ok && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Could not open that link.')));
        }
      }
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This material has no file or link.')));
  }

  @override
  Widget build(BuildContext context) {
    final list = items;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: 'Materials',
            subtitle: list == null
                ? 'Loading...'
                : '${list.length} files stored with the modules',
          ),
          AppCard(
            title: 'Files',
            subtitle: 'Module and topic material stored inside medq.db',
            child: list == null
                ? const Padding(
                    padding: EdgeInsets.all(30),
                    child: Center(child: CircularProgressIndicator()))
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
                                padding:
                                    const EdgeInsets.symmetric(vertical: 9),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 30,
                                      height: 30,
                                      decoration: BoxDecoration(
                                          color: T.indigoSoft,
                                          borderRadius:
                                              BorderRadius.circular(8)),
                                      child: Icon(
                                          m.link != null && m.sizeBytes == 0
                                              ? Icons.link
                                              : Icons
                                                  .insert_drive_file_outlined,
                                          size: 15,
                                          color: T.indigo),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(m.title,
                                              style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600,
                                                  color: T.ink)),
                                          Text(
                                              '${m.moduleName ?? ''} · ${m.topicName ?? 'Module level'} · ${_materialSize(m)}',
                                              style: TextStyle(
                                                  fontSize: 10.5,
                                                  color: T.muted)),
                                        ],
                                      ),
                                    ),
                                    Icon(Icons.chevron_right,
                                        size: 18, color: T.faint),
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

String _materialSize(MaterialItem m) {
  if (m.sizeBytes <= 0) return m.link != null ? 'link' : 'no file';
  if (m.sizeBytes < 1024) return '${m.sizeBytes} B';
  if (m.sizeBytes < 1024 * 1024)
    return '${(m.sizeBytes / 1024).toStringAsFixed(1)} KB';
  return '${(m.sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  String? location;
  String? filesDir;

  @override
  void initState() {
    super.initState();
    Db.backend().then((b) async {
      final d = await b.describe();
      if (mounted) setState(() => location = d);
    }).catchError((_) {});
    materialsDirLabel().then((d) {
      if (mounted) setState(() => filesDir = d);
    }).catchError((_) {});
  }

  Future<void> _openFilesFolder() async {
    final ok = await openMaterialsFolder();
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('The folder is ${filesDir ?? 'not available'}')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PageHeader(
              title: 'Settings', subtitle: 'Database, backup and appearance'),
          AppCard(
            title: 'Database',
            subtitle: 'One local SQLite file: medq.db',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Everything lives in a single SQLite database on this device.',
                  style:
                      TextStyle(fontSize: 13, color: T.inkSoft, height: 1.55),
                ),
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: const Color(0xFFF7F8FC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: T.border)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Database location',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: T.muted)),
                      const SizedBox(height: 4),
                      SelectableText(location ?? 'Loading...',
                          style: TextStyle(
                              fontSize: 12.5,
                              color: T.ink,
                              fontFamily: 'monospace')),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    OutlinedButton(
                        onPressed: () => AppState.I.go(5),
                        child: const Text('Import & Export')),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            title: 'Material files',
            subtitle:
                'Where the PDFs, slides and images are kept on this device',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                      color: const Color(0xFFF7F8FC),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: T.border)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Folder',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: T.muted)),
                      const SizedBox(height: 4),
                      SelectableText(filesDir ?? 'Loading...',
                          style: TextStyle(
                              fontSize: 12.5,
                              color: T.ink,
                              fontFamily: 'monospace')),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _openFilesFolder,
                  icon: const Icon(Icons.folder_open, size: 16),
                  label: const Text('Open folder'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const AppCard(
            title: 'Trash',
            subtitle: 'Deleted questions wait here until you clear them',
            child: TrashList(),
          ),
          const SizedBox(height: 16),
          const AppCard(
            title: 'Backup',
            subtitle: 'One file with everything inside it',
            child: BackupButtons(),
          ),
          const SizedBox(height: 16),
          const AppCard(
            title: 'Automatic backups',
            subtitle: 'Copies MedQ keeps by itself, one tap to go back to one',
            child: AutoBackupCard(),
          ),
          const SizedBox(height: 16),
          const AppCard(
            title: 'Export folder',
            subtitle: 'Where every exported file goes',
            child: ExportFolderCard(),
          ),
          const SizedBox(height: 16),
          const AppCard(
            title: 'Theme',
            subtitle:
                'Five looks for the whole app, on the phone and on the desktop',
            child: ThemePicker(),
          ),
          const SizedBox(height: 16),
          AppCard(
            title: 'This device',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'On Windows the whole database is the medq.db file that sits next to MedQ.exe, so copying that file is also a full backup.',
                  style:
                      TextStyle(fontSize: 13, color: T.inkSoft, height: 1.55),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Deleted questions, kept so a wrong delete can be undone.
class TrashList extends StatefulWidget {
  const TrashList({super.key});

  @override
  State<TrashList> createState() => _TrashListState();
}

class _TrashListState extends State<TrashList> {
  List<Map<String, Object?>> items = const [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await Dao.trash();
    if (mounted) {
      setState(() {
        items = rows;
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading)
      return const Padding(
          padding: EdgeInsets.all(12), child: LinearProgressIndicator());
    if (items.isEmpty) {
      return Text('Nothing in the trash.',
          style: TextStyle(fontSize: 12.5, color: T.muted));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Icon(Icons.delete_outline, size: 16, color: T.muted),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    (row['title'] ?? '') as String,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: T.ink),
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    await Dao.restoreTrash(row['id'] as int);
                    AppState.I.refresh();
                    await _load();
                  },
                  child: const Text('Restore'),
                ),
                IconButton(
                  tooltip: 'Delete for good',
                  onPressed: () async {
                    await Dao.purgeTrash(row['id'] as int);
                    await _load();
                  },
                  icon: Icon(Icons.close, size: 16, color: T.muted),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Everything that does not fit in the phone's bottom bar.
class MorePage extends StatelessWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context) {
    final items = <(IconData, String, int)>[
      (Icons.search_rounded, 'Search', 16),
      (Icons.event_note_outlined, 'Review plan', 17),
      (Icons.insights_outlined, 'This week', 19),
      (Icons.ios_share_rounded, 'Share', 18),
      (Icons.description_outlined, 'Exams', 4),
      (Icons.calendar_month_outlined, 'Teaching schedule', 15),
      (Icons.swap_horiz_rounded, 'Import & Export', 5),
      (Icons.folder_outlined, 'Materials', 6),
      (Icons.settings_outlined, 'Settings', 7),
      if (AppState.I.isAdmin) (Icons.people_outline_rounded, 'Users & roles', 8),
      if (AppState.I.isAdmin) (Icons.groups_outlined, 'Groups', 9),
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PageHeader(title: 'More', subtitle: 'Everything else in MedQ'),
          AppCard(
            child: LayoutBuilder(builder: (context, constraints) {
              final columns = constraints.maxWidth >= 900 ? 4 : constraints.maxWidth >= 600 ? 3 : 2;
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  mainAxisExtent: 112,
                ),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final item = items[index];
                  return Material(
                    color: T.card,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: T.border),
                    ),
                    child: InkWell(
                      onTap: () => AppState.I.go(item.$3),
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: T.indigoSoft,
                                borderRadius: BorderRadius.circular(11),
                              ),
                              child: Icon(item.$1, size: 20, color: T.indigo),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              item.$2,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: T.ink),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              );
            }),
          ),
        ],
      ),
    );
  }
}

class ThemePicker extends StatefulWidget {
  const ThemePicker({super.key});

  @override
  State<ThemePicker> createState() => _ThemePickerState();
}

class _ThemePickerState extends State<ThemePicker> {
  Future<void> _pick(MedQPalette p) async {
    T.use(p);
    await Dao.setSetting('theme', p.id);
    AppState.I.refresh();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final active = T.palette;
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 640;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final p in medqPalettes)
            InkWell(
              onTap: () => _pick(p),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: wide ? (c.maxWidth - 40) / 5 : (c.maxWidth - 10) / 2,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: p.canvas,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: active.id == p.id ? p.indigo : p.border,
                      width: active.id == p.id ? 2 : 1),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                            width: 18,
                            height: 18,
                            decoration: BoxDecoration(
                                color: p.indigo,
                                borderRadius: BorderRadius.circular(5))),
                        const SizedBox(width: 6),
                        Container(
                            width: 12,
                            height: 18,
                            decoration: BoxDecoration(
                                color: p.sidebarTop,
                                borderRadius: BorderRadius.circular(4))),
                        const Spacer(),
                        if (active.id == p.id)
                          Icon(Icons.check_circle, size: 16, color: p.indigo),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(p.name,
                        style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: p.ink)),
                    const SizedBox(height: 6),
                    Container(
                        height: 5,
                        decoration: BoxDecoration(
                            color: p.card,
                            borderRadius: BorderRadius.circular(3),
                            border: Border.all(color: p.border))),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Container(
                            width: 22,
                            height: 5,
                            decoration: BoxDecoration(
                                color: p.green,
                                borderRadius: BorderRadius.circular(3))),
                        const SizedBox(width: 4),
                        Container(
                            width: 14,
                            height: 5,
                            decoration: BoxDecoration(
                                color: p.amber,
                                borderRadius: BorderRadius.circular(3))),
                        const SizedBox(width: 4),
                        Container(
                            width: 14,
                            height: 5,
                            decoration: BoxDecoration(
                                color: p.red,
                                borderRadius: BorderRadius.circular(3))),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    });
  }
}

/// Where exports land: the MedQ folder at the root of the phone's storage by
/// default, or any folder he picks. Shows the real path so there is no doubt.
class ExportFolderCard extends StatefulWidget {
  const ExportFolderCard({super.key});

  @override
  State<ExportFolderCard> createState() => _ExportFolderCardState();
}

class _ExportFolderCardState extends State<ExportFolderCard> {
  String? path;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await exportFolderPath();
    if (mounted) setState(() => path = p);
  }

  Future<void> _choose() async {
    try {
      final picked = await FilePicker.getDirectoryPath(
          dialogTitle: 'Where should MedQ save exported files?');
      if (picked == null || picked.trim().isEmpty) return;
      await setExportFolderPath(picked.trim());
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Exports now go to ${picked.trim()}')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Could not use that folder: $e'),
        backgroundColor: const Color(0xFFB3261E),
      ));
    }
  }

  Future<void> _reset() async {
    await setExportFolderPath(null);
    await allowAllFilesAgain();
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Exports go back to the MedQ folder')));
  }

  @override
  Widget build(BuildContext context) {
    final p = path;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          p == null
              ? 'Reading the folder…'
              : (p.isEmpty
                  ? 'The browser always downloads to its own folder.'
                  : p),
          style: TextStyle(fontSize: 13, color: T.ink, height: 1.5),
        ),
        const SizedBox(height: 6),
        Text(
          'The first export asks once for All files access, which is what lets MedQ write to the root of the phone storage. '
          'If it is refused, files go to Download/MedQ instead and the message says so.',
          style: TextStyle(fontSize: 12, color: T.muted, height: 1.5),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _choose,
              icon: const Icon(Icons.folder_open_outlined, size: 16),
              label: const Text('Choose another folder'),
            ),
            TextButton(
                onPressed: _reset, child: const Text('Use the MedQ folder')),
          ],
        ),
      ],
    );
  }
}
