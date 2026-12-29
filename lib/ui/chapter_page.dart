import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute, debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../chapter_markup.dart';
import '../chapter_text.dart';
import '../book_layout.dart';
import '../bookmarks.dart';
import '../last_read.dart';
import '../reader_settings.dart';
import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'chapter_content.dart';
import 'book_contents_page.dart';
import 'book_questions_page.dart';
import 'book_search_page.dart';
import 'chapter_export.dart';
import 'chapter_import.dart';
import 'chapter_practice.dart';
import 'chapter_quiz_page.dart';
import 'material_actions.dart';
import 'medq_dialog.dart';
import 'system.dart';

class _ReaderEntry {
  final int? blockIndex;
  final MaterialItem? image;
  final ChapterTable? table;

  const _ReaderEntry({this.blockIndex, this.image, this.table});
}

/// A chapter read as a book page: one continuous column of prose with the
/// pictures and tables set inside it, the chapter number and title above, the
/// book name running along the top, and the questions of the chapter closing
/// the page. The page edge turns to the next chapter.
class ChapterPage extends StatefulWidget {
  final int topicId;

  const ChapterPage({super.key, required this.topicId});

  @override
  State<ChapterPage> createState() => _ChapterPageState();
}

class _ChapterPageState extends State<ChapterPage> {
  bool loading = true;
  bool bodyLoading = true;
  bool chapterLengthsLoading = true;
  List<ChapterBlock> _parsedBlocks = const [];
  List<_ReaderEntry> _readerEntries = const [];
  List<int> _blockSections = const [];
  List<int> _sectionBlockIndexes = const [];
  int _pullQuoteBlock = -1;
  /// The sections the reader folded shut, by their order in the chapter. It
  /// lives on the page, so scrolling or a rebuild never loses it.
  final Set<int> _folded = {};
  final Map<int, GlobalKey> _headingKeys = {};
  final ScrollController _scroll = ScrollController();
  final List<String> _sectionTitles = [];
  final List<int> _sectionLevels = [];
  int _currentSection = 0;
  bool _outlineOpen = false;

