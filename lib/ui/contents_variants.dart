import 'package:flutter/material.dart';

import '../book_layout.dart';
import '../db/dao.dart';
import '../last_read.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';

String _c(int n, String word) => n == 1 ? '1 $word' : '$n ${word}s';

/// Three alternative layouts for a book's contents page, kept side by side so
/// one can be chosen by looking at the real thing instead of a drawing. Every
/// number on them comes from the book itself: chapter names, page counts, the
/// reading time and the chapter the reader stopped at.
class ContentsShowcasePage extends StatefulWidget {
  final int variant;

  const ContentsShowcasePage({super.key, required this.variant});

  @override
  State<ContentsShowcasePage> createState() => _ContentsShowcasePageState();
}

class _ContentsShowcasePageState extends State<ContentsShowcasePage> {
  bool loading = true;
  Module? book;
  List<Topic> chapters = const [];
  int? current;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final mods = await Dao.modules_();
    final mod = mods.firstOrNull;
    final list = mod == null ? <Topic>[] : await Dao.topics(mod.id);
    final here = mod == null ? null : await LastRead.get(mod.id);
    if (!mounted) return;
    setState(() {
      book = mod;
      chapters = list;
      current = here;
      loading = false;
    });
  }

  void _open(int id) => AppState.I.openTopic(id);

  @override
  Widget build(BuildContext context) {
    final pages = bookPagination(chapters);
    final curIdx = chapters.indexWhere((t) => t.id == current);
    return Scaffold(
      backgroundColor: T.canvas,
      body: SafeArea(
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _head(pages),
                  Expanded(
                    child: switch (widget.variant) {
                      2 => _Grid(
                          chapters: chapters,
                          pages: pages,
                          curIdx: curIdx,
                          onTap: _open),
                      3 => _Timeline(
                          chapters: chapters,
                          pages: pages,
                          curIdx: curIdx,
                          onTap: _open),
                      _ => _List(
                          chapters: chapters,
                          pages: pages,
                          curIdx: curIdx,
                          onTap: _open),
                    },
                  ),
                ],
              ),
      ),
    );
  }

  Widget _head(BookPages pages) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.arrow_back, size: 20, color: T.ink),
          const SizedBox(height: 16),
          Text(
              '${(book?.name ?? '').toUpperCase()} · ${_c(chapters.length, 'chapter')} · ${_c(pages.total, 'page')}',
              style: TextStyle(
                  fontSize: 10.5,
                  letterSpacing: 1.4,
                  fontWeight: FontWeight.w700,
                  color: T.muted)),
          const SizedBox(height: 6),
          Text('Contents',
              style: TextStyle(
                  fontFamily: 'Georgia',
                  fontSize: 30,
                  height: 1.1,
                  color: T.ink)),
          const SizedBox(height: 10),
          Container(width: 44, height: 2, color: T.indigo),
        ],
      ),
    );
  }
}

String _meta(Topic t, BookPages pages, int i) {
  final words = (t.body ?? '').trim().split(RegExp(r'\s+')).length;
  final minutes = words == 0 ? 0 : (words / 200).ceil();
  return [
    _c(pages.pages[i], 'page'),
    if (minutes > 0) '$minutes min read',
  ].join(' · ');
}

/// How much of the book is behind you when this chapter is finished.
double _done(BookPages pages, int i) {
  if (pages.total <= 0) return 0;
  final last = pages.pageOf(i) + pages.pages[i] - 1;
  return (last / pages.total).clamp(0.0, 1.0);
}

Widget _bar(double v, {Color? color, double height = 2.5}) => ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: SizedBox(
        height: height,
        child: Stack(children: [
          Container(color: T.borderSoft),
          FractionallySizedBox(
            widthFactor: v.clamp(0.02, 1.0),
            child: Container(color: color ?? T.indigo),
          ),
        ]),
      ),
    );

/// 1. A clean list: copper number, title, the page count and reading time, and
/// a thin bar showing how much of the book is read by the end of the chapter.
class _List extends StatelessWidget {
  final List<Topic> chapters;
  final BookPages pages;
  final int curIdx;
  final void Function(int) onTap;

