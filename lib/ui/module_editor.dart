import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../db/dao.dart';
import '../material_fetch.dart';
import '../material_store.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'material_viewer.dart';
import 'widgets.dart';

const moduleColors = <String>['#8C5A2B', '#4B6B4A', '#B45309', '#6E4520', '#B4552F', '#9C6644', '#5C6B3F', '#A33A2A'];

class ModuleEditorPage extends StatefulWidget {
  final int? moduleId;
  const ModuleEditorPage({super.key, this.moduleId});

  @override
  State<ModuleEditorPage> createState() => _ModuleEditorPageState();
}

class _ModuleEditorPageState extends State<ModuleEditorPage> {
  final _name = TextEditingController();
  final _code = TextEditingController();
  final _desc = TextEditingController();
  final _folder = TextEditingController();
  String _color = moduleColors.first;
  List<Topic> topics = [];
  List<MaterialItem> materials = [];
  final Set<int> expandedTopics = {};
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    _desc.dispose();
    _folder.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (widget.moduleId != null) {
      final mods = await Dao.modules_();
      final m = mods.where((e) => e.id == widget.moduleId).firstOrNull;
      if (m != null) {
        _name.text = m.name;
        _code.text = m.code;
        if (_folder.text.isEmpty) _folder.text = m.folderName ?? m.name;
        _desc.text = m.description ?? '';
        _folder.text = m.folderName ?? m.name;
        _color = m.color;
      }
      topics = await Dao.topics(widget.moduleId!);
      materials = await Dao.materials(moduleId: widget.moduleId);
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty || _code.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Module name and code are required.')));
      return;
    }
    final folder = _folder.text.trim().isEmpty ? _name.text.trim() : _folder.text.trim();
    String? previousFolder;
    if (widget.moduleId != null) {
      final mods = await Dao.modules_();
      previousFolder = mods.where((e) => e.id == widget.moduleId).firstOrNull?.folderName;
      previousFolder ??= _name.text.trim();
    }
    final id = await Dao.saveModule(
      id: widget.moduleId,
      code: _code.text.trim().toUpperCase(),
      name: _name.text.trim(),
      description: _desc.text.trim().isEmpty ? null : _desc.text.trim(),
      color: _color,
      folderName: folder,
    );
    if (previousFolder != null && previousFolder != folder) {
      final newPath = await renameModuleFolder(previousFolder, folder);
      if (newPath != null) {
        final rows = await Dao.materialPaths(id);
        for (final row in rows) {
          final old = row['file_path'] as String?;
          if (old == null || old.isEmpty) continue;
          final name = old.split(RegExp(r'[\\/]')).last;
          await Dao.setMaterialPath(row['id'] as int, '$newPath${_sep()}$name');
        }
      }
    }
    AppState.I.refresh();
    if (!mounted) return;
    if (widget.moduleId == null) {
      AppState.I.moduleEditorId = id;
      await _load();
    }
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Module saved.')));
  }

  String _sep() => Platform.pathSeparator;

  Future<void> _addTopic() async {
    final id = widget.moduleId;
    if (id == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Save the module first, then add topics.')));
      return;
    }
    final name = await _textDialog(context, 'New topic', 'Topic name');
    if (name == null || name.trim().isEmpty) return;
    await Dao.addTopic(id, name.trim());
    topics = await Dao.topics(id);
    AppState.I.refresh();
    setState(() {});
  }

  Future<void> _renameTopic(Topic t) async {
    final name = await _textDialog(context, 'Rename topic', 'Topic name', initial: t.name);
    if (name == null || name.trim().isEmpty) return;
    await Dao.renameTopic(t.id, name.trim());
    topics = await Dao.topics(widget.moduleId!);
    AppState.I.refresh();
    setState(() {});
  }

  Future<void> _uploadMaterial({int? topicId}) async {
    final id = widget.moduleId;
    if (id == null) return;
    final files = await FilePicker.pickFiles(type: FileType.any);
    for (final f in files) {
      final Uint8List bytes = await f.readAsBytes();
      if (bytes.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not read ${f.name}. Pick the file again from storage.')),
          );
        }
        continue;
      }
      final path = await storeMaterialFile(f.name, bytes,
          moduleName: _folderName, topicName: _topicName(topicId));
      await Dao.addMaterial(
        moduleId: id,
        topicId: topicId,
        title: f.name.replaceAll(RegExp(r'\.[^.]+$'), ''),
        filename: f.name,
        mimeType: _mimeFor(f.name),
        bytes: bytes,
        filePath: path,
      );
    }
    materials = await Dao.materials(moduleId: id);
    AppState.I.refresh();
    if (mounted) setState(() {});
  }

  String _mimeFor(String name) {
    final ext = name.toLowerCase().split('.').last;
    return switch (ext) {
      'pdf' => 'application/pdf',
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      'ppt' => 'application/vnd.ms-powerpoint',
      'pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      'doc' => 'application/msword',
      'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'txt' => 'text/plain',
      _ => 'application/octet-stream',
    };
  }

  Future<void> _addLink({int? topicId}) async {
    final id = widget.moduleId;
    if (id == null) return;
    final ctrl = TextEditingController();
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add a link'),
        content: SizedBox(
          width: 470,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Paste a link to a file (PDF, slides, an image) and MedQ downloads it into the module, or keep the link as a reference for the topic.',
                style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.5),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                autofocus: true,
                decoration: const InputDecoration(hintText: 'https://drive.google.com/... or any link'),
                onSubmitted: (_) => Navigator.pop(ctx, 'download'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, 'link'), child: const Text('Save link only')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'download'), child: const Text('Download file')),
        ],
      ),
    );
    final raw = ctrl.text.trim();
    if (choice == null || raw.isEmpty) return;

    if (choice == 'link') {
      final uri = Uri.tryParse(directLink(raw));
      final label = (uri != null && uri.host.isNotEmpty) ? uri.host : raw;
      await Dao.addMaterial(moduleId: id, topicId: topicId, title: label, link: directLink(raw), mimeType: 'text/uri-list');
    } else {
      try {
        final fetched = await fetchLink(raw);
        final path = await storeMaterialFile(fetched.filename, fetched.bytes,
            moduleName: _folderName, topicName: _topicName(topicId));
        await Dao.addMaterial(
          moduleId: id,
          topicId: topicId,
          title: fetched.filename.replaceAll(RegExp(r'\.[^.]+$'), ''),
          filename: fetched.filename,
          mimeType: fetched.mimeType,
          bytes: fetched.bytes,
          link: directLink(raw),
          filePath: path,
        );
      } on FetchError catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
        }
        return;
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('That link could not be downloaded.')));
        }
        return;
      }
    }
    materials = await Dao.materials(moduleId: id);
    AppState.I.refresh();
    if (mounted) setState(() {});
  }

  Future<void> _openMaterial(MaterialItem m) async {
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
    if (m.link != null && m.link!.isNotEmpty) {
      final uri = Uri.tryParse(m.link!);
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
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final isNew = widget.moduleId == null;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: isNew ? 'New module' : _name.text,
            subtitle: isNew ? 'Create a module, then add its topics and material' : '${topics.length} topics · ${materials.length} files',
            actions: [
              OutlinedButton(onPressed: () => AppState.I.closeEditor(), child: const Text('Back')),
              FilledButton(onPressed: _save, child: const Text('Save module')),
            ],
          ),
          LayoutBuilder(builder: (context, c) {
            final wide = c.maxWidth >= 900;
            final left = Column(
              children: [
                AppCard(
                  title: 'Module details',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _label('Module name'),
                      TextField(controller: _name, onChanged: (_) => setState(() {}), decoration: const InputDecoration(hintText: 'e.g. Antenatal Care')),
                      const SizedBox(height: 14),
                      _label('Code'),
                      TextField(controller: _code, decoration: const InputDecoration(hintText: 'e.g. ANC')),
                      const SizedBox(height: 14),
                      _label('Folder name'),
                      TextField(
                        controller: _folder,
                        decoration: const InputDecoration(hintText: 'MedQ Files/Materials/<folder>'),
                      ),
                      const SizedBox(height: 14),
                      _label('Description'),
                      TextField(controller: _desc, maxLines: 3, decoration: const InputDecoration(hintText: 'What this module covers')),
                      const SizedBox(height: 14),
                      _label('Colour'),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final c2 in moduleColors)
                            InkWell(
                              onTap: () => setState(() => _color = c2),
                              child: Container(
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(
                                  color: _hex(c2),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: _color == c2 ? T.ink : Colors.transparent, width: 2),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _materialsCard(),
              ],
            );
            final right = _topicsCard();
            if (!wide) return Column(children: [left, const SizedBox(height: 16), right]);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: left),
                const SizedBox(width: 16),
                Expanded(flex: 5, child: right),
              ],
            );
          }),
        ],
      ),
    );
  }

  Widget _topicsCard() {
    return AppCard(
      title: 'Topics',
      subtitle: 'Questions are grouped by topic inside the module',
      trailing: TextButton.icon(
        onPressed: _addTopic,
        icon: const Icon(Icons.add, size: 15),
        label: const Text('Add topic'),
      ),
      child: topics.isEmpty
          ? EmptyState(
              icon: Icons.account_tree_outlined,
              title: 'No topics yet',
              message: 'Add the topics you teach in this module, then attach questions to them.',
              action: TextButton.icon(onPressed: _addTopic, icon: const Icon(Icons.add, size: 15), label: const Text('Add topic')),
            )
          : Column(
              children: [
                for (var i = 0; i < topics.length; i++)
                  _topicRow(i),
              ],
            ),
    );
  }

  Widget _topicRow(int i) {
    final t = topics[i];
    final open = expandedTopics.contains(t.id);
    final topicMaterials = materials.where((m) => m.topicId == t.id).toList();
    return Container(
      decoration: BoxDecoration(
        border: i == topics.length - 1 ? null : const Border(bottom: BorderSide(color: T.borderSoft)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              InkWell(
                onTap: () => setState(() {
                  if (open) {
                    expandedTopics.remove(t.id);
                  } else {
                    expandedTopics.add(t.id);
                  }
                }),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  child: Row(
                    children: [
                      Icon(open ? Icons.expand_more : Icons.chevron_right, size: 17, color: T.muted),
                      const SizedBox(width: 2),
                      Container(
                        width: 22,
                        height: 22,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(6)),
                        child: Text('${i + 1}', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: T.indigo)),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  onTap: () => setState(() {
                    if (open) {
                      expandedTopics.remove(t.id);
                    } else {
                      expandedTopics.add(t.id);
                    }
                  }),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(t.name, style: const TextStyle(fontSize: 13, color: T.ink, fontWeight: FontWeight.w500)),
                  ),
                ),
              ),
              Text('${t.questionCount} q', style: const TextStyle(fontSize: 11.5, color: T.muted)),
              const SizedBox(width: 8),
              Text('${topicMaterials.length} files', style: const TextStyle(fontSize: 11.5, color: T.muted)),
              IconButton(
                tooltip: 'Move up',
                onPressed: i == 0
                    ? null
                    : () async {
                        await Dao.moveTopic(widget.moduleId!, t.id, -1);
                        topics = await Dao.topics(widget.moduleId!);
                        setState(() {});
                      },
                icon: const Icon(Icons.keyboard_arrow_up, size: 17),
                visualDensity: VisualDensity.compact,
              ),
              IconButton(
                tooltip: 'Move down',
                onPressed: i == topics.length - 1
                    ? null
                    : () async {
                        await Dao.moveTopic(widget.moduleId!, t.id, 1);
                        topics = await Dao.topics(widget.moduleId!);
                        setState(() {});
                      },
                icon: const Icon(Icons.keyboard_arrow_down, size: 17),
                visualDensity: VisualDensity.compact,
              ),
              IconButton(
                tooltip: 'Rename',
                onPressed: () => _renameTopic(t),
                icon: const Icon(Icons.edit_outlined, size: 15),
                visualDensity: VisualDensity.compact,
              ),
              IconButton(
                tooltip: 'Delete',
                onPressed: () async {
                  await Dao.deleteTopic(t.id);
                  topics = await Dao.topics(widget.moduleId!);
                  AppState.I.refresh();
                  setState(() {});
                },
                icon: const Icon(Icons.delete_outline, size: 16, color: T.muted),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          if (open)
            Container(
              margin: const EdgeInsets.only(left: 34, bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF7F8FC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: T.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('Material in ${t.name}',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: T.muted)),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () => _uploadMaterial(topicId: t.id),
                        icon: const Icon(Icons.upload_file, size: 14),
                        label: const Text('Add file', style: TextStyle(fontSize: 12)),
                      ),
                      TextButton.icon(
                        onPressed: () => _addLink(topicId: t.id),
                        icon: const Icon(Icons.link, size: 14),
                        label: const Text('Add link', style: TextStyle(fontSize: 12)),
                      ),
                      TextButton.icon(
                        onPressed: () => _addQuestionToTopic(t),
                        icon: const Icon(Icons.add_circle_outline, size: 14),
                        label: const Text('Add question', style: TextStyle(fontSize: 12)),
                      ),
                      TextButton.icon(
                        onPressed: () => _importIntoTopic(t),
                        icon: const Icon(Icons.upload, size: 14),
                        label: const Text('Import', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  if (topicMaterials.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 6),
                      child: Text('No files or links in this topic yet.',
                          style: TextStyle(fontSize: 12, color: T.muted)),
                    )
                  else
                    for (final m in topicMaterials)
                      InkWell(
                        onTap: () => _openMaterial(m),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              Icon(m.link != null && m.sizeBytes == 0 ? Icons.link : Icons.insert_drive_file_outlined,
                                  size: 15, color: T.indigo),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  m.filename ?? m.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12.5, color: T.ink),
                                ),
                              ),
                              Text(_sizeLabel(m), style: const TextStyle(fontSize: 11, color: T.muted)),
                              IconButton(
                                tooltip: 'Remove',
                                onPressed: () async {
                                  await Dao.deleteMaterial(m.id);
                                  materials = await Dao.materials(moduleId: widget.moduleId);
                                  setState(() {});
                                },
                                icon: const Icon(Icons.close, size: 14, color: T.muted),
                                visualDensity: VisualDensity.compact,
                              ),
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

  String get _folderName => _folder.text.trim().isEmpty ? _name.text.trim() : _folder.text.trim();

  String? _topicName(int? topicId) {
    if (topicId == null) return null;
    for (final t in topics) {
      if (t.id == topicId) return t.name;
    }
    return null;
  }

  String _sizeLabel(MaterialItem m) {
    if (m.sizeBytes <= 0) return m.link != null ? 'link' : 'no file';
    if (m.sizeBytes < 1024) return '${m.sizeBytes} B';
    if (m.sizeBytes < 1024 * 1024) return '${(m.sizeBytes / 1024).toStringAsFixed(1)} KB';
    return '${(m.sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  void _addQuestionToTopic(Topic t) {
    AppState.I.newQuestion(moduleId: widget.moduleId, topicId: t.id);
  }

  void _importIntoTopic(Topic t) {
    AppState.I.openImport(moduleId: widget.moduleId, topicId: t.id, topicName: t.name);
  }

  Widget _materialsCard() {
    return AppCard(
      title: 'Material',
      subtitle: 'PDF, slides or images stored inside the app',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton.icon(
            onPressed: widget.moduleId == null ? null : () => _addLink(),
            icon: const Icon(Icons.link, size: 15),
            label: const Text('Add link'),
          ),
          const SizedBox(width: 4),
          TextButton.icon(
            onPressed: widget.moduleId == null ? null : () => _uploadMaterial(),
            icon: const Icon(Icons.upload_file, size: 15),
            label: const Text('Upload'),
          ),
        ],
      ),
      child: materials.isEmpty
          ? const EmptyState(
              icon: Icons.folder_outlined,
              title: 'No files yet',
              message: 'Upload the lecture notes or slides for this module; they are stored locally with the module.',
            )
          : Column(
              children: [
                for (final m in materials)
                  InkWell(
                    onTap: () => _openMaterial(m),
                    child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(8)),
                          child: Icon(m.link != null && m.sizeBytes == 0 ? Icons.link : Icons.insert_drive_file_outlined,
                              size: 15, color: T.indigo),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(m.title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: T.ink)),
                              Text('${m.topicName ?? 'Module level'} · ${_sizeLabel(m)}',
                                  style: const TextStyle(fontSize: 10.5, color: T.muted)),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () async {
                            await Dao.deleteMaterial(m.id);
                            materials = await Dao.materials(moduleId: widget.moduleId);
                            setState(() {});
                          },
                          icon: const Icon(Icons.delete_outline, size: 16, color: T.muted),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: T.muted)),
      );
}

Future<String?> _textDialog(BuildContext context, String title, String hint, {String? initial}) {
  final c = TextEditingController(text: initial ?? '');
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      content: TextField(controller: c, autofocus: true, decoration: InputDecoration(hintText: hint)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Save')),
      ],
    ),
  );
}

Color _hex(String hex) {
  final h = hex.replaceAll('#', '');
  return Color(int.parse('FF$h', radix: 16));
}
