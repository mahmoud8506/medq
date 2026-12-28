import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../last_read.dart';
import '../models.dart';
import '../theme.dart';

/// Three mock-ups of the chapter reader, drawn from a real chapter's text, so
/// one layout can be picked by looking at it. They are drawings in the app's
/// own colours and type, not the shipped reader.
class ReaderMockPage extends StatefulWidget {
  final int variant; // 1, 2, 3

  const ReaderMockPage({super.key, required this.variant});

  @override
  State<ReaderMockPage> createState() => _ReaderMockPageState();
}

class _ReaderMockPageState extends State<ReaderMockPage> {
  bool loading = true;
  Module? book;
  Topic? chapter;
  int index = 0;
  int total = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final mods = await Dao.modules_();
    final mod = mods.firstOrNull;
    var list = <Topic>[];
    if (mod != null) list = await Dao.topics(mod.id);
    final here = mod == null ? null : await LastRead.get(mod.id);
    var i = list.indexWhere((t) => t.id == here);
    if (i < 0) i = 0;
    if (!mounted) return;
    setState(() {
      book = mod;
      chapter = list.isEmpty ? null : list[i];
      index = i;
      total = list.length;
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return Scaffold(
          backgroundColor: T.canvas,
          body: const Center(child: CircularProgressIndicator()));
    }
    final sections = splitSections(chapter?.body ?? '');
    return Scaffold(
      backgroundColor: T.canvas,
      body: SafeArea(
        bottom: false,
        child: switch (widget.variant) {
          2 => _SheetOutline(
              title: chapter?.name ?? '',
              book: book?.name ?? '',
              number: index + 1,
              of: total,
              sections: sections),
          3 => _TopOutline(
              title: chapter?.name ?? '',
              book: book?.name ?? '',
              number: index + 1,
              of: total,
              sections: sections),
          _ => _Accordion(
              title: chapter?.name ?? '',
              book: book?.name ?? '',
              number: index + 1,
              of: total,
              sections: sections),
        },
      ),
    );
  }
}

// ---------------------------------------------------------------- content

class Blk {
  final String kind; // head, para, item, table
  final String text;
  final List<List<String>>? rows;
  const Blk(this.kind, this.text, {this.rows});
}

class Section {
  final String title;
  final List<Blk> blocks;
  const Section(this.title, this.blocks);
}

/// A section's own number from the source ("8.3"), or null when the source
/// never numbered it. Nothing is auto-numbered, so the outline can never show
/// two different sections with the same number.
String? ownNumber(String title) {
  final m = RegExp(r'^\s*(\d+(?:\.\d+)*)\.?\s').firstMatch(title);
  return m?.group(1);
}

/// The label a heading and an outline row share: the title exactly as the
/// source wrote it, own number included.
String sectionLabel(int i, String title) => title.trim();

/// The title without its leading number, for rows that show the number in
/// their own column, so a number is never printed twice.
String titleWithoutNumber(String title) =>
    title.replaceFirst(RegExp(r'^\s*\d+(?:\.\d+)*\.?\s+'), '').trim();

String _clean(String line) => line
    .replaceAll(RegExp(r'\*\*|__|==|\^[cr]'), '')
    .replaceAll(RegExp(r'\[/?[a-zA-Z]+\]'), '')
    .trim();

