import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../chapter_text.dart';
import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'chapter_content.dart';
import 'chapter_export.dart';
import 'chapter_practice.dart';
import 'material_actions.dart';
import 'medq_dialog.dart';
import 'system.dart';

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
  Topic? topic;
  Module? book;
  List<Topic> chapters = const [];
  List<MaterialItem> images = const [];
  List<ChapterTable> tables = const [];
  final Map<int, Uint8List> imageBytes = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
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
        imageBytes.clear();
      });
      _load();
    }
  }

  Future<void> _load() async {
    final t = await Dao.topic(widget.topicId);
    Module? mod;
    var list = <Topic>[];
    if (t != null) {
      final mods = await Dao.modules_();
      mod = mods.where((m) => m.id == t.moduleId).firstOrNull;
      list = await Dao.topics(t.moduleId);
    }
    final imgs = t == null ? <MaterialItem>[] : await Dao.topicImages(t.id);
    final bytes = <int, Uint8List>{};
    for (final m in imgs) {
      final b = await Dao.materialBytes(m.id);
      if (b != null && b.isNotEmpty) bytes[m.id] = Uint8List.fromList(b);
    }
    AppState.I.chapterBook = mod?.name;
    AppState.headerTitle.value = mod?.name ?? 'Chapter';
    if (!mounted) return;
    setState(() {
      topic = t;
      book = mod;
      chapters = list;
      images = imgs;
      imageBytes
        ..clear()
        ..addAll(bytes);
      tables = t == null ? const [] : const [];
      loading = false;
    });
    if (t != null) {
      final ts = await Dao.chapterTables(t.id);
      if (mounted) setState(() => tables = ts);
    }
  }

  int get _index => chapters.indexWhere((t) => t.id == widget.topicId);

  Future<void> _turn(int delta) async {
    final i = _index;
    final next = i + delta;
    if (i < 0 || next < 0 || next >= chapters.length) return;
    AppState.I.openTopic(chapters[next].id);
  }

  Future<void> _editText() async {
    final t = topic;
    if (t == null) return;
    final value = await editChapterText(context, t.body);
    if (value == null) return;
    await Dao.setTopicBody(t.id, value);
    await _load();
  }

  Future<void> _addImage() async {
    final t = topic;
    final b = book;
    if (t == null || b == null) return;
    final added = await addChapterImages(context, book: b, chapter: t);
    if (!added) return;
    await _load();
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
      return Center(
        child: EmptyStateText('This chapter is no longer here.'),
      );
    }
    final blocks = _blocks(t);
    final index = _index;
    return Column(
      children: [
        _runningHeader(t, index),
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
                  child: Container(color: T.card),
                  ),
                SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(26, 22, 26, 34),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('CHAPTER ${index < 0 ? 1 : index + 1}',
                          style: TextStyle(
                              fontSize: 11,
                              letterSpacing: 2,
                              fontWeight: FontWeight.w600,
                              color: T.indigo)),
                      const SizedBox(height: 8),
                      Text(t.name,
                          style: const TextStyle(
                              fontFamily: 'Georgia',
                              fontSize: 25,
                              height: 1.25,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF2B2A26))),
                      if ((book?.name ?? '').isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text('${book!.name} · ${book!.code}',
                            style: TextStyle(fontSize: 11.5, color: T.muted)),
                      ],
                      const SizedBox(height: 14),
                      Container(height: 1, color: T.border),
                      const SizedBox(height: 16),
                      ...blocks,
                      const SizedBox(height: 18),
                      Container(height: 1, color: T.border),
                      const SizedBox(height: 10),
                      ChapterPracticeCard(topic: t, flat: true),
                    ],
                  ),
                ),
                if (index > 0)
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    child: Center(child: _edgeChevron(false)),
                  ),
                if (index >= 0 && index < chapters.length - 1)
                  Positioned(
                    right: 0,
                    top: 0,
                    bottom: 0,
                    child: Center(child: _edgeChevron(true)),
                  ),
              ],
            ),
          ),
        ),
        _foot(index),
      ],
    );
  }

  /// The prose with the pictures and tables set between the paragraphs, so the
  /// page reads as one column rather than three separate blocks.
  List<Widget> _blocks(Topic t) {
    final body = (t.body ?? '').trim();
    final paras = body.isEmpty
        ? <String>[]
        : body.split(RegExp(r'\n\s*\n')).map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
    final items = <Widget>[
      for (final m in images)
        _figure(m),
      for (final table in tables) _table(table),
    ];
    final out = <Widget>[];
    final gaps = paras.isEmpty ? 1 : paras.length + 1;
    var itemIndex = 0;
    for (var i = 0; i < paras.length; i++) {
      final sentences = splitSentences(paras[i]);
      for (final sentence in sentences) {
        out.add(SelectableText(
          sentence,
          textAlign: sentenceFillsLine(sentence)
              ? TextAlign.justify
              : TextAlign.left,
          style: TextStyle(
              fontFamily: 'Georgia',
              fontSize: 15.5,
              height: 1.85,
              color: T.inkSoft),
        ));
        out.add(const SizedBox(height: 5));
      }
      out.add(const SizedBox(height: 8));
      // Spread the pictures and tables through the text, one after each
      // stretch of prose, so nothing is stacked at the end.
      final due = ((itemIndex + 1) * gaps / (items.length + 1)).floor();
      if (items.isNotEmpty && due <= i + 1 && itemIndex < items.length) {
        out.add(items[itemIndex++]);
        out.add(const SizedBox(height: 12));
      }
    }
    while (itemIndex < items.length) {
      out.add(items[itemIndex++]);
      out.add(const SizedBox(height: 12));
    }
    if (paras.isEmpty && items.isEmpty) {
      out.add(GestureDetector(
        onTap: _editText,
        child: Text('This chapter has no text yet. Tap to write it.',
            style: TextStyle(
                fontFamily: 'Georgia',
                fontSize: 14,
                height: 1.7,
                fontStyle: FontStyle.italic,
                color: T.muted)),
      ));
    }
    return out;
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
        Table(
          border: TableBorder(
            horizontalInside: BorderSide(color: T.border),
            bottom: BorderSide(color: T.border),
          ),
          defaultVerticalAlignment: TableCellVerticalAlignment.top,
          children: [
            TableRow(
              decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: T.ink, width: 1.4))),
              children: [
                for (final c in table.columns)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 6, 8, 6),
                    child: Text(c,
                        style: TextStyle(
                            fontFamily: 'Georgia',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: T.ink)),
                  ),
              ],
            ),
            for (final row in table.rows)
              TableRow(children: [
                for (var c = 0; c < table.columns.length; c++)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 7, 8, 7),
                    child: Text(c < row.length ? row[c] : '',
                        style: TextStyle(
                            fontFamily: 'Georgia',
                            fontSize: 11.5,
                            height: 1.4,
                            color: T.inkSoft)),
                  ),
              ]),
          ],
        ),
      ],
    );
  }

  Widget _runningHeader(Topic t, int index) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 8, 8, 8),
      decoration: BoxDecoration(
          color: T.canvas,
          border: Border(bottom: BorderSide(color: T.borderSoft))),
      child: Row(
        children: [
          Expanded(
            child: Text(
              (book?.name ?? '').toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 10.5,
                  letterSpacing: 1.1,
                  fontWeight: FontWeight.w600,
                  color: T.muted),
            ),
          ),
          Text(
            'Chapter ${index < 0 ? 1 : index + 1} of ${chapters.length}',
            style: TextStyle(
                fontSize: 10.5,
                letterSpacing: 1.1,
                fontWeight: FontWeight.w600,
                color: T.muted),
          ),
          PopupMenuButton<String>(
            tooltip: 'Chapter',
            icon: Icon(Icons.more_vert, size: 18, color: T.muted),
            onSelected: (v) {
              switch (v) {
                case 'text':
                  _editText();
                case 'image':
                  _addImage();
                case 'table':
                  _addTable();
                case 'export':
                  exportChapterSheet(context, book: book, topic: t);
                case 'practice':
                  AppState.I.practiceTopic(t.id, t.name);
                case 'book':
                  if (book != null) AppState.I.openBook(book!.id);
              }
            },
            itemBuilder: (ctx) => [
              const PopupMenuItem(value: 'text', child: Text('Edit the text')),
              const PopupMenuItem(value: 'image', child: Text('Add a picture')),
              const PopupMenuItem(value: 'table', child: Text('Add a table')),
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
      ),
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
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      decoration: BoxDecoration(
          color: T.canvas,
          border: Border(top: BorderSide(color: T.borderSoft))),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('${index + 1}',
              style: TextStyle(
                  fontFamily: 'Georgia', fontSize: 11.5, color: T.muted)),
          const SizedBox(width: 10),
          Text('·', style: TextStyle(fontSize: 11.5, color: T.faint)),
          const SizedBox(width: 10),
          Text(
            index < chapters.length - 1
                ? 'Swipe to turn the page'
                : 'Last chapter',
            style: TextStyle(fontSize: 11, color: T.muted),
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
