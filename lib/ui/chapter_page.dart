import 'dart:typed_data';

import 'package:flutter/material.dart';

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
import 'book_search_page.dart';
import 'chapter_export.dart';
import 'chapter_import.dart';
import 'chapter_practice.dart';
import 'chapter_quiz_page.dart';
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
  bool bookmarked = false;
  double fontScale = 1.0;
  bool night = false;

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
    if (t != null) await LastRead.set(t.moduleId, t.id);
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
    final scale = await ReaderSettings.fontScale();
    final dark = await ReaderSettings.night();
    if (mounted) {
      setState(() {
        fontScale = scale;
        night = dark;
      });
    }
    if (t != null) {
      final ts = await Dao.chapterTables(t.id);
      final marks = await Bookmarks.load();
      if (mounted) {
        setState(() {
          tables = ts;
          bookmarked = marks.contains(t.id);
        });
      }
    }
  }

  ReaderTheme get _rt => ReaderTheme(night);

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
    AppState.I.openTopic(chapters[next].id);
  }

  Future<void> _editText() async {
    final t = topic;
    if (t == null) return;
    final result = await editChapterText(context, t.body);
    if (result == null) return;
    await Dao.setTopicBody(t.id, result.text);
    await _load();
    if (result.addPicture) await _addImage();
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
      return Center(
        child: EmptyStateText('This chapter is no longer here.'),
      );
    }
    final blocks = _blocks(t);
    final index = _index;
    final pages = bookPagination(chapters);
    final page = pages.pageOf(index);
    return Column(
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
                      borderRadius:
                          const BorderRadius.vertical(top: Radius.circular(22)),
                    ),
                  ),
                ),
                LayoutBuilder(builder: (context, c) {
                  final pages = bookPagination(chapters);
                  final words = (t.body ?? '')
                      .split(RegExp(r'\s+'))
                      .where((w) => w.isNotEmpty)
                      .length;
                  final minutes = words == 0 ? 0 : (words / 200).ceil();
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
                    Text(
                        [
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
                  ];
                  final tail = <Widget>[
                    const SizedBox(height: 18),
                    Container(height: 1, color: T.border),
                    const SizedBox(height: 10),
                    ChapterPracticeCard(topic: t, flat: true),
                  ];
                  // A wide screen reads as an open book: two pages side by side,
                  // the header on the left page and the practice closing the right.
                  final wide = c.maxWidth >= 720;
                  if (!wide) {
                    // The magazine page: the chapter number runs up a copper
                    // rail on the left, the title and the text sit beside it.
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _rail(index),
                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(6, 22, 18, 34),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [...head, ...blocks, ...tail],
                            ),
                          ),
                        ),
                      ],
                    );
                  }
                  final split = (blocks.length / 2).ceil();
                  final left = [...head, ...blocks.take(split)];
                  final right = [...blocks.skip(split), ...tail];
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(40, 26, 40, 40),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: left,
                          ),
                        ),
                        Container(
                          width: 1,
                          margin: const EdgeInsets.symmetric(horizontal: 32),
                          color: T.border,
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: right,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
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
        _readerBar(t, index),
      ],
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

  List<Widget> _blocks(Topic t) {
    final rt = _rt;
    final body = 15.5 * fontScale;
    // Prose written one sentence per line is set as one flowing paragraph:
    // justification then evens both edges without stretching short lines.
    final raw = chapterBlocks((t.body ?? '').trim());
    final blocks = <ChapterBlock>[];
    for (final b in raw) {
      final isProse = !b.heading &&
          !b.bullet &&
          b.number == null &&
          !b.note &&
          b.table == null;
      if (isProse &&
          blocks.isNotEmpty &&
          !blocks.last.heading &&
          !blocks.last.bullet &&
          blocks.last.number == null &&
          !blocks.last.note &&
          blocks.last.table == null) {
        final last = blocks.removeLast();
        blocks.add(ChapterBlock('${last.text} ${b.text}',
            align: last.align != 0 ? last.align : b.align));
      } else {
        blocks.add(b);
      }
    }
    final items = <Widget>[
      for (final m in images)
        _figure(m),
      for (final table in tables) _table(table),
    ];
    final out = <Widget>[];
    final gaps = blocks.isEmpty ? 1 : blocks.length + 1;
    var itemIndex = 0;
    var sawHeading = false;
    var quoteDone = false;
    for (var i = 0; i < blocks.length; i++) {
      final block = blocks[i];
      if (block.table != null) {
        final rows = block.table!;
        final cols = rows.map((r) => r.length).reduce((a, b) => a > b ? a : b);
        out.add(Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
              border: Border.all(color: T.border),
              borderRadius: BorderRadius.circular(10)),
          child: Table(
            border: TableBorder.symmetric(
                inside: BorderSide(color: T.borderSoft)),
            defaultColumnWidth: const FlexColumnWidth(),
            children: [
              for (var r = 0; r < rows.length; r++)
                TableRow(
                  decoration: BoxDecoration(
                      color: r == 0 ? T.indigoSoft.withValues(alpha: 0.35) : null),
                  children: [
                    for (var c = 0; c < cols; c++)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 7),
                        child: Text(c < rows[r].length ? rows[r][c] : '',
                            style: TextStyle(
                                fontFamily: 'Georgia',
                                fontSize: 12.5,
                                height: 1.35,
                                fontWeight:
                                    r == 0 ? FontWeight.w700 : FontWeight.w400,
                                color: Color(_rt.ink))),
                      ),
                  ],
                ),
            ],
          ),
        ));
        continue;
      }
      if (block.note) {
        out.add(Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: BoxDecoration(
              color: night ? const Color(0xFF2A241C) : T.amberSoft,
              borderRadius: BorderRadius.circular(12),
              border: Border(
                  left: BorderSide(color: T.indigo, width: 3))),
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
        ));
        continue;
      }
      if (block.heading) {
        sawHeading = true;
        out.add(SelectableText.rich(
          textAlign: _alignOf(block),
          TextSpan(children: [
            for (final r in inlineRuns(_isSectionLabel(block)
                ? block.text.toUpperCase()
                : block.text))
              _span(r),
          ]),
          style: TextStyle(
              fontFamily: 'Georgia',
              fontSize: (block.level == 2 ? 16.5 : 19) * fontScale,
              height: 1.4,
              letterSpacing: _isSectionLabel(block) ? 1.6 : 0,
              fontWeight: _isSectionLabel(block)
                  ? FontWeight.w700
                  : (block.level == 2 ? FontWeight.w600 : FontWeight.w700),
              color: night ? const Color(0xFFD9A46B) : T.indigo),
        ));
        out.add(const SizedBox(height: 10));
      } else if (block.bullet || block.number != null) {
        out.add(Row(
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
                          : Color(rt.ink))),
            ),
            Expanded(
              child: SelectableText.rich(
                contextMenuBuilder: _selectionMenu,
                TextSpan(
                    children: [for (final r in inlineRuns(block.text)) _span(r)]),
                style: TextStyle(
                    fontFamily: 'Georgia',
                    fontSize: body,
                    height: 1.7,
                    color: Color(rt.ink)),
              ),
            ),
          ],
        ));
        out.add(const SizedBox(height: 8));
      } else {
        // The paragraph wraps freely, the way a book sets it: no forced break
        // after every sentence. Every paragraph is justified on both edges, as
        // asked, short lead-in lines included.
        // The opening sentence of the first paragraph after the first heading
        // is set as a pull-quote, and the paragraph carries on after it, so the
        // same words are never printed twice.
        var paraText = block.text;
        if (sawHeading && !quoteDone) {
          quoteDone = true;
          final plain = plainText(block.text).trim();
          final cut = plain.indexOf('. ');
          if (cut >= 40 && cut <= 160) {
            out.add(_pullQuote(plain.substring(0, cut + 1)));
            final after = plain.substring(cut + 1).trim();
            if (after.isEmpty) continue;
            paraText = after;
          } else if (plain.isNotEmpty && plain.length <= 110) {
            out.add(_pullQuote(plain));
            continue;
          }
        }
        final spans = <TextSpan>[];
        for (final r in inlineRuns(paraText)) {
          spans.add(_span(r));
        }
        final justify = block.align == 0;
        out.add(SelectableText.rich(
          contextMenuBuilder: _selectionMenu,
          TextSpan(children: spans),
          textAlign: block.align != 0
              ? _alignOf(block)
              : (justify ? TextAlign.justify : TextAlign.left),
          style: TextStyle(
              fontFamily: 'Georgia',
              fontSize: body,
              height: 1.85,
              color: Color(rt.ink)),
        ));
        out.add(const SizedBox(height: 10));
      }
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
    if (blocks.isEmpty && items.isEmpty) {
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

  bool _isSectionLabel(ChapterBlock b) {
    final text = plainText(b.text);
    if (!b.heading || text.isEmpty || text.length > 34) return false;
    return !RegExp(r'^\d').hasMatch(text);
  }

  /// The top bar of the reader: back, the book name over the chapter position,
  /// and the bookmark and search at the end.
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
                    style: TextStyle(
                        fontSize: 10.5,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w600,
                        color: T.muted)),
              ],
            ),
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
                  if (book != null) AppState.I.openBook(book!.id);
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
              Text('$percent% of the book',
                  style: TextStyle(fontSize: 10.5, color: T.muted)),
              const Spacer(),
              Text(
                  'Chapter ${index < 0 ? 1 : index + 1} of ${chapters.length} · page $page',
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