List<Section> splitSections(String body) {
  final sections = <Section>[];
  var title = '';
  var blocks = <Blk>[];
  final lines = body.split('\n');

  void flush() {
    if (title.isEmpty && blocks.isEmpty) return;
    sections.add(Section(title, List.of(blocks)));
    blocks = <Blk>[];
  }

  for (var i = 0; i < lines.length; i++) {
    final raw = lines[i].trim();
    if (raw.isEmpty) continue;
    if (raw.startsWith('|')) {
      final rows = <List<String>>[];
      while (i < lines.length && lines[i].trim().startsWith('|')) {
        final cells = lines[i]
            .trim()
            .split('|')
            .map((c) => c.trim())
            .toList();
        if (cells.isNotEmpty && cells.first.isEmpty) cells.removeAt(0);
        if (cells.isNotEmpty && cells.last.isEmpty) cells.removeLast();
        final rule = cells.every((c) => RegExp(r'^:?-{2,}:?$').hasMatch(c));
        if (!rule && cells.any((c) => c.isNotEmpty)) rows.add(cells);
        i++;
      }
      i--;
      blocks.add(Blk('table', '', rows: rows));
      continue;
    }
    final line = _clean(raw);
    if (line.startsWith('## ') || line.startsWith('# ')) {
      flush();
      title = line.replaceFirst(RegExp(r'^#+\s*'), '');
      continue;
    }
    if (RegExp(r'^\d+[.)]\s').hasMatch(line)) {
      blocks.add(Blk('item', line));
    } else {
      blocks.add(Blk('para', line));
    }
  }
  flush();
  final kept =
      sections.where((s) => s.title.isNotEmpty || s.blocks.isNotEmpty).toList();
  // Text before the first heading still belongs to the chapter: it opens it.
  if (kept.isNotEmpty && kept.first.title.isEmpty) {
    kept[0] = Section('Opening', kept.first.blocks);
  }
  return kept;
}

// ---------------------------------------------------------------- shared bits

const _bodyStyle = TextStyle(
    fontFamily: 'Georgia', fontSize: 14.5, height: 1.8, color: Color(0xFF2A241C));

Widget mockParagraph(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Text(text, textAlign: TextAlign.justify, style: _bodyStyle),
    );

Widget mockItem(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Text(text, textAlign: TextAlign.justify, style: _bodyStyle),
    );

/// A table that keeps its columns readable: each column is as wide as its
/// longest word, and a table wider than the page scrolls sideways.
Widget mockTable(List<List<String>> rows) {
  final cols = rows.map((r) => r.length).reduce((a, b) => a > b ? a : b);
  final widths = <double>[];
  for (var c = 0; c < cols; c++) {
    var longest = 3;
    for (final r in rows) {
      if (c >= r.length) continue;
      for (final w in r[c].split(RegExp(r'\s+'))) {
        if (w.length > longest) longest = w.length;
      }
    }
    widths.add((longest * 6.6 + 18).clamp(74.0, 150.0));
  }
  final totalWidth = widths.reduce((a, b) => a + b);
  return Container(
    margin: const EdgeInsets.only(bottom: 14),
    decoration: BoxDecoration(
        border: Border.all(color: T.border),
        borderRadius: BorderRadius.circular(10)),
    clipBehavior: Clip.antiAlias,
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: totalWidth,
        child: Table(
          border:
              TableBorder.symmetric(inside: BorderSide(color: T.borderSoft)),
          columnWidths: {
            for (var c = 0; c < cols; c++) c: FixedColumnWidth(widths[c]),
          },
          children: [
            for (var r = 0; r < rows.length; r++)
              TableRow(
                decoration: BoxDecoration(
                    color: r == 0
                        ? T.indigoSoft.withValues(alpha: .35)
                        : null),
                children: [
                  for (var c = 0; c < cols; c++)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 6),
                      child: Text(c < rows[r].length ? rows[r][c] : '',
                          style: TextStyle(
                              fontFamily: 'Georgia',
                              fontSize: 11.5,
                              height: 1.35,
                              fontWeight: r == 0
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              color: const Color(0xFF2A241C))),
                    ),
                ],
              ),
          ],
        ),
      ),
    ),
  );
}

Widget mockBlocks(List<Blk> blocks) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final b in blocks)
          if (b.kind == 'table')
            mockTable(b.rows!)
          else if (b.kind == 'item')
            mockItem(b.text)
          else
            mockParagraph(b.text),
      ],
    );

