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
import 'blueprint.dart';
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

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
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
                        for (final e in list) _examTile(e),
                        if (list.isEmpty)
                          const EmptyState(
                            icon: Icons.description_outlined,
                            title: 'No exams yet',
                            message: 'Use New exam to build your first paper.',
                          ),
                        const Divider(height: 20),
                        Text(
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

  /// One exam row: side by side on a wide screen, stacked on a phone.
  Widget _examTile(ExamRow e) {
    final info = Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(8)),
          child: Icon(Icons.description_outlined, size: 15, color: T.indigo),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(e.title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: T.ink)),
              Text('${e.code ?? ''} · ${e.questionCount} questions · ${e.durationMin} min',
                  style: TextStyle(fontSize: 10.5, color: T.muted)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Pill(e.status == 'published' ? 'Published' : 'Draft',
            color: e.status == 'published' ? T.green : T.amber,
            bg: e.status == 'published' ? T.greenSoft : T.amberSoft),
      ],
    );
    final actions = Wrap(
      spacing: 2,
      children: [
        TextButton.icon(
          onPressed: () => AppState.I.openPaper(e.id),
          icon: const Icon(Icons.description_outlined, size: 15),
          label: const Text('Paper'),
        ),
        TextButton.icon(
          onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => BlueprintPage(examId: e.id))),
          icon: const Icon(Icons.table_chart_outlined, size: 15),
          label: const Text('Blueprint'),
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
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: LayoutBuilder(
        builder: (context, c) {
          if (c.maxWidth < 620) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [info, Align(alignment: Alignment.centerRight, child: actions)],
            );
          }
          return Row(children: [Expanded(child: info), actions]);
        },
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
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open that link.')));
        }
      }
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('This material has no file or link.')));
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
                                      child: Icon(m.link != null && m.sizeBytes == 0 ? Icons.link : Icons.insert_drive_file_outlined,
                                          size: 15, color: T.indigo),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(m.title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: T.ink)),
                                          Text('${m.moduleName ?? ''} · ${m.topicName ?? 'Module level'} · ${_materialSize(m)}',
                                              style: TextStyle(fontSize: 10.5, color: T.muted)),
                                        ],
                                      ),
                                    ),
                                    Icon(Icons.chevron_right, size: 18, color: T.faint),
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
  if (m.sizeBytes < 1024 * 1024) return '${(m.sizeBytes / 1024).toStringAsFixed(1)} KB';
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
          const PageHeader(title: 'Settings', subtitle: 'Database, backup and appearance'),
          AppCard(
            title: 'Database',
            subtitle: 'One local SQLite file: medq.db',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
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
                      Text('Database location', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: T.muted)),
                      const SizedBox(height: 4),
                      SelectableText(location ?? 'Loading...',
                          style: TextStyle(fontSize: 12.5, color: T.ink, fontFamily: 'monospace')),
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
          AppCard(
            title: 'Material files',
            subtitle: 'Where the PDFs, slides and images are kept on this device',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFFF7F8FC), borderRadius: BorderRadius.circular(10), border: Border.all(color: T.border)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Folder', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: T.muted)),
                      const SizedBox(height: 4),
                      SelectableText(filesDir ?? 'Loading...',
                          style: TextStyle(fontSize: 12.5, color: T.ink, fontFamily: 'monospace')),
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
            subtitle: 'Five looks for the whole app, on the phone and on the desktop',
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
    if (loading) return const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator());
    if (items.isEmpty) {
      return Text('Nothing in the trash.', style: TextStyle(fontSize: 12.5, color: T.muted));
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
    final items = <(IconData, String, String, int)>[
      (Icons.description_outlined, 'Exams', 'Build papers, forms and blueprints', 4),
      (Icons.calendar_month_outlined, 'Study plan', 'The semester week by week, sessions and exam days', 10),
      (Icons.swap_horiz_rounded, 'Import & Export', 'Excel in and out, and the backup', 5),
      (Icons.folder_outlined, 'Materials', 'Every file stored in the app', 6),
      (Icons.settings_outlined, 'Settings', 'Database, trash, backup, accounts', 7),
      if (AppState.I.isAdmin) (Icons.people_outline_rounded, 'Users & roles', 'Who can edit and who can only read', 8),
      if (AppState.I.isAdmin) (Icons.groups_outlined, 'Groups', 'Student groups', 9),
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PageHeader(title: 'More', subtitle: 'Everything else in MedQ'),
          AppCard(
            child: Column(
              children: [
                for (final it in items)
                  InkWell(
                    onTap: () => AppState.I.go(it.$4),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(10)),
                            child: Icon(it.$1, size: 18, color: T.indigo),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(it.$2, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: T.ink)),
                                Text(it.$3, style: TextStyle(fontSize: 11.5, color: T.muted)),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right, size: 18, color: T.faint),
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


/// The five colour themes, each shown as a small strip of its own colours.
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
                  border: Border.all(color: active.id == p.id ? p.indigo : p.border, width: active.id == p.id ? 2 : 1),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(width: 18, height: 18, decoration: BoxDecoration(color: p.indigo, borderRadius: BorderRadius.circular(5))),
                        const SizedBox(width: 6),
                        Container(width: 12, height: 18, decoration: BoxDecoration(color: p.sidebarTop, borderRadius: BorderRadius.circular(4))),
                        const Spacer(),
                        if (active.id == p.id) Icon(Icons.check_circle, size: 16, color: p.indigo),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(p.name, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.ink)),
                    const SizedBox(height: 6),
                    Container(height: 5, decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(3), border: Border.all(color: p.border))),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Container(width: 22, height: 5, decoration: BoxDecoration(color: p.green, borderRadius: BorderRadius.circular(3))),
                        const SizedBox(width: 4),
                        Container(width: 14, height: 5, decoration: BoxDecoration(color: p.amber, borderRadius: BorderRadius.circular(3))),
                        const SizedBox(width: 4),
                        Container(width: 14, height: 5, decoration: BoxDecoration(color: p.red, borderRadius: BorderRadius.circular(3))),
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
      final picked = await FilePicker.getDirectoryPath(dialogTitle: 'Where should MedQ save exported files?');
      if (picked == null || picked.trim().isEmpty) return;
      await setExportFolderPath(picked.trim());
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Exports now go to ${picked.trim()}')));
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
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Exports go back to the MedQ folder')));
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
              : (p.isEmpty ? 'The browser always downloads to its own folder.' : p),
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
            TextButton(onPressed: _reset, child: const Text('Use the MedQ folder')),
          ],
        ),
      ],
    );
  }
}
