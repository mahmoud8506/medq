import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'widgets.dart';

const moduleColors = <String>['#4F46E5', '#0D9488', '#B45309', '#7C3AED', '#DB2777', '#2563EB', '#16A34A', '#DC2626'];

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
  String _color = moduleColors.first;
  List<Topic> topics = [];
  List<MaterialItem> materials = [];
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
    super.dispose();
  }

  Future<void> _load() async {
    if (widget.moduleId != null) {
      final mods = await Dao.modules_();
      final m = mods.where((e) => e.id == widget.moduleId).firstOrNull;
      if (m != null) {
        _name.text = m.name;
        _code.text = m.code;
        _desc.text = m.description ?? '';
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
    final id = await Dao.saveModule(
      id: widget.moduleId,
      code: _code.text.trim().toUpperCase(),
      name: _name.text.trim(),
      description: _desc.text.trim().isEmpty ? null : _desc.text.trim(),
      color: _color,
    );
    AppState.I.refresh();
    if (!mounted) return;
    if (widget.moduleId == null) {
      AppState.I.moduleEditorId = id;
      await _load();
    }
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Module saved.')));
  }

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
      await Dao.addMaterial(
        moduleId: id,
        topicId: topicId,
        title: f.name.replaceAll(RegExp(r'\.[^.]+$'), ''),
        filename: f.name,
        mimeType: _mimeFor(f.name),
        bytes: bytes,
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
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      border: i == topics.length - 1 ? null : const Border(bottom: BorderSide(color: T.borderSoft)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(6)),
                          child: Text('${i + 1}', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: T.indigo)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: Text(topics[i].name, style: const TextStyle(fontSize: 13, color: T.ink, fontWeight: FontWeight.w500))),
                        Text('${topics[i].questionCount} q', style: const TextStyle(fontSize: 11.5, color: T.muted)),
                        IconButton(
                          tooltip: 'Move up',
                          onPressed: i == 0
                              ? null
                              : () async {
                                  await Dao.moveTopic(widget.moduleId!, topics[i].id, -1);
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
                                  await Dao.moveTopic(widget.moduleId!, topics[i].id, 1);
                                  topics = await Dao.topics(widget.moduleId!);
                                  setState(() {});
                                },
                          icon: const Icon(Icons.keyboard_arrow_down, size: 17),
                          visualDensity: VisualDensity.compact,
                        ),
                        IconButton(
                          tooltip: 'Rename',
                          onPressed: () => _renameTopic(topics[i]),
                          icon: const Icon(Icons.edit_outlined, size: 15),
                          visualDensity: VisualDensity.compact,
                        ),
                        IconButton(
                          tooltip: 'Delete',
                          onPressed: () async {
                            await Dao.deleteTopic(topics[i].id);
                            topics = await Dao.topics(widget.moduleId!);
                            AppState.I.refresh();
                            setState(() {});
                          },
                          icon: const Icon(Icons.delete_outline, size: 16, color: T.muted),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _materialsCard() {
    return AppCard(
      title: 'Material',
      subtitle: 'PDF, slides or images stored inside the app',
      trailing: TextButton.icon(
        onPressed: widget.moduleId == null ? null : () => _uploadMaterial(),
        icon: const Icon(Icons.upload_file, size: 15),
        label: const Text('Upload'),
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
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(8)),
                          child: const Icon(Icons.insert_drive_file_outlined, size: 15, color: T.indigo),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(m.title, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: T.ink)),
                              Text('${m.topicName ?? 'No topic'} · ${(m.sizeBytes / 1024).toStringAsFixed(0)} KB',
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