Widget mockHeader(String book, String title, int number, int of) => Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.arrow_back, size: 19, color: T.ink),
            const SizedBox(width: 10),
            Flexible(
              child: Text(book.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 10,
                      letterSpacing: 1.3,
                      fontWeight: FontWeight.w700,
                      color: T.muted)),
            ),
          ]),
          const SizedBox(height: 12),
          Text(title,
              style: TextStyle(
                  fontFamily: 'Georgia',
                  fontSize: 25,
                  height: 1.15,
                  color: T.ink)),
          const SizedBox(height: 4),
          Text('Chapter $number of $of',
              style: TextStyle(fontSize: 11.5, color: T.muted)),
          const SizedBox(height: 10),
          Container(height: 2, width: 40, color: T.indigo),
        ],
      ),
    );

/// The bar that follows the reader: the section actually on screen, and how
/// many sections the chapter has.
Widget mockSectionBar(List<Section> sections, int current) {
  if (sections.isEmpty) return const SizedBox.shrink();
  final at = current.clamp(0, sections.length - 1);
  return Container(
    padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
    decoration: BoxDecoration(
        color: T.card, border: Border(top: BorderSide(color: T.border))),
    child: Row(children: [
      const Icon(Icons.chevron_left, size: 20, color: Color(0xFF8C5A2B)),
      Expanded(
        child: Text(
            '${at + 1} of ${sections.length} · ${sectionLabel(at, sections[at].title)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: T.muted)),
      ),
      const Icon(Icons.chevron_right, size: 20, color: Color(0xFF8C5A2B)),
    ]),
  );
}

/// The block that closes every chapter: what the chapter holds, and the button
/// that adds a question to it, in the same copper as the rest of the actions.
Widget mockFooter() => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(height: 1, color: T.border),
          const SizedBox(height: 12),
          Row(children: [
            Text('QUESTIONS ON THIS CHAPTER',
                style: TextStyle(
                    fontSize: 10,
                    letterSpacing: 1.4,
                    fontWeight: FontWeight.w700,
                    color: T.indigo)),
            const Spacer(),
            Text('0', style: TextStyle(fontSize: 11, color: T.muted)),
          ]),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
            decoration: BoxDecoration(
                color: T.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: T.border)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('No questions on this chapter yet.',
                    style: TextStyle(
                        fontFamily: 'Georgia',
                        fontSize: 13.5,
                        height: 1.5,
                        color: T.ink)),
                const SizedBox(height: 12),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                      color: T.indigo, borderRadius: BorderRadius.circular(9)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add_rounded, size: 16, color: T.canvas),
                      const SizedBox(width: 6),
                      Text('Add a question',
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: T.canvas)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

Widget mockReaderBar() => Container(
      padding: const EdgeInsets.fromLTRB(6, 7, 6, 6),
      decoration: BoxDecoration(
          color: T.card, border: Border(top: BorderSide(color: T.border))),
      child: Row(children: [
        for (final item in const [
          [Icons.list_rounded, 'Contents'],
          [Icons.bookmark_border_rounded, 'Bookmark'],
          [Icons.text_fields_rounded, 'Text size'],
          [Icons.nightlight_round, 'Night'],
        ])
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(item[0] as IconData, size: 18, color: T.muted),
              const SizedBox(height: 2),
              Text(item[1] as String,
                  style: TextStyle(fontSize: 9.5, color: T.muted)),
            ]),
          ),
      ]),
    );

// ---------------------------------------------------------------- body list

/// Where each section heading starts in the scroll, measured once and kept, so
/// the bar names the section the reader is actually in.
class SectionTracker {
  final Map<int, double> starts = {};

  void measure(List<GlobalKey> keys, double pixels, double viewportTop) {
    for (var i = 0; i < keys.length; i++) {
      final ctx = keys[i].currentContext;
      if (ctx == null) continue;
      final b = ctx.findRenderObject();
      if (b is! RenderBox) continue;
      starts[i] = pixels + (b.localToGlobal(Offset.zero).dy - viewportTop);
    }
  }

  int current(double pixels) {
    var cur = 0;
    for (final e in starts.entries) {
      if (e.value <= pixels + 24 && e.key > cur) cur = e.key;
    }
    return cur;
  }
}