  /// Where the reader was in each chapter, so reopening it comes back to the
  /// same section instead of the top.
  static final Map<int, int> _lastSection = {};
  Topic? topic;
  Module? book;
  List<Topic> chapters = const [];
  List<MaterialItem> images = const [];
  List<MaterialItem> materials = const [];
  List<ChapterTable> tables = const [];
  final Map<int, Uint8List> imageBytes = {};
  bool bookmarked = false;
  double fontScale = 1.0;
  bool night = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_syncSection);
    _load();
  }

  /// The section actually on screen: the last heading that has scrolled past
  /// the top of the reading area, so the bottom bar follows the reader instead
  /// of staying where he last jumped to.
  void _syncSection() {
    if (_headingKeys.isEmpty || !_scroll.hasClients) return;
    var cur = 0;
    for (var s = 0; s < _sectionTitles.length; s++) {
      final box = _headingKeys[s]?.currentContext?.findRenderObject();
      if (box is! RenderBox) continue;
      final vp = RenderAbstractViewport.maybeOf(box);
      if (vp == null) continue;
      final start = vp.getOffsetToReveal(box, 0).offset;
      if (start <= _scroll.position.pixels + 28) cur = s;
    }
    if (cur != _currentSection) {
      setState(() => _currentSection = cur);
    }
  }

  @override
  void dispose() {
    _lastSection[widget.topicId] = _currentSection;
    _scroll.removeListener(_syncSection);
    _scroll.dispose();
    // Hand the app bar back to the book or the page underneath.
    AppState.headerTitle.value = '';
    super.dispose();
  }

  @override
  void didUpdateWidget(ChapterPage old) {
    super.didUpdateWidget(old);
    // The page edge turns to another chapter: same screen, new chapter.
    if (old.topicId != widget.topicId) {
      setState(() {
        loading = true;
        bodyLoading = true;
        chapterLengthsLoading = true;
        topic = null;
        book = null;
        chapters = const [];
        images = const [];
        tables = const [];
        imageBytes.clear();
        bookmarked = false;
        _outlineOpen = false;
        _parsedBlocks = const [];
        _readerEntries = const [];
        _blockSections = const [];
        _sectionBlockIndexes = const [];
        _pullQuoteBlock = -1;
        _sectionTitles.clear();
        _sectionLevels.clear();
        _headingKeys.clear();
        _folded.clear();
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
      _load();
    }
  }

  Future<void> _load() async {
    final requestedId = widget.topicId;
    final firstFrame = Stopwatch()..start();
    _currentSection = _lastSection[requestedId] ?? 0;
    try {
      final t = await Dao.readerTopic(requestedId);
      if (!mounted || widget.topicId != requestedId) return;
      if (t == null) {
        AppState.I.chapterBook = null;
        AppState.headerTitle.value = 'Chapter';
        setState(() {
          topic = null;
          book = null;
          chapters = const [];
          images = const [];
          tables = const [];
          imageBytes.clear();
          bookmarked = false;
          loading = false;
          bodyLoading = false;
          chapterLengthsLoading = false;
          _outlineOpen = false;
        });
        return;
      }
      // Read only book metadata before the first reader frame. The selected
      // chapter body and the secondary content are fetched after that frame.
      final ready = await Future.wait<Object?>([
        Dao.modules_(),
        Dao.readerChapterSummaries(t.moduleId),
        ReaderSettings.fontScale(),
        ReaderSettings.night(),
      ]);
      if (!mounted || widget.topicId != requestedId) return;
      final modules = ready[0] as List<Module>;
      final mod = modules.where((m) => m.id == t.moduleId).firstOrNull;
      final list = ready[1] as List<Topic>;
      AppState.I.chapterBook = mod?.name;
      // Opened is read: the book's progress is built from this, not from a
      // guess about how long the chapters are.
      unawaited(ReadChapters.mark(t.moduleId, t.id));
      unawaited(LastBook.set(t.moduleId));
      // The bar carries the chapter itself, the same name the head shows, so
      // every chapter is labelled the same way while it is read.
      AppState.headerTitle.value = t.name;
      setState(() {
        topic = t;
        book = mod;
        chapters = list;
        images = const [];
        tables = const [];
        imageBytes.clear();
        bookmarked = false;
        fontScale = ready[2] as double;
        night = ready[3] as bool;
        _parsedBlocks = const [];
        _readerEntries = const [];
        _blockSections = const [];
        _sectionBlockIndexes = const [];
        _sectionTitles.clear();
        _sectionLevels.clear();
        _headingKeys.clear();
        _folded.clear();
        bodyLoading = true;
        chapterLengthsLoading = true;
        loading = false;
        _outlineOpen = false;
      });
      unawaited(LastRead.set(t.moduleId, t.id));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || widget.topicId != requestedId) return;
        assert(() {
          debugPrint('MedQ chapter first frame: ${firstFrame.elapsedMilliseconds} ms');
          return true;
        }());
        unawaited(_loadReaderBody(requestedId, t));
        unawaited(_loadReaderLengths(requestedId, t.moduleId));
        unawaited(_loadReaderExtras(requestedId, t));
      });
    } catch (_) {
      if (!mounted || widget.topicId != requestedId) return;
      setState(() {
        topic = null;
        loading = false;
        bodyLoading = false;
        chapterLengthsLoading = false;
      });
    }
  }

  Future<void> _loadReaderBody(int requestedId, Topic summary) async {
    try {
      final body = await Dao.topicBody(summary.id) ?? '';
      final parsed = await compute(readerChapterBlocks, body);
      if (!mounted || widget.topicId != requestedId) return;
      final loaded = Topic(
        id: summary.id,
        moduleId: summary.moduleId,
        name: summary.name,
        position: summary.position,
        questionCount: summary.questionCount,
        body: body,
        bodyLength: summary.bodyLength ?? body.trim().length,
      );
      setState(() {
        topic = loaded;
        bodyLoading = false;
        _prepareParsedBlocks(parsed);
      });
    } catch (_) {
      if (!mounted || widget.topicId != requestedId) return;
      setState(() => bodyLoading = false);
    }
  }

  void _prepareParsedBlocks(List<ChapterBlock> blocks) {
    _parsedBlocks = blocks;
    _sectionTitles.clear();
    _sectionLevels.clear();
    _headingKeys.clear();
    final blockSections = <int>[];
    final sectionBlockIndexes = <int>[];
    var section = -1;
    var sawHeading = false;
    var foundPullQuote = false;
    _pullQuoteBlock = -1;
    for (var i = 0; i < blocks.length; i++) {
      final block = blocks[i];
      if (block.heading) {
        sawHeading = true;
        section++;
        _sectionTitles.add(plainText(block.text));
        _sectionLevels.add(block.level);
        _headingKeys.putIfAbsent(section, () => GlobalKey());
        sectionBlockIndexes.add(i);
      } else if (sawHeading && !foundPullQuote &&
          !block.bullet && block.number == null && !block.note && block.table == null) {
        foundPullQuote = true;
        _pullQuoteBlock = i;
      }
      blockSections.add(section);
    }
    _blockSections = blockSections;
    _sectionBlockIndexes = sectionBlockIndexes;
    if (_sectionTitles.isEmpty) {
      _currentSection = 0;
    } else {
      _currentSection = _currentSection.clamp(0, _sectionTitles.length - 1);
    }
    _refreshReaderEntries();
  }

  void _refreshReaderEntries() {
    final media = <_ReaderEntry>[
      for (final image in images) _ReaderEntry(image: image),
      for (final table in tables) _ReaderEntry(table: table),
    ];
    final entries = <_ReaderEntry>[];
    final blocks = _parsedBlocks;
    final gaps = blocks.isEmpty ? 1 : blocks.length + 1;
    var itemIndex = 0;
    for (var i = 0; i < blocks.length; i++) {
      entries.add(_ReaderEntry(blockIndex: i));
      final due = ((itemIndex + 1) * gaps / (media.length + 1)).floor();
      if (media.isNotEmpty && due <= i + 1 && itemIndex < media.length) {
        entries.add(media[itemIndex++]);
      }
    }
    while (itemIndex < media.length) {
      entries.add(media[itemIndex++]);
    }
    _readerEntries = entries;
  }

  Future<void> _loadReaderLengths(int requestedId, int moduleId) async {
    try {
      final loaded = await Dao.readerChapters(moduleId);
      if (!mounted || widget.topicId != requestedId) return;
      setState(() {
        chapters = loaded;
        chapterLengthsLoading = false;
      });
    } catch (_) {
      if (!mounted || widget.topicId != requestedId) return;
      setState(() => chapterLengthsLoading = false);
    }
  }

  Future<void> _loadReaderExtras(int requestedId, Topic t) async {
    try {
      final data = await Future.wait<Object?>([
        Dao.topicImages(t.id),
        Dao.chapterTables(t.id),
        Bookmarks.load(),
        Dao.topicMaterials(t.id),
        Dao.learningObjectives(),
        Dao.chapterReferences(t.id),
        Dao.questions(QuestionFilter(topicId: t.id, limit: 200)),
      ]);
      if (!mounted || widget.topicId != requestedId) return;
      final imgs = data[0] as List<MaterialItem>;
      final ts = data[1] as List<ChapterTable>;
      final marks = data[2] as Set<int>;
      final mats = data[3] as List<MaterialItem>;
      final allObjectives = data[4] as List<Map<String, Object?>>;
      final references = data[5] as String;
      final chapterQuestions = data[6] as List<Question>;
      final words = <String>{};
      for (final q in chapterQuestions) {
        for (final raw in (q.tags ?? '').split(',')) {
          final w = raw.trim();
          if (w.isNotEmpty) words.add(w);
        }
      }
      final keyWords = words.toList()..sort();
      final objectives = [
        for (final o in allObjectives)
          if ((o['module_id'] as num?)?.toInt() == t.moduleId) o
      ];
      final entries = await Future.wait<MapEntry<int, List<int>?>>(
        imgs.map((m) async => MapEntry(m.id, await Dao.materialBytes(m.id))),
      );
      if (!mounted || widget.topicId != requestedId) return;
      setState(() {
        images = imgs;
        materials = mats;
        tables = ts;
        bookmarked = marks.contains(t.id);
        _objectives = objectives;
        _references = references;
        _keyWords = keyWords;
        imageBytes
          ..clear()
          ..addEntries([
            for (final entry in entries)
              if (entry.value != null && entry.value!.isNotEmpty)
                MapEntry(entry.key, Uint8List.fromList(entry.value!)),
          ]);
        _refreshReaderEntries();
      });
    } catch (_) {
      // The chapter text is already visible; secondary content must not
      // put the reader back behind a loading screen.
    }
  }

  ReaderTheme get _rt => ReaderTheme(night);

  /// The learning objectives of the book this chapter belongs to, shown at
  /// its head so a reader knows what the chapter is meant to teach.
  List<Map<String, Object?>> _objectives = const [];

  /// The references printed at the end of this chapter.
  String _references = '';

  /// The words this chapter keeps coming back to: the tags on its questions.
  List<String> _keyWords = const [];

  /// The selection menu of the chapter text, with one more action: turn the
  /// chosen passage into a multiple-choice question.
  Widget _selectionMenu(BuildContext context, EditableTextState state) {
    final value = state.textEditingValue;
    final sel = value.selection;
    final selected =
        sel.isCollapsed ? '' : sel.textInside(value.text).trim();
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: state.contextMenuAnchors,
      buttonItems: [
        ...state.contextMenuButtonItems,
        if (selected.isNotEmpty)
          ContextMenuButtonItem(
            label: 'Make a question',
            onPressed: () {
              ContextMenuController.removeAny();
              _questionFrom(selected);
            },
          ),
      ],
    );
  }

  void _questionFrom(String passage) {
    AppState.I.presetModuleId = book?.id;
    AppState.I.presetTopicId = topic?.id;
    AppState.I.presetType = 'mcq';
    AppState.I.presetQuestionText = passage;
    AppState.I.openQuestion(0);
  }

  int get _index => chapters.indexWhere((t) => t.id == widget.topicId);

  Future<void> _turn(int delta) async {
    final i = _index;
    final next = i + delta;
    if (i < 0 || next < 0 || next >= chapters.length) return;
    AppState.I.openTopic(chapters[next].id, replace: true);
  }

  /// A file from the phone or a link, saved against this chapter, so it sits
  /// at the end of the chapter and opens like every other material.
  Future<void> _addMaterial() async {
    final t = topic;
    if (t == null) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: T.card,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                      color: T.border, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 12),
              Text('Add to this chapter',
                  style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700, color: T.ink)),
              const SizedBox(height: 3),
              Text('It is saved inside the app with the chapter.',
                  style: TextStyle(fontSize: 12, height: 1.45, color: T.muted)),
              const SizedBox(height: 10),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.upload_file_outlined, color: T.indigo),
                title: Text('A file from the phone',
                    style: TextStyle(fontSize: 13.5, color: T.ink)),
                subtitle: Text('PDF, slides, Word, anything',
                    style: TextStyle(fontSize: 11.5, color: T.muted)),
                onTap: () => Navigator.pop(ctx, 'file'),
              ),
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.link_rounded, color: T.indigo),
                title: Text('A link',
                    style: TextStyle(fontSize: 13.5, color: T.ink)),
                subtitle: Text('A guideline, a video, a page',
                    style: TextStyle(fontSize: 11.5, color: T.muted)),
                onTap: () => Navigator.pop(ctx, 'link'),
              ),
            ],
          ),
        ),
      ),
    );
    if (choice == null) return;
    final folder = book?.name ?? t.name;
    final bool added;
    if (choice == 'file') {
      added = await addMaterialFiles(context,
          moduleId: t.moduleId, topicId: t.id, folderName: folder, topicName: t.name);
    } else {
      added = await addMaterialLink(context,
          moduleId: t.moduleId, topicId: t.id, folderName: folder, topicName: t.name);
    }
    if (!added) return;
    await _loadReaderExtras(widget.topicId, t);
  }

  Future<void> _removeMaterial(MaterialItem m) async {
    final t = topic;
    if (t == null) return;
    final name = m.filename ?? m.title;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: const Text('Remove this material?',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: Text(
            '"$name" is taken out of this chapter. The chapter text stays as it is.',
            style: const TextStyle(fontSize: 13, height: 1.5)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFB3261E)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await Dao.deleteMaterial(m.id);
    await _loadReaderExtras(widget.topicId, t);
  }

  Future<void> _editText() async {
    if (bodyLoading) return;
    final t = topic;
    if (t == null) return;
    final result = await editChapterText(context, t.body);
    if (result == null) return;
    await Dao.setTopicBody(t.id, result.text);
    await _load();
    if (result.addPicture) await _addImage();
  }

  /// WHO / RCOG / ACOG and the books the chapter draws on. They print at the
  /// end of the chapter here, in the PDF and in the slides.
  Future<void> _editReferences() async {
    final t = topic;
    if (t == null) return;
    final controller = TextEditingController(text: _references);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('References'),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: controller,
            autofocus: true,
            minLines: 5,
            maxLines: 10,
            decoration: const InputDecoration(
              hintText: 'One reference per line, e.g.\nWHO. Intrapartum care, 2018.\nRCOG Green-top Guideline No. 26.',
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (saved != true) return;
    await Dao.setChapterReferences(t.id, controller.text);
    if (!mounted) return;
    setState(() => _references = controller.text.trim());
  }

  void _openContents() {
    final b = book;
    if (b == null) return;
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => BookContentsPage(moduleId: b.id)));
  }

  Future<void> _setFont(double delta) async {
    final next = (fontScale + delta).clamp(0.85, 1.35);
    await ReaderSettings.setFontScale(next);
    if (mounted) setState(() => fontScale = next);
  }

  Future<void> _toggleNight() async {
    final next = !night;
    await ReaderSettings.setNight(next);
    if (mounted) setState(() => night = next);
  }

  Future<void> _toggleBookmark() async {
    final t = topic;
    if (t == null) return;
    final now = await Bookmarks.toggle(t.id);
    if (mounted) {
      setState(() => bookmarked = now);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(now
              ? 'Bookmarked: ${t.name}'
              : 'Bookmark removed: ${t.name}')));
    }
  }

  Future<void> _addImage() async {
    final t = topic;
    final b = book;
    if (t == null || b == null) return;
    final added = await addChapterImages(context, book: b, chapter: t);
    if (!added) return;
    await _load();
  }

  /// Import more chapters into the book this chapter belongs to, and come back
  /// to the page afterwards.
  Future<void> _importChapters() async {
    final b = book;
    if (b == null) return;
    final added = await importChapters(context, book: b);
    if (added == 0) return;
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$added chapters added to ${b.name}.')));
  }

  Future<void> _addTable() async {
    final t = topic;
    if (t == null) return;
    final cols = await newTableColumns(context);
    if (cols == null) return;
    await Dao.addChapterTable(t.id, columns: cols, title: takeNewTableTitle());
    await _load();
  }

  Future<void> _removeImage(MaterialItem m) async {
    await Dao.deleteMaterial(m.id);
    await _load();
  }

  Future<void> _saveTable(ChapterTable table,
      {String? title, List<String>? columns, List<List<String>>? rows}) async {
    await Dao.saveChapterTable(table.id,
        title: title, columns: columns, rows: rows);
    await _load();
  }

  Future<void> _deleteTable(ChapterTable table) async {
    await Dao.deleteChapterTable(table.id);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    final t = topic;
    if (t == null) {
      return Center(child: EmptyStateText('This chapter is no longer here.'));
    }
    final index = _index;
    final pages = bookPagination(chapters);
    final page = pages.pageOf(index);
    return Stack(
      fit: StackFit.expand,
      children: [
        Column(
          children: [
            _readerHeader(t, index),
            _progressStrip(pages, page),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onHorizontalDragEnd: (d) {
                  final v = d.primaryVelocity ?? 0;
                  if (v < -220) {
                    _turn(1);
                  } else if (v > 220) {
                    _turn(-1);
                  }
                },
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(
                          color: Color(_rt.paper),
                          borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(22)),
                        ),
                      ),
                    ),
                    LayoutBuilder(builder: (context, constraints) {
                      final bodyLength = t.bodyLength ?? 0;
                      final minutes = bodyLength == 0 ? 0 : (bodyLength / 1000).ceil();
                      final head = <Widget>[
                        Text(t.name,
                            style: TextStyle(
                                fontFamily: 'Georgia',
                                fontSize: 29 * fontScale,
                                color: Color(_rt.ink),
                                height: 1.15,
                                fontWeight: FontWeight.w700)),
                        if ((book?.name ?? '').isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(
                              '${book!.name} · Chapter ${index < 0 ? 1 : index + 1} of ${chapters.length}',
                              style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.5,
                                  color: Color(_rt.muted))),
                        ],
                        const SizedBox(height: 2),
                        if (!chapterLengthsLoading || minutes > 0)
                          Text(
                              [
                                if (!chapterLengthsLoading)
                                  count(pages.pages[index < 0 ? 0 : index], 'page'),
                                if (minutes > 0) '$minutes min read',
                              ].join(' · '),
                              style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.5,
                                  color: Color(_rt.muted))),
                        const SizedBox(height: 14),
                        Container(
                            height: 1,
                            color: night
                                ? const Color(0xFF3A332A)
                                : const Color(0xFFD9C3A4)),
                        const SizedBox(height: 18),
                        if (_objectives.isNotEmpty) ...[
                          _ChapterObjectives(items: _objectives, night: night, keyWords: _keyWords),
                          const SizedBox(height: 18),
                        ],
                      ];
                      final tail = <Widget>[
                        const SizedBox(height: 18),
                        Container(height: 1, color: T.border),
                        const SizedBox(height: 10),
                        if (_references.trim().isNotEmpty) ...[
                          _ChapterReferences(text: _references),
                          const SizedBox(height: 16),
                        ],
                        if (_sectionTitles.isNotEmpty) ...[
                          _ChapterRecap(titles: _sectionTitles),
                          const SizedBox(height: 16),
                        ],
                        ChapterQuestionsFooter(topic: t, moduleId: book?.id),
                        const SizedBox(height: 16),
                        // Its own key: the chapter is a ListView.builder,
                        // and without it a rebuild could hand the card's
                        // element to another row, losing the run in progress
                        // and snapping back to "Start practice".
                        ChapterPracticeCard(
                            key: ValueKey('chapter-practice-${t.id}'),
                            topic: t,
                            flat: true),
                        const SizedBox(height: 16),
                        ChapterMaterialsCard(
                          materials: materials,
                          onAdd: () => _addMaterial(),
                          onOpen: (m) => openMaterialItem(context, m),
                          onRemove: _removeMaterial,
                        ),
                      ];
                      final wide = constraints.maxWidth >= 720;
                      final showEmpty = !bodyLoading && _readerEntries.isEmpty;
                      final stateCount = bodyLoading || showEmpty ? 1 : 0;
                      if (!wide) {
                        final total = head.length + _readerEntries.length +
                            stateCount + tail.length;
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _rail(index),
                            Expanded(
                              child: ListView.builder(
                                controller: _scroll,
                                padding: const EdgeInsets.fromLTRB(6, 22, 18, 34),
                                itemCount: total,
                                itemBuilder: (context, i) {
                                  if (i < head.length) return head[i];
                                  final bodyStart = head.length;
                                  final bodyEnd = bodyStart + _readerEntries.length;
                                  if (i < bodyEnd) {
                                    return _readerEntry(i - bodyStart);
                                  }
                                  if (stateCount == 1 && i == bodyEnd) {
                                    return _bodyStateWidget();
                                  }
                                  final tailIndex = i - bodyEnd - stateCount;
                                  return tail[tailIndex];
                                },
                              ),
                            ),
                          ],
                        );
                      }

                      final pairCount = (_readerEntries.length / 2).ceil();
                      final total = 1 + pairCount + stateCount + 1;
                      return ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(40, 26, 40, 40),
                        itemCount: total,
                        itemBuilder: (context, row) {
                          if (row == 0) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: head),
                                ),
                                Container(
                                  width: 1,
                                  margin: const EdgeInsets.symmetric(horizontal: 32),
                                  height: 80,
                                  color: T.border,
                                ),
                                const Expanded(child: SizedBox.shrink()),
                              ],
                            );
                          }
                          final bodyRow = row - 1;
                          if (bodyRow < pairCount) {
                            final left = bodyRow * 2;
                            final right = left + 1;
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: _readerEntry(left)),
                                Container(
                                  width: 1,
                                  margin: const EdgeInsets.symmetric(horizontal: 32),
                                  height: 80,
                                  color: T.border,
                                ),
                                Expanded(
                                    child: right < _readerEntries.length
                                        ? _readerEntry(right)
                                        : const SizedBox.shrink()),
                              ],
                            );
                          }
                          if (stateCount == 1 && bodyRow == pairCount) {
                            return _bodyStateWidget();
                          }
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Expanded(child: SizedBox.shrink()),
                              Container(
                                width: 1,
                                margin: const EdgeInsets.symmetric(horizontal: 32),
                                height: 80,
                                color: T.border,
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: tail,
                                ),
                              ),
                            ],
                          );
                        },
                      );
                    }),
                    if (index > 0)
                      Positioned(
                          left: 0,
                          top: 0,
                          bottom: 0,
                          child: Center(child: _edgeChevron(false))),
                    if (index >= 0 && index < chapters.length - 1)
                      Positioned(
                          right: 0,
                          top: 0,
                          bottom: 0,
                          child: Center(child: _edgeChevron(true))),
                  ],
                ),
              ),
            ),
            _sectionBar(),
            _readerBar(t, index),
          ],
        ),
        if (_outlineOpen && _sectionTitles.isNotEmpty)
          Positioned.fill(
            top: 59,
            child: ModalBarrier(
              dismissible: true,
              color: Colors.black.withValues(alpha: .28),
              onDismiss: () => setState(() => _outlineOpen = false),
              semanticsLabel: 'Close chapter headings',
            ),
          ),
        if (_outlineOpen && _sectionTitles.isNotEmpty)
          Positioned(
            top: 60,
            right: 12,
            width: MediaQuery.of(context).size.width * .8,
            child: _outline(),
          ),
      ],
    );
  }

  Widget _bodyStateWidget() {
    if (bodyLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return GestureDetector(
      onTap: _editText,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Text('This chapter has no text yet. Tap to write it.',
            style: TextStyle(
                fontFamily: 'Georgia',
                fontSize: 14,
                height: 1.7,
                fontStyle: FontStyle.italic,
                color: T.muted)),
      ),
    );
  }

  /// The prose with the pictures and tables set between the paragraphs, so the
  /// page reads as one column rather than three separate blocks.
  TextSpan _span(ChapterRun r) {
    final rt = _rt;
    return TextSpan(
      text: r.text,
      style: TextStyle(
        fontWeight: r.bold ? FontWeight.w700 : FontWeight.w400,
        fontStyle: r.italic ? FontStyle.italic : FontStyle.normal,
        decoration: r.underline ? TextDecoration.underline : TextDecoration.none,
        decorationColor: Color(rt.ink),
        color: r.colour
            ? (night ? const Color(0xFFE0A96D) : T.indigo)
            : Color(rt.ink),
        backgroundColor: r.highlight ? T.amberSoft : null,
      ),
    );
  }

  TextAlign _alignOf(ChapterBlock b) => switch (b.align) {
        1 => TextAlign.center,
        2 => TextAlign.right,
        _ => TextAlign.left,
      };

  /// Jump to the start of a section: it opens first, then the page scrolls to
  /// the heading itself, not to the middle of its text.
  void _jumpTo(int section) {
    if (section < 0 || section >= _sectionTitles.length) return;
    setState(() {
      _folded.remove(section);
      _currentSection = section;
      _outlineOpen = false;
    });
    final blockIndex = _sectionBlockIndexes[section];
    final entryIndex = _readerEntries.indexWhere((entry) => entry.blockIndex == blockIndex);
    if (entryIndex < 0 || !_scroll.hasClients) return;

    final screenWidth = MediaQuery.sizeOf(context).width;
    final wide = screenWidth >= 720;
    final width = (wide ? (screenWidth - 120) / 2 : screenWidth - 120)
        .clamp(240.0, 900.0)
        .toDouble();
    final font = 15.5 * fontScale;
    var estimate = 150.0;
    if (wide) {
      for (var i = 0; i < entryIndex; i += 2) {
        final left = _estimateEntryHeight(_readerEntries[i], width, font);
        final right = i + 1 < entryIndex
            ? _estimateEntryHeight(_readerEntries[i + 1], width, font)
            : 0.0;
        estimate += left > right ? left : right;
      }
    } else {
      for (var i = 0; i < entryIndex; i++) {
        estimate += _estimateEntryHeight(_readerEntries[i], width, font);
      }
    }
    final target = estimate.clamp(0.0, _scroll.position.maxScrollExtent);
    _scroll.jumpTo(target.toDouble());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _headingKeys[section]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(ctx,
            duration: const Duration(milliseconds: 240), alignment: 0.02);
      }
    });
  }

  double _estimateEntryHeight(_ReaderEntry entry, double width, double font) {
    if (entry.image != null) return 180;
    if (entry.table != null) return 220;
    final blockIndex = entry.blockIndex;
    if (blockIndex == null || blockIndex < 0 || blockIndex >= _parsedBlocks.length) {
      return 12;
    }
    final block = _parsedBlocks[blockIndex];
    if (block.heading) return 58;
    if (block.table != null) return 180;
    if (block.note) return 110;
    final charsPerLine = width / (font * .55);
    final lines = (plainText(block.text).length / charsPerLine)
        .ceil()
        .clamp(1, 10000)
        .toInt();
    return lines * font * (block.bullet || block.number != null ? 1.7 : 1.85) + 16;
  }

  void _stepSection(int step) {
    final next = (_currentSection + step)
        .clamp(0, _sectionTitles.isEmpty ? 0 : _sectionTitles.length - 1);
    _jumpTo(next);
  }

  Widget _readerEntry(int entryIndex) {
    final entry = _readerEntries[entryIndex];
    if (entry.image != null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: _figure(entry.image!),
      );
    }
    if (entry.table != null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: _table(entry.table!),
      );
    }
    final blockIndex = entry.blockIndex;
    if (blockIndex == null || blockIndex < 0 || blockIndex >= _parsedBlocks.length) {
      return const SizedBox.shrink();
    }
    final block = _parsedBlocks[blockIndex];
    final section = _blockSections[blockIndex];
    if (!block.heading && section >= 0 && _folded.contains(section)) {
      return const SizedBox.shrink();
    }

    if (block.table != null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Container(
          decoration: BoxDecoration(
              border: Border.all(color: T.border),
              borderRadius: BorderRadius.circular(10)),
          clipBehavior: Clip.antiAlias,
          child: _tableGrid(block.table!, headerRow: true, ink: Color(_rt.ink)),
        ),
      );
    }
    if (block.note) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
              color: night ? const Color(0xFF2A241C) : T.amberSoft,
              borderRadius: BorderRadius.circular(12),
              border: Border(left: BorderSide(color: T.indigo, width: 3))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.sticky_note_2_rounded, size: 16, color: T.indigo),
              const SizedBox(width: 8),
              Expanded(
                child: Text(plainText(block.text),
                    style: TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        fontStyle: FontStyle.italic,
                        color: Color(_rt.ink))),
              ),
            ],
          ),
        ),
      );
    }
    if (block.heading) {
      final folded = _folded.contains(section);
      return Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: InkWell(
          key: _headingKeys[section],
          onTap: () => setState(() {
            if (folded) {
              _folded.remove(section);
            } else {
              _folded.add(section);
            }
          }),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      _isSectionLabel(block)
                          ? plainText(block.text).toUpperCase()
                          : plainText(block.text),
                      style: TextStyle(
                          fontFamily: 'Georgia',
                          fontSize: (block.level == 2 ? 16.5 : 19) * fontScale,
                          height: 1.4,
                          letterSpacing: _isSectionLabel(block) ? 1.6 : 0,
                          fontWeight: FontWeight.w700,
                          color: _isSectionLabel(block)
                              ? (night ? const Color(0xFFD9A46B) : T.indigo)
                              : Color(_rt.ink)),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: 8, top: 3),
                    child: Icon(
                        folded
                            ? Icons.keyboard_arrow_right_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 20,
                        color: folded ? T.indigo : T.muted),
                  ),
                ],
              ),
              if (folded)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text('folded · tap to open',
                      style: TextStyle(fontSize: 10.5, color: T.faint)),
                ),
            ],
          ),
        ),
      );
    }

    final body = 15.5 * fontScale;
    if (block.bullet || block.number != null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1, right: 8),
              child: Text(block.number == null ? '•' : '${block.number}.',
                  style: TextStyle(
                      fontFamily: 'Georgia',
                      fontSize: body,
                      fontWeight: FontWeight.w700,
                      color: block.number == null
                          ? (night ? const Color(0xFFD9A46B) : T.indigo)
                          : Color(_rt.ink))),
            ),
            Expanded(
              child: SelectableText.rich(
                contextMenuBuilder: _selectionMenu,
                TextSpan(children: [for (final r in inlineRuns(block.text)) _span(r)]),
                style: TextStyle(
                    fontFamily: 'Georgia',
                    fontSize: body,
                    height: 1.7,
                    color: Color(_rt.ink)),
              ),
            ),
          ],
        ),
      );
    }

    var paraText = block.text;
    Widget? quote;
    if (blockIndex == _pullQuoteBlock) {
      final plain = plainText(block.text).trim();
      final cut = plain.indexOf('. ');
      if (cut >= 40 && cut <= 160) {
        quote = _pullQuote(plain.substring(0, cut + 1));
        final after = plain.substring(cut + 1).trim();
        if (after.isEmpty) return quote!;
        paraText = after;
      } else if (plain.isNotEmpty && plain.length <= 110) {
        return _pullQuote(plain);
      }
    }
    final spans = <TextSpan>[
      for (final run in inlineRuns(paraText)) _span(run),
    ];
    final text = SelectableText.rich(
      contextMenuBuilder: _selectionMenu,
      TextSpan(children: spans),
      textAlign: block.align != 0 ? _alignOf(block) : TextAlign.justify,
      style: TextStyle(
          fontFamily: 'Georgia',
          fontSize: body,
          height: 1.85,
          color: Color(_rt.ink)),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: quote == null
          ? text
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [quote, text]),
    );
  }

  Widget _figure(MaterialItem m) {
    final bytes = imageBytes[m.id];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          onTap: bytes == null
              ? null
              : () => openChapterImage(context, bytes, m.title),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: bytes == null
                ? Container(height: 120, color: T.canvas)
                : Image.memory(bytes, fit: BoxFit.contain),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          m.title,
          textAlign: TextAlign.center,
          style: TextStyle(
              fontFamily: 'Georgia',
              fontStyle: FontStyle.italic,
              fontSize: 11.5,
              color: T.muted),
        ),
      ],
    );
  }

  /// A table on the page. Columns are never squeezed to fit the phone: each
  /// one is at least as wide as its longest word, so a cell reads as words
  /// instead of one letter per line, and a table wider than the page scrolls
  /// sideways inside it.
  Widget _tableGrid(List<List<String>> rows,
      {required bool headerRow, required Color ink}) {
    final cols = rows.isEmpty
        ? 0
        : rows.map((r) => r.length).reduce((a, b) => a > b ? a : b);
    if (cols == 0) return const SizedBox.shrink();
    final widths = <double>[];
    for (var c = 0; c < cols; c++) {
      var longest = 3;
      for (final r in rows) {
        if (c >= r.length) continue;
        for (final w in r[c].split(RegExp(r'\s+'))) {
          if (w.length > longest) longest = w.length;
        }
      }
      // 7.6 is about the width of one Georgia character at 12.5, plus the cell
      // padding; the floor keeps a narrow column usable, the cap stops one long
      // word from pushing the whole table off the screen.
      widths.add((longest * 7.6 + 20).clamp(88.0, 210.0));
    }
    final total = widths.reduce((a, b) => a + b);
    final grid = Table(
      border: TableBorder.symmetric(inside: BorderSide(color: T.borderSoft)),
      defaultVerticalAlignment: TableCellVerticalAlignment.top,
      columnWidths: {
        for (var c = 0; c < cols; c++) c: FixedColumnWidth(widths[c]),
      },
      children: [
        for (var r = 0; r < rows.length; r++)
          TableRow(
            decoration: BoxDecoration(
                color: headerRow && r == 0
                    ? T.indigoSoft.withValues(alpha: 0.35)
                    : null),
            children: [
              for (var c = 0; c < cols; c++)
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                  child: Text(c < rows[r].length ? rows[r][c] : '',
                      softWrap: true,
                      style: TextStyle(
                          fontFamily: 'Georgia',
                          fontSize: 12.5,
                          height: 1.35,
                          fontWeight: headerRow && r == 0
                              ? FontWeight.w700
                              : FontWeight.w400,
                          color: ink)),
                ),
            ],
          ),
      ],
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(width: total, child: grid),
    );
  }

  Widget _table(ChapterTable table) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (table.title.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(table.title.toUpperCase(),
                style: TextStyle(
                    fontSize: 10,
                    letterSpacing: 1.4,
                    fontWeight: FontWeight.w700,
                    color: T.indigo)),
          ),
        _tableGrid([
          table.columns,
          for (final row in table.rows) row,
        ], headerRow: false, ink: T.inkSoft),
      ],
    );
  }

  bool _isSectionLabel(ChapterBlock b) {
    final text = plainText(b.text);
    if (!b.heading || text.isEmpty || text.length > 34) return false;
    return !RegExp(r'^\d').hasMatch(text);
  }

  /// The chapter's headings, opened from the reader app bar. The list is
  /// built from the chapter's own heading blocks and tracks the visible section.
  Widget _outline() {
    if (_sectionTitles.isEmpty) return const SizedBox.shrink();
    return Material(
      color: T.card,
      elevation: 10,
      shadowColor: Colors.black.withValues(alpha: .16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: T.border, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('IN THIS CHAPTER',
                            style: TextStyle(
                                fontSize: 10,
                                letterSpacing: 1.35,
                                fontWeight: FontWeight.w700,
                                color: T.indigo)),
                        const SizedBox(height: 3),
                        Text('${_sectionTitles.length} sections',
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: T.ink)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close chapter headings',
                    onPressed: () => setState(() => _outlineOpen = false),
                    icon: Icon(Icons.close_rounded, size: 19, color: T.muted),
                    constraints:
                        const BoxConstraints(minWidth: 36, minHeight: 36),
                    padding: EdgeInsets.zero,
                  ),
                ],
              ),
            ),
            Divider(height: 1, thickness: 1, color: T.border),
            ConstrainedBox(
              constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * .58),
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                itemCount: _sectionTitles.length,
                itemBuilder: (context, i) {
                  final current = i == _currentSection;
                  final subheading =
                      i < _sectionLevels.length && _sectionLevels[i] >= 2;
                  final title = _sectionTitles[i];
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => _jumpTo(i),
                      child: Container(
                        padding: EdgeInsets.fromLTRB(
                            subheading ? 28 : 10, 8, 10, 8),
                        decoration: BoxDecoration(
                          color: current ? T.amberSoft : null,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 22,
                              child: Text(
                                subheading ? '' : (_ownNumber(title) ?? '•'),
                                style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: current ? T.indigo : T.faint),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                _outlineLabel(title),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: subheading ? 12.3 : 13,
                                  height: 1.35,
                                  fontWeight: current
                                      ? FontWeight.w700
                                      : FontWeight.w400,
                                  color: current
                                      ? T.ink
                                      : subheading
                                          ? T.muted
                                          : T.ink,
                                ),
                              ),
                            ),
                            if (current)
                              Padding(
                                padding: const EdgeInsets.only(left: 6, top: 5),
                                child: Icon(Icons.circle,
                                    size: 6, color: T.indigo),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
    );
  }

  /// Previous and next section, with the section he is in named between them.
  Widget _sectionBar() {
    if (_sectionTitles.length < 2) return const SizedBox.shrink();
    final at = _currentSection.clamp(0, _sectionTitles.length - 1);
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
      decoration: BoxDecoration(
          color: T.canvas, border: Border(top: BorderSide(color: T.border))),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Previous section',
            onPressed: at > 0 ? () => _stepSection(-1) : null,
            icon: const Icon(Icons.chevron_left, size: 20),
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
          ),
          Expanded(
            child: Text(
              '${at + 1} of ${_sectionTitles.length} · ${_sectionTitles[at]}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: T.muted),
            ),
          ),
          IconButton(
            tooltip: 'Next section',
            onPressed:
                at < _sectionTitles.length - 1 ? () => _stepSection(1) : null,
            icon: const Icon(Icons.chevron_right, size: 20),
            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
          ),
        ],
      ),
    );
  }

  /// The copper rail down the left of the reading page, carrying the chapter
  /// number the way a magazine runs its section marker.
  Widget _rail(int index) {
    return SizedBox(
      width: 46,
      child: Column(
        children: [
          const SizedBox(height: 26),
          RotatedBox(
            quarterTurns: 3,
            child: Text('CHAPTER ${index < 0 ? 1 : index + 1}',
                maxLines: 1,
                style: TextStyle(
                    fontSize: 10.5,
                    letterSpacing: 2.4,
                    fontWeight: FontWeight.w700,
                    color: T.indigo)),
          ),
          const SizedBox(height: 10),
          Expanded(
              child: Container(
                  width: 1.5, color: T.indigo.withValues(alpha: .35))),
        ],
      ),
    );
  }

  /// One sentence of the chapter set as a pull-quote, after the opening
  /// section.
  Widget _pullQuote(String text) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
            color: T.card,
            border: Border(left: BorderSide(color: T.indigo, width: 3))),
        child: Text(text,
            style: TextStyle(
                fontFamily: 'Georgia',
                fontSize: 16.5 * fontScale,
                height: 1.45,
                fontStyle: FontStyle.italic,
                color: T.indigo)),
      );

  String _pullSentence(String text) {
    final plain = plainText(text).trim();
    final cut = plain.indexOf('. ');
    if (cut >= 40 && cut <= 160) return plain.substring(0, cut + 1);
    if (plain.length <= 110) return plain;
    return '';
  }

  Widget _readerHeader(Topic t, int index) {
    return Container(
      color: T.canvas,
      padding: const EdgeInsets.fromLTRB(4, 6, 6, 6),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: () => AppState.I.back(),
            icon: Icon(Icons.arrow_back_rounded, size: 21, color: T.ink),
            constraints: const BoxConstraints(minWidth: 40, minHeight: 44),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(book?.name ?? 'Chapter',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: T.ink,
                        letterSpacing: -0.2)),
                const SizedBox(height: 1),
                Text(
                    '${chapters.length == 1 ? 'One chapter' : '${chapters.length} chapters'} in this book',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 10.5,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w700,
                        color: T.muted)),
              ],
            ),
          ),
          if (_sectionTitles.isNotEmpty)
            IconButton(
              tooltip: 'Headings in this chapter',
              onPressed: () => setState(() => _outlineOpen = !_outlineOpen),
              icon: Icon(Icons.format_list_bulleted_rounded,
                  size: 21, color: _outlineOpen ? T.indigo : T.inkSoft),
              constraints: const BoxConstraints(minWidth: 36, minHeight: 44),
              padding: EdgeInsets.zero,
            ),
          IconButton(
            tooltip: bookmarked ? 'Remove the bookmark' : 'Bookmark this chapter',
            onPressed: _toggleBookmark,
            icon: Icon(
                bookmarked
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
                size: 21,
                color: bookmarked ? T.indigo : T.inkSoft),
            constraints: const BoxConstraints(minWidth: 40, minHeight: 44),
          ),
          IconButton(
            tooltip: 'Questions in this chapter',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => BookQuestionsPage(
                      moduleId: t.moduleId,
                      topicId: t.id,
                      title: t.name,
                    ))),
            icon: Icon(Icons.quiz_outlined, size: 21, color: T.inkSoft),
            constraints: const BoxConstraints(minWidth: 40, minHeight: 44),
          ),
          IconButton(
            tooltip: 'Search the book',
            onPressed: () {
              final b = book;
              if (b == null) return;
              Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => BookSearchPage(moduleId: b.id)));
            },
            icon: Icon(Icons.search_rounded, size: 21, color: T.inkSoft),
            constraints: const BoxConstraints(minWidth: 40, minHeight: 44),
          ),
          PopupMenuButton<String>(
            tooltip: 'Chapter',
            icon: Icon(Icons.more_vert_rounded, size: 20, color: T.muted),
            onSelected: (v) {
              switch (v) {
                case 'text':
                  _editText();
                case 'refs':
                  _editReferences();
                case 'questions':
                  Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => BookQuestionsPage(
                            moduleId: t.moduleId,
                            topicId: t.id,
                            title: t.name,
                          )));
                case 'media':
                  _mediaSheet();
                case 'size':
                  _fontSheet();
                case 'night':
                  _toggleNight();
                case 'contents':
                  _openContents();
                case 'io':
                  _importExportSheet(t);
                case 'practice':
                  Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => ChapterQuizPage(
                          topic: t,
                          bookName: book?.name ?? '',
                          chapterNumber: _index + 1)));
              }
            },
            itemBuilder: (ctx) => [
              const PopupMenuItem(value: 'text', child: Text('Edit the text')),
              const PopupMenuItem(value: 'refs', child: Text('References')),
              const PopupMenuItem(value: 'questions', child: Text('Questions in this chapter')),
              const PopupMenuItem(
                  value: 'media', child: Text('Add picture or table')),
              PopupMenuItem(
                value: 'size',
                // A+ and A− as two icons on one row: a tap changes the size
                // straight away and closes the menu.
                child: Row(
                  children: [
                    Text('Text size',
                        style: TextStyle(fontSize: 14, color: T.ink)),
                    const Spacer(),
                    InkWell(
                      onTap: () {
                        Navigator.pop(ctx);
                        _setFont(-0.08);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Row(children: [
                          Text('A',
                              style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: T.ink)),
                          Icon(Icons.remove, size: 12, color: T.ink),
                        ]),
                      ),
                    ),
                    InkWell(
                      onTap: () {
                        Navigator.pop(ctx);
                        _setFont(0.08);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Row(children: [
                          Text('A',
                              style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: T.ink)),
                          Icon(Icons.add, size: 12, color: T.ink),
                        ]),
                      ),
                    ),
                  ],
                ),
              ),
              const PopupMenuItem(
                  value: 'night', child: Text('Night reading')),
              if (book != null)
                const PopupMenuItem(
                    value: 'io', child: Text('Import / Export')),
              const PopupMenuItem(
                  value: 'practice', child: Text('Practice this chapter')),
            ],
          ),
        ],
      ),
    );
  }

  /// The thin copper line under the header: how far into the book he is.
  Widget _progressStrip(BookPages pages, int page) {
    if (chapterLengthsLoading) {
      return SizedBox(
        height: 3,
        child: LinearProgressIndicator(
          backgroundColor: night ? const Color(0xFF3A332A) : const Color(0xFFEFE3D0),
          valueColor: AlwaysStoppedAnimation<Color>(
              night ? const Color(0xFFD9A46B) : T.indigo),
        ),
      );
    }
    final value = pages.total <= 1 ? 1.0 : (page - 1) / pages.total;
    return SizedBox(
      height: 3,
      child: LinearProgressIndicator(
        value: value,
        backgroundColor: night ? const Color(0xFF3A332A) : const Color(0xFFEFE3D0),
        valueColor: AlwaysStoppedAnimation<Color>(
            night ? const Color(0xFFD9A46B) : T.indigo),
      ),
    );
  }

  /// The reader bar: contents, bookmark, text size and night.
  Widget _readerBar(Topic t, int index) {
    Widget item(IconData icon, String label, VoidCallback onTap,
        {bool active = false}) {
      final colour = active ? T.indigo : T.muted;
      return Expanded(
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 20, color: colour),
                const SizedBox(height: 3),
                Text(label,
                    style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: colour)),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
          color: T.canvas, border: Border(top: BorderSide(color: T.borderSoft))),
      child: Row(
        children: [
          item(Icons.menu_rounded, 'Contents', _openContents),
          item(
              bookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
              'Bookmark', _toggleBookmark,
              active: bookmarked),
          item(Icons.format_size_rounded, 'Text size', _fontSheet),
          item(night ? Icons.dark_mode_rounded : Icons.dark_mode_outlined,
              'Night', _toggleNight,
              active: night),
        ],
      ),
    );
  }

  Future<void> _mediaSheet() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: T.card,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.image_outlined, color: T.indigo),
              title: const Text('Add a picture'),
              onTap: () => Navigator.pop(ctx, 'image'),
            ),
            ListTile(
              leading: Icon(Icons.table_chart_outlined, color: T.indigo),
              title: const Text('Add a table'),
              onTap: () => Navigator.pop(ctx, 'table'),
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
    if (choice == 'image') await _addImage();
    if (choice == 'table') await _addTable();
  }

  Future<void> _importExportSheet(Topic t) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: T.card,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.upload_file_rounded, color: T.indigo),
              title: const Text('Import chapters'),
              onTap: () => Navigator.pop(ctx, 'import'),
            ),
            ListTile(
              leading: Icon(Icons.ios_share_rounded, color: T.indigo),
              title: const Text('Export this chapter'),
              onTap: () => Navigator.pop(ctx, 'export'),
            ),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
    if (choice == 'import') await _importChapters();
    if (choice == 'export') await exportChapterSheet(context, book: book, topic: t);
  }

  Future<void> _fontSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: T.card,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Text size',
                  style: TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700, color: T.ink)),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        _setFont(-0.08);
                        Navigator.pop(ctx);
                      },
                      icon: const Icon(Icons.text_decrease, size: 18),
                      label: const Text('Smaller'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        _setFont(0.08);
                        Navigator.pop(ctx);
                      },
                      style: FilledButton.styleFrom(backgroundColor: T.indigo),
                      icon: const Icon(Icons.text_increase, size: 18),
                      label: const Text('Larger'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _runningHeader(Topic t, int index) {
    final counter = Text(
      'Chapter ${index < 0 ? 1 : index + 1} of ${chapters.length}',
      maxLines: 1,
      softWrap: false,
      style: TextStyle(
          fontSize: 10.5,
          letterSpacing: 1.1,
          fontWeight: FontWeight.w600,
          color: T.muted),
    );
    final name = (book?.name ?? '').toUpperCase();
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 8, 8, 8),
      decoration: BoxDecoration(
          color: T.canvas,
          border: Border(bottom: BorderSide(color: T.borderSoft))),
      child: LayoutBuilder(builder: (context, c) {
        // On a narrow phone the header carries the book name and the chapter
        // counter only; import and export live one tap away in the menu, so the
        // name is never squeezed to «ANTENA…» against the counter.
        final narrow = c.maxWidth < 400;
        return Row(
          children: [
            // The book name is never cut and never pushed into the counter: it
            // shrinks to the room it has, and the counter keeps its own width.
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    name,
                    maxLines: 1,
                    softWrap: false,
                    style: TextStyle(
                        fontSize: 10.5,
                        letterSpacing: narrow ? 0.6 : 1.1,
                        fontWeight: FontWeight.w600,
                        color: T.muted),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            counter,
            const SizedBox(width: 4),
          IconButton(
            tooltip: 'Questions in this chapter',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => BookQuestionsPage(
                      moduleId: t.moduleId,
                      topicId: t.id,
                      title: t.name,
                    ))),
            icon: Icon(Icons.quiz_outlined, size: 18, color: T.inkSoft),
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 36),
            padding: EdgeInsets.zero,
          ),
          IconButton(
            tooltip: 'Edit the text',
            onPressed: _editText,
            icon: Icon(Icons.edit_rounded, size: 18, color: T.inkSoft),
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 36),
            padding: EdgeInsets.zero,
          ),
          IconButton(
            tooltip: bookmarked ? 'Remove the bookmark' : 'Bookmark this chapter',
            onPressed: _toggleBookmark,
            icon: Icon(
                bookmarked
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
                size: 18,
                color: bookmarked ? T.indigo : T.inkSoft),
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 36),
            padding: EdgeInsets.zero,
          ),
          // Import and export sit beside the chapter count, where the eye
          // already is: the same two actions the book page carries.
          if (!narrow) ...[
            IconButton(
              tooltip: 'Import chapters',
              onPressed: _importChapters,
              icon: Icon(Icons.upload_file_rounded, size: 18, color: T.inkSoft),
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 36),
              padding: EdgeInsets.zero,
            ),
            IconButton(
              tooltip: 'Export this chapter',
              onPressed: () => exportChapterSheet(context, book: book, topic: t),
              icon: Icon(Icons.ios_share_rounded, size: 18, color: T.inkSoft),
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 36),
              padding: EdgeInsets.zero,
            ),
          ],
          PopupMenuButton<String>(
            tooltip: 'Chapter',
            icon: Icon(Icons.more_vert_rounded, size: 18, color: T.muted),
            onSelected: (v) {
              switch (v) {
                case 'text':
                  _editText();
                case 'image':
                  _addImage();
                case 'table':
                  _addTable();
                case 'import':
                  _importChapters();
                case 'contents':
                  _openContents();
                case 'bigger':
                  _setFont(0.08);
                case 'smaller':
                  _setFont(-0.08);
                case 'night':
                  _toggleNight();
                case 'export':
                  exportChapterSheet(context, book: book, topic: t);
                case 'practice':
                  Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => ChapterQuizPage(
                          topic: t,
                          bookName: book?.name ?? '',
                          chapterNumber: _index + 1)));
                case 'book':
                  // Back to the book this chapter came from, one step.
                  AppState.I.closeTopic();
              }
            },
            itemBuilder: (ctx) => [
              const PopupMenuItem(value: 'text', child: Text('Edit the text')),
              const PopupMenuItem(value: 'image', child: Text('Add a picture')),
              const PopupMenuItem(value: 'table', child: Text('Add a table')),
              const PopupMenuItem(
                  value: 'bigger',
                  child: Row(children: [
                    Text('A',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                    SizedBox(width: 2),
                    Icon(Icons.add, size: 13),
                  ])),
              const PopupMenuItem(
                  value: 'smaller',
                  child: Row(children: [
                    Text('A',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                    SizedBox(width: 2),
                    Icon(Icons.remove, size: 13),
                  ])),
              const PopupMenuItem(value: 'night', child: Text('Night reading')),
              if (book != null)
                const PopupMenuItem(
                    value: 'contents', child: Text('Contents')),
              if (book != null)
                const PopupMenuItem(
                    value: 'import', child: Text('Import chapters')),
              const PopupMenuItem(
                  value: 'export', child: Text('Export this chapter')),
              const PopupMenuItem(
                  value: 'practice', child: Text('Practice this chapter')),
              if (book != null)
                const PopupMenuItem(
                    value: 'book', child: Text('Back to the book')),
            ],
          ),
        ],
        );
      }),
    );
  }

  Widget _edgeChevron(bool forward) {
    return GestureDetector(
      onTap: () => _turn(forward ? 1 : -1),
      child: Container(
        width: 22,
        height: 84,
        alignment: Alignment.center,
        color: Colors.transparent,
        child: Icon(forward ? Icons.chevron_right : Icons.chevron_left,
            size: 18, color: T.faint),
      ),
    );
  }

  Widget _foot(int index) {
    final pages = bookPagination(chapters);
    final page = pages.pageOf(index);
    final percent = (pages.progressOf(index) * 100).round();
    return Container(
      padding: const EdgeInsets.fromLTRB(26, 8, 26, 10),
      decoration: BoxDecoration(
          color: T.canvas,
          border: Border(top: BorderSide(color: T.borderSoft))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: pages.total <= 1 ? 1 : (page - 1) / pages.total,
              minHeight: 3,
              backgroundColor: T.borderSoft,
              valueColor: AlwaysStoppedAnimation<Color>(T.indigo),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text('page $page of ${pages.total}',
                  style: TextStyle(fontSize: 10.5, color: T.muted)),
              const Spacer(),
              Text(
                  'Chapter ${index < 0 ? 1 : index + 1} of ${chapters.length}',
                  style: TextStyle(fontSize: 10.5, color: T.muted)),
            ],
          ),
        ],
      ),
    );
  }

}

