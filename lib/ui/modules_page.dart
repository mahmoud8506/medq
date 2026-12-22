import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../material_store.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'material_viewer.dart';
import 'widgets.dart';

class ModulesPage extends StatefulWidget {
  const ModulesPage({super.key});

  @override
  State<ModulesPage> createState() => _ModulesPageState();
}

class _ModulesPageState extends State<ModulesPage> {
  List<Module>? modules;
  final _search = TextEditingController();
  int _tick = 0;
  List<Map<String, Object?>> termFiles = const [];

  @override
  void initState() {
    super.initState();
    _tick = AppState.I.tick;
    AppState.I.addListener(_onState);
    _load();
  }

  @override
  void dispose() {
    AppState.I.removeListener(_onState);
    _search.dispose();
    super.dispose();
  }

  void _onState() {
    if (AppState.I.tick != _tick) {
      _tick = AppState.I.tick;
      _load();
    }
  }

  Future<void> _load() async {
    final list = await Dao.modules_(query: _search.text);
    final termId = AppState.I.currentTermId;
    final files = termId == null ? const <Map<String, Object?>>[] : await Dao.termFiles(termId);
    if (mounted) {
      setState(() {
        modules = list;
        termFiles = files;
      });
    }
  }

  /// The course specification and other files that belong to the term itself.
  Future<void> _uploadTermFile() async {
    final termId = AppState.I.currentTermId;
    if (termId == null) return;
    final picked = await FilePicker.pickFiles(type: FileType.any);
    for (final f in picked) {
      final Uint8List bytes = await f.readAsBytes();
      if (bytes.isEmpty) continue;
      final path = await storeMaterialFile(f.name, bytes,
          moduleName: AppState.I.currentTerm?.name ?? 'Term', topicName: 'Course specification');
      await Dao.addTermFile(
        termId: termId,
        title: f.name.replaceAll(RegExp(r'\.[^.]+$'), ''),
        filename: f.name,
        mimeType: 'application/pdf',
        bytes: bytes,
        filePath: path,
      );
    }
    await _load();
  }

  Future<void> _openTermFile(Map<String, Object?> f) async {
    final bytes = await Dao.termFileBytes(f['id'] as int);
    if (!mounted) return;
    if (bytes != null && bytes.isNotEmpty) {
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => MaterialViewerPage(
          title: '${f['title'] ?? 'File'}',
          filename: f['filename'] as String?,
          mimeType: (f['mime_type'] as String?) ?? 'application/pdf',
          bytes: Uint8List.fromList(bytes),
        ),
      ));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('This file is not stored inside the app.')));
  }

  Widget _termFilesCard() {
    final term = AppState.I.currentTerm;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: AppCard(
        title: 'Course specification',
        subtitle: term == null ? 'Files for the active term' : 'Files for ${term.name}',
        trailing: TextButton.icon(
          onPressed: _uploadTermFile,
          icon: const Icon(Icons.upload_file, size: 15),
          label: const Text('Upload'),
        ),
        child: termFiles.isEmpty
            ? const Text(
                'Attach the course specification and any term-level document here; it stays with this term.',
                style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.5),
              )
            : Column(
                children: [
                  for (final f in termFiles)
                    InkWell(
                      onTap: () => _openTermFile(f),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            const Icon(Icons.description_outlined, size: 16, color: T.indigo),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '${f['filename'] ?? f['title']}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12.5, color: T.ink),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Remove',
                              onPressed: () async {
                                await Dao.deleteTermFile(f['id'] as int);
                                await _load();
                              },
                              icon: const Icon(Icons.close, size: 15, color: T.muted),
                              visualDensity: VisualDensity.compact,
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = modules;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: 'Modules',
            subtitle: 'Courses, modules and their topics',
            actions: [
              SizedBox(
                width: 240,
                child: SearchField(
                  controller: _search,
                  hint: 'Search modules',
                  width: 240,
                  onChanged: (_) => _load(),
                ),
              ),
              if (AppState.I.canEdit)
                FilledButton.icon(
                  onPressed: () => AppState.I.newModule(),
                  icon: const Icon(Icons.add, size: 17),
                  label: const Text('New module'),
                ),
            ],
          ),
          _termFilesCard(),
          if (list == null)
            const Padding(padding: EdgeInsets.only(top: 60), child: Center(child: CircularProgressIndicator()))
          else if (list.isEmpty)
            AppCard(
              child: EmptyState(
                icon: Icons.layers_outlined,
                title: 'No modules yet',
                message: 'Create your first module, then add topics and questions to it.',
                action: FilledButton.icon(
                  onPressed: () => AppState.I.newModule(),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('New module'),
                ),
              ),
            )
          else
            LayoutBuilder(builder: (context, c) {
              final wide = c.maxWidth >= 860;
              final gap = 14.0;
              final w = wide ? (c.maxWidth - gap) / 2 : c.maxWidth;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final m in list) SizedBox(width: w, child: _moduleCard(m)),
                ],
              );
            }),
        ],
      ),
    );
  }

  Widget _moduleCard(Module m) {
    final color = _hex(m.color);
    return InkWell(
      onTap: () => AppState.I.openModule(m.id),
      borderRadius: T.cardRadius,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: T.cardRadius,
          border: Border.all(color: T.border),
          boxShadow: T.cardShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(7)),
                  child: Text(m.code, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: color, letterSpacing: 0.3)),
                ),
                const Spacer(),
                Text('${m.questionCount} questions', style: const TextStyle(fontSize: 11.5, color: T.muted)),
                const SizedBox(width: 6),
                const Icon(Icons.chevron_right, size: 18, color: T.faint),
              ],
            ),
            const SizedBox(height: 10),
            Text(m.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: T.ink, letterSpacing: -0.2)),
            if ((m.description ?? '').isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(m.description!, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: T.muted, height: 1.45)),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                _miniStat(Icons.account_tree_outlined, '${m.topicCount} topics'),
                const SizedBox(width: 14),
                _miniStat(Icons.folder_outlined, '${m.materialCount} files'),
                const Spacer(),
                Text('${(m.coverage * 100).round()}% explained',
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: m.coverage >= 0.8 ? T.green : (m.coverage >= 0.5 ? T.amber : T.red))),
              ],
            ),
            const SizedBox(height: 8),
            CoverageBar(m.coverage, color: color),
          ],
        ),
      ),
    );
  }

  Widget _miniStat(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 13, color: T.faint),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 11.5, color: T.muted)),
      ],
    );
  }
}

const _legacyWarm = <String, String>{
  '#4F46E5': '#8C5A2B',
  '#0D9488': '#4B6B4A',
  '#7C3AED': '#6E4520',
  '#DB2777': '#B4552F',
  '#2563EB': '#9C6644',
  '#16A34A': '#5C6B3F',
  '#DC2626': '#A33A2A',
};

Color _hex(String hex) {
  final h = (_legacyWarm[hex.toUpperCase()] ?? hex).replaceAll('#', '');
  return Color(int.parse('FF$h', radix: 16));
}