/// A section heading that folds its own paragraphs. It always shows its
/// chevron, and a folded one says how much is folded, so it never reads as a
/// heading whose body went missing.
Widget mockHeading(int i, Section s, {required bool folded, required bool active, required VoidCallback onTap}) {
  final n = s.blocks.length;
  return InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(sectionLabel(i, s.title),
                    style: TextStyle(
                        fontFamily: 'Georgia',
                        fontSize: 16,
                        height: 1.35,
                        fontWeight: FontWeight.w700,
                        color: active ? T.indigo : T.ink)),
              ),
              const SizedBox(width: 8),
              Icon(
                  folded
                      ? Icons.keyboard_arrow_right_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 21,
                  color: folded ? T.indigo : T.muted),
            ],
          ),
          if (folded)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('$n paragraph${n == 1 ? '' : 's'} folded · tap to open',
                  style: TextStyle(fontSize: 10.5, color: T.faint)),
            ),
        ],
      ),
    ),
  );
}

class _BodyList extends StatelessWidget {
  final List<Section> sections;
  final List<GlobalKey> keys;
  final GlobalKey listKey;
  final ScrollController controller;
  final Set<int> folded;
  final int current;
  final ValueChanged<int> onToggle;
  final ValueChanged<int> onCurrent;
  const _BodyList(
      {required this.sections,
      required this.keys,
      required this.listKey,
      required this.controller,
      required this.folded,
      required this.current,
      required this.onToggle,
      required this.onCurrent});

  @override
  Widget build(BuildContext context) {
    return ListView(
        key: listKey,
        controller: controller,
        padding: const EdgeInsets.fromLTRB(18, 2, 18, 16),
        children: [
          for (var i = 0; i < sections.length; i++) ...[
            KeyedSubtree(
              key: keys[i],
              child: mockHeading(i, sections[i],
                  folded: folded.contains(i),
                  active: i == current,
                  onTap: () => onToggle(i)),
            ),
            if (!folded.contains(i)) mockBlocks(sections[i].blocks),
            Container(height: 1, color: T.borderSoft),
          ],
          mockFooter(),
        ],
      );
  }
}

// ---------------------------------------------------------------- 1. accordion

/// Each section heading in the body folds its own paragraphs.
class _Accordion extends StatefulWidget {
  final String title, book;
  final int number, of;
  final List<Section> sections;
  const _Accordion(
      {required this.title,
      required this.book,
      required this.number,
      required this.of,
      required this.sections});
  @override
  State<_Accordion> createState() => _AccordionState();
}

class _AccordionState extends State<_Accordion> {
  final listKey = GlobalKey();
  final keys = <GlobalKey>[];
  final folded = <int>{1};
  final scroll = ScrollController();
  int current = 0;

  @override
  void initState() {
    super.initState();
    scroll.addListener(_sync);
    // Measure the headings that are on screen at the top, before the reader
    // scrolls past them, so the bar knows where the chapter began.
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  final tracker = SectionTracker();

  void _sync() {
    if (!scroll.hasClients) return;
    final pixels = scroll.position.pixels;
    final viewport =
        scroll.position.context.storageContext.findRenderObject();
    final top =
        viewport is RenderBox ? viewport.localToGlobal(Offset.zero).dy : 0.0;
    tracker.measure(keys, pixels, top);
    final c = tracker.current(pixels);
    if (c != current && mounted) setState(() => current = c);
  }

  @override
  Widget build(BuildContext context) {
    while (keys.length < widget.sections.length) {
      keys.add(GlobalKey());
    }
    return Column(children: [
      mockHeader(widget.book, widget.title, widget.number, widget.of),
      Expanded(
        child: _BodyList(
          sections: widget.sections,
          keys: keys,
          listKey: listKey,
          controller: scroll,
          folded: folded,
          current: current,
          onToggle: (i) => setState(() {
            if (!folded.remove(i)) folded.add(i);
          }),
          onCurrent: (i) => setState(() => current = i),
        ),
      ),
      mockSectionBar(widget.sections, current),
      mockReaderBar(),
    ]);
  }
}

// ---------------------------------------------------------------- 2. sheet

/// A section sheet that slides over the page; tapping a row jumps to it.
class _SheetOutline extends StatefulWidget {
  final String title, book;
  final int number, of;
  final List<Section> sections;
  const _SheetOutline(
      {required this.title,
      required this.book,
      required this.number,
      required this.of,
      required this.sections});
  @override
  State<_SheetOutline> createState() => _SheetOutlineState();
}

class _SheetOutlineState extends State<_SheetOutline> {
  final listKey = GlobalKey();
  final keys = <GlobalKey>[];
  final folded = <int>{};
  final scroll = ScrollController();
  int current = 0;
  bool open = true;

