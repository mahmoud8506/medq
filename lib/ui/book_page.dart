import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../material_store.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'chapter_content.dart';
import 'chapter_export.dart';
import 'chapter_import.dart';
import 'medq_dialog.dart';
import 'system.dart';
import 'widgets.dart';

/// The book of one module: its chapters, in order, with the actions that add,
/// import and export them. Opened from the Book card in Semester and from the
/// module page, so both sides show the same chapters.
class BookPage extends StatefulWidget {
  final int moduleId;

  const BookPage({super.key, required this.moduleId});

  @override
  State<BookPage> createState() => _BookPageState();
}

class _BookPageState extends State<BookPage> {
  bool loading = true;
  Module? book;
  List<Topic> chapters = const [];
  final Map<int, int> images = {};
  final Map<int, int> tables = {};

  @override
  void initState() {
    super.initState();
    AppState.I.bookImportAction = _import;
    AppState.I.bookExportAction = _exportBook;
    // The app bar is built before the page in the same frame, so it only sees
    // these two once the page has asked for one more frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) AppState.I.refresh();
    });
    _load();
  }

  @override
  void dispose() {
    AppState.I.bookImportAction = null;
    AppState.I.bookExportAction = null;
    // Hand the app bar back to whatever page comes next.
    AppState.headerTitle.value = '';
    super.dispose();
  }

  Future<void> _exportBook() async {
    final mod = book;
    if (mod == null) return;
    await exportBookSheet(context, book: mod);
  }

  Future<void> _load() async {
    final mods = await Dao.modules_();
    final mod = mods.where((m) => m.id == widget.moduleId).firstOrNull;
    final list = mod == null ? <Topic>[] : await Dao.topics(mod.id);
    final img = <int, int>{};
    final tab = <int, int>{};
    for (final t in list) {
      img[t.id] = (await Dao.topicImages(t.id)).length;
      tab[t.id] = (await Dao.chapterTables(t.id)).length;
    }
    if (!mounted) return;
    setState(() {
      book = mod;
      chapters = list;
      images..clear()..addAll(img);
      tables..clear()..addAll(tab);
      loading = false;
    });
    if (mod != null) AppState.headerTitle.value = mod.name;
  }

  Future<void> _addChapter() async {
    final mod = book;
    if (mod == null) return;
    final name = TextEditingController();
    final body = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqDialog(
        title: 'New chapter',
        saveLabel: 'Add chapter',
        onCancel: () => Navigator.pop(ctx),
        onSave: () => Navigator.pop(ctx, true),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Chapter name',
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: T.muted)),
            const SizedBox(height: 6),
            TextField(
                controller: name,
                autofocus: true,
                decoration:
                    const InputDecoration(hintText: 'e.g. HRT regimens')),
            const SizedBox(height: 12),
            Text('Chapter text (optional)',
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: T.muted)),
            const SizedBox(height: 6),
            TextField(
              controller: body,
              maxLines: 5,
              style: const TextStyle(fontSize: 13, height: 1.5),
              decoration: const InputDecoration(
                  hintText: 'Write the chapter, or leave it and add it later'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    await Dao.addTopicWithBody(mod.id, name.text.trim(), body: body.text);
    AppState.I.refresh();
    await _load();
  }

  Future<void> _renameChapter(Topic t) async {
    final ctrl = TextEditingController(text: t.name);
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => MedqDialog(
        title: 'Rename chapter',
        onCancel: () => Navigator.pop(ctx),
        onSave: () => Navigator.pop(ctx, ctrl.text),
        child: TextField(
            controller: ctrl,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'Chapter name')),
      ),
    );
    if (value == null || value.trim().isEmpty) return;
    await Dao.renameTopic(t.id, value.trim());
    await _load();
  }

  Future<void> _deleteChapter(Topic t) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: const Text('Delete this chapter?'),
        content: Text(
            '“${t.name}” and its text, pictures and tables go. Its questions stay in the bank, without a topic.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (yes != true) return;
    for (final m in await Dao.topicImages(t.id)) {
      await Dao.deleteMaterial(m.id);
    }
    await deleteChapterFolder(book?.name ?? '', t.name);
    await Dao.deleteTopic(t.id);
    await _load();
  }

  Future<void> _renameBook() async {
    final mod = book;
    if (mod == null) return;
    final ctrl = TextEditingController(text: mod.name);
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => MedqDialog(
        title: 'Rename the book',
        onCancel: () => Navigator.pop(ctx),
        onSave: () => Navigator.pop(ctx, ctrl.text),
        child: TextField(
            controller: ctrl,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'Book name')),
      ),
    );
    if (value == null || value.trim().isEmpty) return;
    await Dao.saveModule(
      id: mod.id,
      code: mod.code,
      name: value.trim(),
      description: mod.description,
      color: mod.color,
      folderName: mod.folderName ?? mod.name,
    );
    AppState.I.refresh();
    await _load();
  }

  Future<void> _import() async {
    final mod = book;
    if (mod == null) return;
    final added = await importChapters(context, book: mod);
    if (added == 0) return;
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$added chapters added to ${mod.name}.')));
  }

  String _meta(Topic t) {
    final parts = <String>[
      (t.body ?? '').trim().isEmpty ? 'No text yet' : 'Text',
      if ((images[t.id] ?? 0) > 0) count(images[t.id]!, 'image'),
      if ((tables[t.id] ?? 0) > 0) count(tables[t.id]!, 'table'),
      count(t.questionCount, 'question'),
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    final mod = book;
    if (mod == null) {
      return Center(
        child: EmptyState(
          icon: Icons.menu_book_outlined,
          title: 'Book not found',
          message: 'It may have been deleted. Open Semester to see the books.',
          action: OutlinedButton(
              onPressed: () => AppState.I.closeBook(),
              child: const Text('Back to Semester')),
        ),
      );
    }
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                                color: T.indigoSoft,
                                borderRadius: BorderRadius.circular(13)),
                            child: Icon(Icons.menu_book_outlined,
                                size: 21, color: T.indigo),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(mod.name,
                                    style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                        color: T.ink)),
                                const SizedBox(height: 2),
                                Text(
                                  '${mod.code} · ${count(chapters.length, 'chapter')} · ${count(mod.questionCount, 'question')}',
                                  style: TextStyle(
                                      fontSize: 12, color: T.muted),
                                ),
                              ],
                            ),
                          ),
                          Pill('Book'),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Container(height: 1, color: T.borderSoft),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 4,
                        children: [
                          TextButton.icon(
                            onPressed: _addChapter,
                            icon: const Icon(Icons.add, size: 15),
                            label: const Text('Add chapter'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                AppCard(
                  title: 'Chapters',
                  subtitle: 'A chapter is the topic of this module',
                  trailing: Text('${chapters.length}',
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: T.inkSoft)),
                  child: chapters.isEmpty
                      ? EmptyState(
                          icon: Icons.menu_book_outlined,
                          title: 'No chapters yet',
                          message:
                              'Add a chapter by hand, or import them from a Word, text or EPUB file.',
                          action: TextButton.icon(
                            onPressed: _import,
                            icon: const Icon(Icons.upload_file_outlined,
                                size: 15),
                            label: const Text('Import chapters'),
                          ),
                        )
                      : Column(
                          children: [
                            for (var i = 0; i < chapters.length; i++)
                              _chapterRow(i, chapters[i]),
                          ],
                        ),
                ),
                AppCard(
                  child: Column(
                    children: [
                      _actionRow(
                        icon: Icons.download_outlined,
                        title: 'Export the whole book',
                        detail:
                            'PDF, Word or PowerPoint · all ${count(chapters.length, 'chapter')}',
                        onTap: () => exportBookSheet(context, book: mod),
                      ),
                      Container(height: 1, color: T.borderSoft),
                      _actionRow(
                        icon: Icons.edit_outlined,
                        title: 'Rename the book',
                        detail: 'Changes the module name too',
                        onTap: _renameBook,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _chapterRow(int index, Topic t) {
    return Container(
      decoration: BoxDecoration(
        border: Border(
            bottom: BorderSide(
                color: index == chapters.length - 1
                    ? Colors.transparent
                    : T.borderSoft)),
      ),
      child: InkWell(
        onTap: () => AppState.I.openTopic(t.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: T.indigoSoft, borderRadius: BorderRadius.circular(7)),
                child: Text('${index + 1}',
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: T.indigoDeep)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.name,
                        style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: T.ink)),
                    const SizedBox(height: 2),
                    Text(_meta(t),
                        style: TextStyle(fontSize: 10.5, color: T.muted)),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Chapter',
                icon: Icon(Icons.more_vert, size: 17, color: T.muted),
                onSelected: (v) {
                  switch (v) {
                    case 'up':
                      Dao.moveTopic(t.moduleId, t.id, -1).then((_) => _load());
                    case 'down':
                      Dao.moveTopic(t.moduleId, t.id, 1).then((_) => _load());
                    case 'rename':
                      _renameChapter(t);
                    case 'delete':
                      _deleteChapter(t);
                  }
                },
                itemBuilder: (ctx) => const [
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

  Widget _actionRow(
      {required IconData icon,
      required String title,
      required String detail,
      required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                  color: T.indigoSoft, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 17, color: T.indigo),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: T.ink)),
                  const SizedBox(height: 2),
                  Text(detail,
                      style: TextStyle(fontSize: 10.5, color: T.muted)),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 17, color: T.faint),
          ],
        ),
      ),
    );
  }
}