  const _List(
      {required this.chapters,
      required this.pages,
      required this.curIdx,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
      itemCount: chapters.length,
      itemBuilder: (c, i) {
        final t = chapters[i];
        final now = i == curIdx;
        return InkWell(
          onTap: () => onTap(t.id),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 30,
                      child: Text('${i + 1}',
                          style: TextStyle(
                              fontFamily: 'Georgia',
                              fontSize: 17,
                              height: 1.35,
                              color: now ? T.indigo : T.indigo.withValues(alpha: .55))),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontFamily: 'Georgia',
                                  fontSize: 16,
                                  height: 1.3,
                                  fontWeight:
                                      now ? FontWeight.w700 : FontWeight.w400,
                                  color: T.ink)),
                          const SizedBox(height: 4),
                          Text(_meta(t, pages, i),
                              style: TextStyle(
                                  fontSize: 11.5,
                                  height: 1.4,
                                  color: T.muted)),
                        ],
                      ),
                    ),
                    if (now)
                      Padding(
                        padding: const EdgeInsets.only(left: 8, top: 2),
                        child: Icon(Icons.bookmark_rounded,
                            size: 16, color: T.indigo),
                      ),
                  ],
                ),
                const SizedBox(height: 9),
                Padding(
                  padding: const EdgeInsets.only(left: 30, right: 2),
                  child: _bar(_done(pages, i),
                      color: now ? T.indigo : T.indigo.withValues(alpha: .35)),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 2. A card grid, two to a row: number, title, a copper rule, page count. The
/// chapter you are on is a filled copper card.
class _Grid extends StatelessWidget {
  final List<Topic> chapters;
  final BookPages pages;
  final int curIdx;
  final void Function(int) onTap;

  const _Grid(
      {required this.chapters,
      required this.pages,
      required this.curIdx,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.32),
      itemCount: chapters.length,
      itemBuilder: (c, i) {
        final t = chapters[i];
        final now = i == curIdx;
        return InkWell(
          onTap: () => onTap(t.id),
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            decoration: BoxDecoration(
                color: now ? T.indigo : T.card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: now ? T.indigo : T.border)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${i + 1}'.padLeft(2, '0'),
                    style: TextStyle(
                        fontFamily: 'Georgia',
                        fontSize: 22,
                        height: 1.1,
                        color: now
                            ? T.canvas.withValues(alpha: .85)
                            : T.indigo)),
                const SizedBox(height: 8),
                Expanded(
                  child: Text(t.name,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontFamily: 'Georgia',
                          fontSize: 14.5,
                          height: 1.3,
                          fontWeight: now ? FontWeight.w700 : FontWeight.w400,
                          color: now ? T.canvas : T.ink)),
                ),
                const SizedBox(height: 8),
                Container(
                    width: 26,
                    height: 2,
                    color: now
                        ? T.canvas.withValues(alpha: .6)
                        : T.indigo.withValues(alpha: .5)),
                const SizedBox(height: 8),
                Text(_c(pages.pages[i], 'page'),
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: now
                            ? T.canvas.withValues(alpha: .85)
                            : T.muted)),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 3. A numbered timeline: big copper numbers down the left, titles beside
/// them, and the chapter you are on opened up with its first line and a way
/// back into it.
class _Timeline extends StatelessWidget {
  final List<Topic> chapters;
  final BookPages pages;
  final int curIdx;
  final void Function(int) onTap;

  const _Timeline(
      {required this.chapters,
      required this.pages,
      required this.curIdx,
      required this.onTap});

  String _firstLine(Topic t) {
    for (final line in (t.body ?? '').split('\n')) {
      final s = line.replaceAll(RegExp(r'^[#>\-*\s]+'), '').trim();
      if (s.isNotEmpty) {
        return s.length > 120 ? '${s.substring(0, 118)}…' : s;
      }
    }
    return 'No text yet.';
  }

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
      itemCount: chapters.length,
      itemBuilder: (c, i) {
        final t = chapters[i];
        final now = i == curIdx;
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 46,
                child: Column(
                  children: [
                    Text('${i + 1}'.padLeft(2, '0'),
                        style: TextStyle(
                            fontFamily: 'Georgia',
                            fontSize: now ? 26 : 21,
                            height: 1.1,
                            color: now
                                ? T.indigo
                                : T.indigo.withValues(alpha: .45))),
                    const SizedBox(height: 4),
                    Expanded(
                      child: Container(
                          width: 1.5,
                          color: i == chapters.length - 1
                              ? Colors.transparent
                              : T.border),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: InkWell(
                    onTap: () => onTap(t.id),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: EdgeInsets.all(now ? 12 : 0),
                      decoration: now
                          ? BoxDecoration(
                              color: T.card,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: T.border))
                          : null,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 2),
                          Text(t.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontFamily: 'Georgia',
                                  fontSize: 16,
                                  height: 1.3,
                                  fontWeight:
                                      now ? FontWeight.w700 : FontWeight.w400,
                                  color: T.ink)),
                          const SizedBox(height: 4),
                          Text(_meta(t, pages, i),
                              style: TextStyle(
                                  fontSize: 11.5, height: 1.4, color: T.muted)),
                          if (now) ...[
                            const SizedBox(height: 8),
                            Text(_firstLine(t),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 12.5,
                                    height: 1.5,
                                    fontStyle: FontStyle.italic,
                                    color: T.muted)),
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 9),
                              decoration: BoxDecoration(
                                  color: T.indigo,
                                  borderRadius: BorderRadius.circular(9)),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text('Continue',
                                      style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: T.canvas)),
                                  const SizedBox(width: 6),
                                  Icon(Icons.arrow_forward,
                                      size: 14, color: T.canvas),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