  @override
  void initState() {
    super.initState();
    scroll.addListener(_sync);
    // Measure the headings that are on screen at the top, before the reader
    // scrolls past them, so the bar knows where the chapter began.
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  final tracker = SectionTracker();

  void _sync() {
    if (!scroll.hasClients) return;
    final pixels = scroll.position.pixels;
    final viewport =
        scroll.position.context.storageContext.findRenderObject();
    final top =
        viewport is RenderBox ? viewport.localToGlobal(Offset.zero).dy : 0.0;
    tracker.measure(keys, pixels, top);
    final c = tracker.current(pixels);
    if (c != current && mounted) setState(() => current = c);
  }

  void _jump(int i) {
    setState(() {
      folded.remove(i);
      current = i;
      open = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = keys[i].currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(ctx,
          duration: const Duration(milliseconds: 250), alignment: 0.02);
    });
  }

  @override
  Widget build(BuildContext context) {
    while (keys.length < widget.sections.length) {
      keys.add(GlobalKey());
    }
    final sections = widget.sections;
    return Stack(children: [
      Column(children: [
        mockHeader(widget.book, widget.title, widget.number, widget.of),
        Expanded(
          child: _BodyList(
            sections: sections,
            keys: keys,
            listKey: listKey,
            controller: scroll,
            folded: folded,
            current: current,
            onToggle: (i) => setState(() {
              if (!folded.remove(i)) folded.add(i);
            }),
            onCurrent: (i) => setState(() => current = i),
          ),
        ),
        mockSectionBar(sections, current),
        mockReaderBar(),
      ]),
      if (open)
        Positioned.fill(
          child: GestureDetector(
            onTap: () => setState(() => open = false),
            child: Container(color: const Color(0x33000000)),
          ),
        ),
      // the sheet
      if (open)
        Positioned(
          left: 0,
          right: 0,
          top: 336,
          bottom: 0,
          child: Container(
            decoration: BoxDecoration(
                color: T.card,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(20)),
                boxShadow: const [
                  BoxShadow(color: Color(0x33000000), blurRadius: 22)
                ]),
            child: Column(children: [
              const SizedBox(height: 8),
              Container(
                  width: 34,
                  height: 4,
                  decoration: BoxDecoration(
                      color: T.border,
                      borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  Text('SECTIONS · ${sections.length}',
                      style: TextStyle(
                          fontSize: 10,
                          letterSpacing: 1.6,
                          fontWeight: FontWeight.w700,
                          color: T.muted)),
                  const Spacer(),
                  Icon(Icons.close, size: 16, color: T.muted),
                ]),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    for (var i = 0; i < sections.length; i++)
                      InkWell(
                        onTap: () => _jump(i),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          decoration: BoxDecoration(
                              border: Border(
                                  bottom: BorderSide(color: T.borderSoft))),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 26,
                                child: Text(ownNumber(sections[i].title) ?? '•',
                                    style: TextStyle(
                                        fontFamily: 'Georgia',
                                        fontSize: 12.5,
                                        color: i == current
                                            ? T.indigo
                                            : T.faint)),
                              ),
                              Expanded(
                                child: Text(
                                    titleWithoutNumber(sections[i].title),
                                    style: TextStyle(
                                        fontFamily: 'Georgia',
                                        fontSize: 14.5,
                                        height: 1.35,
                                        fontWeight: i == current
                                            ? FontWeight.w700
                                            : FontWeight.w400,
                                        color: i == current
                                            ? T.indigo
                                            : T.ink)),
                              ),
                              if (i == current)
                                Icon(Icons.arrow_forward,
                                    size: 14, color: T.indigo),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ]),
          ),
        ),
    ]);
  }
}

// ---------------------------------------------------------------- 3. top list

/// A collapsible section list pinned at the top of the chapter, body below.
class _TopOutline extends StatefulWidget {
  final String title, book;
  final int number, of;
  final List<Section> sections;
  const _TopOutline(
      {required this.title,
      required this.book,
      required this.number,
      required this.of,
      required this.sections});
  @override
  State<_TopOutline> createState() => _TopOutlineState();
}

class _TopOutlineState extends State<_TopOutline> {
  final listKey = GlobalKey();
  final keys = <GlobalKey>[];
  final folded = <int>{};
  final scroll = ScrollController();
  int current = 0;
  bool open = true;

