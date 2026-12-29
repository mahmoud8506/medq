import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../material_store.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../bookmarks.dart';
import '../last_read.dart';
import 'book_bookmarks_page.dart';
import 'book_contents_page.dart';
import 'book_notes_page.dart';
import 'book_questions_page.dart';
import 'book_search_page.dart';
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
  int? lastRead;
  Set<int> readChapters = <int>{};
  int marks = 0;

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

  /// The app bar's export button holds this method after the page can be
  /// gone, so nothing here may read State.context before asking whether the
  /// page is still on screen. The export reports its own failure instead of
  /// throwing into the button's tap handler.
  Future<void> _exportBook() async {
    final mod = book;
    if (!mounted || mod == null) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await exportBookSheet(context, book: mod);
    } catch (e) {
      messenger?.showSnackBar(SnackBar(
        content: Text('The book could not be exported: $e'),
        backgroundColor: T.red,
      ));
    }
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
    final read = await LastRead.get(widget.moduleId);
    final readSet = await ReadChapters.get(widget.moduleId);
    final marked = await Bookmarks.load();
    if (!mounted) return;
    setState(() {
      book = mod;
      chapters = list;
      lastRead = read;
      readChapters = readSet;
      marks = marked.where((id) => list.any((t) => t.id == id)).length;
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
    if (!mounted) return;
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
    if (!mounted) return;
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
    if (!mounted) return;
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
    if (!mounted) return;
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
    if (!mounted || mod == null) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    var added = 0;
    try {
      added = await importChapters(context, book: mod);
    } catch (e) {
      messenger?.showSnackBar(SnackBar(
        content: Text('The chapters could not be imported: $e'),
        backgroundColor: T.red,
      ));
      return;
    }
    if (added == 0) return;
    await _load();
    if (!mounted) return;
    messenger?.showSnackBar(
        SnackBar(content: Text('$added chapters added to ${mod.name}.')));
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
            key: const PageStorageKey('book-scroll'),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _cover(mod),
                AppCard(
                  padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
                  child: Column(
                    children: [
                      _rowAction(
                        icon: Icons.search,
                        title: 'Search inside the book',
                        detail: 'Find a word in any chapter and jump to it',
                        onTap: () => AppState.I.openSearch(widget.moduleId),
                      ),
                      Container(height: 1, color: T.borderSoft),
                      _rowAction(
                        icon: Icons.help_outline_rounded,
                        title: 'Questions in this book',
                        detail: count(mod.questionCount, 'question'),
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) =>
                                BookQuestionsPage(moduleId: widget.moduleId))),
                      ),
                      Container(height: 1, color: T.borderSoft),
                      _rowAction(
                        icon: Icons.sticky_note_2_outlined,
                        title: 'My notes',
                        detail: 'The notes you pinned to lines of the chapters',
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) =>
                                BookNotesPage(moduleId: widget.moduleId))),
                      ),
                      Container(height: 1, color: T.borderSoft),
                      _rowAction(
                        icon: Icons.bookmark_border_rounded,
                        title: 'Bookmarks',
                        detail: marks == 0
                            ? 'No chapter marked yet'
                            : '${count(marks, 'chapter')} marked in this book',
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) =>
                                BookBookmarksPage(moduleId: widget.moduleId))),
                      ),
                    ],
                  ),
                ),
                AppCard(
                  child: Column(
                    children: [
                      _actionRow(
                        icon: Icons.add,
                        title: 'Add a chapter',
                        detail: 'Write it here, or import a Word, text or EPUB file',
                        onTap: _addChapter,
                      ),
                      Container(height: 1, color: T.borderSoft),
                      _actionRow(
                        icon: Icons.download_outlined,
                        title: 'Export the whole book',
                        detail:
                            'PDF, Word or PowerPoint · all ${count(chapters.length, 'chapter')}',
                        onTap: _exportBook,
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

  void _openContents() {
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => BookContentsPage(moduleId: widget.moduleId)));
  }

  Widget _cover(Module mod) {
    final at = chapters.indexWhere((t) => t.id == lastRead);
    final index = at < 0 ? 0 : at;
    // Progress is the chapters actually opened, not a guess about page length:
    // the old page estimate could say 11% while the reader stood on the last
    // chapter, because the last chapter was the only long one.
    final readCount = chapters.where((t) => readChapters.contains(t.id)).length;
    final percent = chapters.isEmpty ? 0 : (readCount * 100 / chapters.length).round();
    final next = chapters.isEmpty ? null : chapters[index];
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFBF3E7), Color(0xFFF1E2CD)]),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE7D9C3)),
      ),
      padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                  color: T.indigoSoft, borderRadius: BorderRadius.circular(18)),
              child: Icon(Icons.menu_book_rounded, size: 30, color: T.indigo),
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text('BOOK · ${mod.code}',
                style: TextStyle(
                    fontSize: 10.5,
                    letterSpacing: 2,
                    fontWeight: FontWeight.w700,
                    color: T.indigo)),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(mod.name,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontFamily: 'Georgia',
                    fontSize: 29,
                    height: 1.2,
                    fontWeight: FontWeight.w700)),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(
                '${count(chapters.length, 'chapter')} · ${count(mod.questionCount, 'question')}',
                style: TextStyle(fontSize: 12, color: T.muted)),
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: chapters.isEmpty ? 0 : readCount / chapters.length,
              minHeight: 6,
              backgroundColor: const Color(0xFFEFE3D0),
              valueColor: AlwaysStoppedAnimation<Color>(T.indigo),
            ),
          ),
          const SizedBox(height: 6),
          Text(
              chapters.isEmpty
                  ? 'no chapters yet'
                  : '${count(readCount, 'chapter')} of ${chapters.length} read · $percent%'
                      '${readCount < chapters.length && lastRead != null ? ' · at chapter ${index + 1}' : ''}',
              style: TextStyle(fontSize: 11.5, color: T.muted)),
          const SizedBox(height: 12),
          SizedBox(
            height: 46,
            child: FilledButton(
              onPressed: next == null ? null : () => AppState.I.openTopic(next.id),
              style: FilledButton.styleFrom(
                  backgroundColor: T.indigo,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12))),
              child: Text(
                  next == null
                      ? 'Add the first chapter'
                      : 'Continue reading · Chapter ${index + 1}',
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700)),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 46,
            child: OutlinedButton(
              onPressed: _openContents,
              style: OutlinedButton.styleFrom(
                  foregroundColor: T.inkSoft,
                  side: BorderSide(color: T.border),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12))),
              child: const Text('Table of contents',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _rowAction(
      {required IconData icon,
      required String title,
      required String detail,
      required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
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
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: T.ink)),
                  const SizedBox(height: 2),
                  Text(detail,
                      style: TextStyle(fontSize: 11, color: T.muted)),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 18, color: T.faint),
          ],
        ),
      ),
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
                    case 'questions':
                      Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => BookQuestionsPage(
                                moduleId: t.moduleId,
                                topicId: t.id,
                                title: t.name,
                              )));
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
                  PopupMenuItem(value: 'questions', child: Text('Questions')),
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