class EmptyStateText extends StatelessWidget {
  final String message;
  const EmptyStateText(this.message, {super.key});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(message,
              style: TextStyle(fontSize: 13, color: T.muted),
              textAlign: TextAlign.center),
        ),
      );
}

/// A heading's own number when the source gave it one ("8.3", "1"), or null
/// when it never did. Nothing is auto-numbered, so two sections can never end
/// up carrying the same number.
String? _ownNumber(String title) =>
    RegExp(r'^\s*(\d+(?:\.\d+)*)\.?\s').firstMatch(title)?.group(1);

/// The section title without its own number, for the map rows that print the
/// number in their own column, so it is never shown twice.
String _outlineLabel(String title) =>
    title.replaceFirst(RegExp(r'^\s*\d+(?:\.\d+)*\.?\s+'), '').trim();

/// The chapter in short: its own headings, in order, at the end of the page.
/// It is built from what the chapter already says, not written by hand, so a
/// chapter edited later still gives a true summary.
class _ChapterRecap extends StatelessWidget {
  final List<String> titles;
  const _ChapterRecap({required this.titles});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: T.canvas,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: T.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.summarize_outlined, size: 15, color: T.indigo),
              const SizedBox(width: 8),
              Text('In short',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: T.ink)),
            ],
          ),
          const SizedBox(height: 8),
          for (final t in titles)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 5, right: 8),
                    child: Icon(Icons.circle, size: 5, color: T.indigo),
                  ),
                  Expanded(
                    child: Text(t,
                        style: TextStyle(fontSize: 12.5, color: T.inkSoft, height: 1.45)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// What the chapter is meant to teach: the learning objectives the course
/// specification already holds for this book, at the head of the chapter.
class _ChapterObjectives extends StatelessWidget {
  final List<Map<String, Object?>> items;
  final bool night;
  final List<String> keyWords;
  const _ChapterObjectives({required this.items, required this.night, this.keyWords = const []});

  @override
  Widget build(BuildContext context) {
    final ink = Color(ReaderTheme(night).ink);
    final muted = Color(ReaderTheme(night).muted);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: night ? const Color(0xFF241F1A) : const Color(0xFFF6EFE2),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: night ? const Color(0xFF3A332A) : const Color(0xFFE3D3B8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.flag_outlined, size: 15, color: muted),
              const SizedBox(width: 8),
              Text('By the end of this chapter',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: ink)),
            ],
          ),
          const SizedBox(height: 8),
          for (final o in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 5, right: 8),
                    child: Icon(Icons.circle, size: 5, color: muted),
                  ),
                  Expanded(
                    child: Text(
                      [if (((o['code'] ?? '') as String).trim().isNotEmpty) '${o['code']}: ', '${o['text'] ?? ''}'].join(),
                      style: TextStyle(fontSize: 12.5, color: ink, height: 1.45),
                    ),
                  ),
                ],
              ),
            ),
          if (keyWords.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('Key words',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: muted)),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final w in keyWords)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: night ? const Color(0xFF2E2721) : Colors.white,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: night ? const Color(0xFF3A332A) : const Color(0xFFE3D3B8)),
                    ),
                    child: Text(w, style: TextStyle(fontSize: 11.5, color: ink)),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// The references that close a chapter, printed at the end of it.
class _ChapterReferences extends StatelessWidget {
  final String text;
  const _ChapterReferences({required this.text});

  @override
  Widget build(BuildContext context) {
    final lines = [
      for (final l in text.split('\n'))
        if (l.trim().isNotEmpty) l.trim(),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: T.canvas,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: T.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.library_books_outlined, size: 15, color: T.indigo),
              const SizedBox(width: 8),
              Text('References',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: T.ink)),
            ],
          ),
          const SizedBox(height: 8),
          for (final l in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(l,
                  style: TextStyle(fontSize: 12, color: T.inkSoft, height: 1.45)),
            ),
        ],
      ),
    );
  }
}