  @override
  void initState() {
    super.initState();
    scroll.addListener(_sync);
    // Measure the headings that are on screen at the top, before the reader
    // scrolls past them, so the bar knows where the chapter began.
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  final tracker = SectionTracker();

  void _sync() {
    if (!scroll.hasClients) return;
    final pixels = scroll.position.pixels;
    final viewport =
        scroll.position.context.storageContext.findRenderObject();
    final top =
        viewport is RenderBox ? viewport.localToGlobal(Offset.zero).dy : 0.0;
    tracker.measure(keys, pixels, top);
    final c = tracker.current(pixels);
    if (c != current && mounted) setState(() => current = c);
  }

  void _jump(int i) {
    setState(() {
      folded.remove(i);
      current = i;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = keys[i].currentContext;
      if (ctx == null) return;
      Scrollable.ensureVisible(ctx,
          duration: const Duration(milliseconds: 250), alignment: 0.02);
    });
  }

  @override
  Widget build(BuildContext context) {
    while (keys.length < widget.sections.length) {
      keys.add(GlobalKey());
    }
    final sections = widget.sections;
    return Column(children: [
      mockHeader(widget.book, widget.title, widget.number, widget.of),
      Container(
        margin: const EdgeInsets.fromLTRB(18, 2, 18, 8),
        decoration: BoxDecoration(
            color: T.card,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: T.border)),
        child: Column(children: [
          InkWell(
            onTap: () => setState(() => open = !open),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
              child: Row(children: [
                Text('SECTIONS · ${sections.length}',
                    style: TextStyle(
                        fontSize: 10,
                        letterSpacing: 1.4,
                        fontWeight: FontWeight.w700,
                        color: T.indigo)),
                const Spacer(),
                Text(open ? 'Hide' : 'Show',
                    style: TextStyle(fontSize: 11, color: T.muted)),
                Icon(
                    open
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    size: 18,
                    color: T.muted),
              ]),
            ),
          ),
          if (open)
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 150),
              child: ListView(
                padding: const EdgeInsets.only(bottom: 6),
                children: [
                  for (var i = 0; i < sections.length; i++)
                    InkWell(
                      onTap: () => _jump(i),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 22,
                              child: Text(ownNumber(sections[i].title) ?? '•',
                                  style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color:
                                          i == current ? T.indigo : T.faint)),
                            ),
                            Expanded(
                              child: Text(
                                  titleWithoutNumber(sections[i].title),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: i == current
                                          ? FontWeight.w700
                                          : FontWeight.w400,
                                      color: T.ink)),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ]),
      ),
      Expanded(
        child: _BodyList(
          sections: sections,
          keys: keys,
          listKey: listKey,
          controller: scroll,
          folded: folded,
          current: current,
          onToggle: (i) => setState(() {
            if (!folded.remove(i)) folded.add(i);
          }),
          onCurrent: (i) => setState(() => current = i),
        ),
      ),
      mockSectionBar(sections, current),
      mockReaderBar(),
    ]);
  }
}
