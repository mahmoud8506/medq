import 'dart:io' show Platform;

import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../material_store.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'book_questions_page.dart';
import 'material_actions.dart';
import 'medq_dialog.dart';
import 'widgets.dart';
import 'system.dart';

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
  bool loading = true;
  /// The optional details (folder, description, colour) stay folded away so the
  /// card stays short on a phone.
  bool _detailsOpen = false;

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

  /// Deletes the module with its topics and its questions, after asking.
  Future<void> _deleteModule() async {
    final id = widget.moduleId;
    if (id == null) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: const Text('Delete this module?'),
        content: Text('“${_name.text}” and its topics and questions go to the trash. '
            'Questions can still be brought back from the trash.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (yes != true) return;
    await Dao.deleteModule(id);
    AppState.I.refresh();
    AppState.I.closeEditor();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Module “${_name.text}” deleted.')));
    }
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
    final added = await addMaterialFiles(
      context,
      moduleId: id,
      topicId: topicId,
      folderName: _folderName,
      topicName: _topicName(topicId),
    );
    if (!added) return;
    materials = await Dao.materials(moduleId: id);
    AppState.I.refresh();
    if (mounted) setState(() {});
  }

  Future<void> _addLink({int? topicId}) async {
    final id = widget.moduleId;
    if (id == null) return;
    final added = await addMaterialLink(
      context,
      moduleId: id,
      topicId: topicId,
      folderName: _folderName,
      topicName: _topicName(topicId),
    );
    if (!added) return;
    materials = await Dao.materials(moduleId: id);
    AppState.I.refresh();
    if (mounted) setState(() {});
  }

  Future<void> _openMaterial(MaterialItem m) => openMaterialItem(context, m);

  /// The chapter's own files, from the row's menu: tap one to open it.
  Future<void> _topicFiles(Topic t, List<MaterialItem> items) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: T.card,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(t.name,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: T.ink)),
              const SizedBox(height: 3),
              Text(count(items.length, 'file'), style: TextStyle(fontSize: 12, color: T.muted)),
              const SizedBox(height: 10),
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text('No files on this chapter yet. Add one from the chapter page.',
                      style: TextStyle(fontSize: 12.5, color: T.muted)),
                )
              else
                for (final m in items)
                  InkWell(
                    onTap: () {
                      Navigator.pop(ctx);
                      _openMaterial(m);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      child: Row(
                        children: [
                          Icon(Icons.insert_drive_file_outlined, size: 16, color: T.indigo),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(m.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 13, color: T.ink)),
                          ),
                          Icon(Icons.chevron_right, size: 16, color: T.faint),
                        ],
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final isNew = widget.moduleId == null;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: isNew ? 'New module' : _name.text,
            subtitle: isNew
                ? 'Create a module, then add its topics and material'
                : '${count(topics.length, 'topic')} · ${count(materials.length, 'file')}',
            actions: [
              if (!isNew)
                ActionTile(Icons.delete_outline,
                    tooltip: 'Delete module', onTap: _deleteModule),
            ],
          ),
          LayoutBuilder(builder: (context, c) {
            final wide = c.maxWidth >= 600;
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
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => setState(() => _detailsOpen = !_detailsOpen),
                          icon: Icon(_detailsOpen ? Icons.expand_less : Icons.expand_more, size: 17),
                          label: Text(_detailsOpen ? 'Hide details' : 'More details'),
                        ),
                      ),
                      if (_detailsOpen) ...[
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
      ),
    ),
        EditorSaveBar(
          saveLabel: 'Save module',
          onSave: _save,
          onCancel: () => AppState.I.closeEditor(),
        ),
      ],
    );
  }

  Widget _topicsCard() {
    return AppCard(
      title: 'Topics',
      subtitle: 'Questions are grouped by topic inside the module',
      stackTrailingWhenNarrow: true,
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
    final topicMaterials = materials.where((m) => m.topicId == t.id).toList();
    return Container(
      decoration: BoxDecoration(
        border: i == topics.length - 1 ? null : Border(bottom: BorderSide(color: T.borderSoft)),
      ),
      child: InkWell(
        onTap: () => AppState.I.openTopic(t.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(6)),
                child: Text('${i + 1}', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: T.indigo)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13.5, color: T.ink, fontWeight: FontWeight.w600, height: 1.3)),
                    const SizedBox(height: 2),
                    Text('${count(t.questionCount, 'question')} · ${count(topicMaterials.length, 'file')}',
                        style: TextStyle(fontSize: 11, color: T.muted)),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Topic actions',
                padding: EdgeInsets.zero,
                icon: Icon(Icons.more_vert, size: 18, color: T.muted),
                onSelected: (v) async {
                  if (v == 'questions') {
                    // The way into a chapter's questions, from the list itself.
                    Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => BookQuestionsPage(
                        moduleId: widget.moduleId!,
                        topicId: t.id,
                        title: t.name,
                      ),
                    ));
                    return;
                  }
                  if (v == 'files') {
                    await _topicFiles(t, topicMaterials);
                    return;
                  }
                  if (v == 'up' && i > 0) {
                    await Dao.moveTopic(widget.moduleId!, t.id, -1);
                  } else if (v == 'down' && i < topics.length - 1) {
                    await Dao.moveTopic(widget.moduleId!, t.id, 1);
                  } else if (v == 'rename') {
                    await _renameTopic(t);
                    return;
                  } else if (v == 'delete') {
                    await Dao.deleteTopic(t.id);
                    AppState.I.refresh();
                  }
                  topics = await Dao.topics(widget.moduleId!);
                  if (mounted) setState(() {});
                },
                itemBuilder: (ctx) => const [
                  PopupMenuItem(value: 'questions', child: Text('Questions')),
                  PopupMenuItem(value: 'files', child: Text('Files')),
                  PopupMenuDivider(),
                  PopupMenuItem(value: 'up', child: Text('Move up')),
                  PopupMenuItem(value: 'down', child: Text('Move down')),
                  PopupMenuItem(value: 'rename', child: Text('Rename')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
              Icon(Icons.chevron_right, size: 17, color: T.faint),
            ],
          ),
        ),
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

  String _sizeLabel(MaterialItem m) => materialSizeLabel(m);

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
      stackTrailingWhenNarrow: true,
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
                              Text(m.title, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: T.ink)),
                              Text('${m.topicName ?? 'Module level'} · ${_sizeLabel(m)}',
                                  style: TextStyle(fontSize: 10.5, color: T.muted)),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () async {
                            await Dao.deleteMaterial(m.id);
                            materials = await Dao.materials(moduleId: widget.moduleId);
                            setState(() {});
                          },
                          icon: Icon(Icons.delete_outline, size: 16, color: T.muted),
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
        child: Text(text, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: T.muted)),
      );
}

Future<String?> _textDialog(BuildContext context, String title, String hint, {String? initial}) {
  final c = TextEditingController(text: initial ?? '');
  return showDialog<String>(
    context: context,
    builder: (ctx) => MedqDialog(
      title: title,
      saveLabel: 'Save',
      onCancel: () => Navigator.pop(ctx),
      onSave: () => Navigator.pop(ctx, c.text),
      child: TextField(
          controller: c,
          autofocus: true,
          decoration: InputDecoration(hintText: hint)),
    ),
  );
}

Color _hex(String hex) {
  final h = hex.replaceAll('#', '');
  return Color(int.parse('FF$h', radix: 16));
}
