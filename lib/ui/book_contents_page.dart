import 'package:flutter/material.dart';

import '../book_layout.dart';
import '../last_read.dart';
import '../bookmarks.dart';
import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'system.dart';
import 'widgets.dart';

/// The book's table of contents: every chapter with the page it starts on and
/// whether it is bookmarked. Choosing one closes this page and opens the
/// chapter in the book reader underneath.
class BookContentsPage extends StatefulWidget {
  final int moduleId;

  const BookContentsPage({super.key, required this.moduleId});

  @override
  State<BookContentsPage> createState() => _BookContentsPageState();
}

class _BookContentsPageState extends State<BookContentsPage> {
  bool loading = true;
  Module? book;
  List<Topic> chapters = const [];
  Set<int> marks = {};
  int? current;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final mods = await Dao.modules_();
    final mod = mods.where((m) => m.id == widget.moduleId).firstOrNull;
    final list = mod == null ? <Topic>[] : await Dao.topics(mod.id);
    final m = await Bookmarks.load();
    final here = await LastRead.get(widget.moduleId);
    if (!mounted) return;
    setState(() {
      book = mod;
      chapters = list;
      marks = m;
      current = here;
      loading = false;
    });
  }

  void _open(int topicId) {
    Navigator.of(context).pop();
    AppState.I.openTopic(topicId);
  }

  @override
  Widget build(BuildContext context) {
    final pages = bookPagination(chapters);
    return Scaffold(
      backgroundColor: T.canvas,
      appBar: AppBar(
        backgroundColor: T.canvas,
        surfaceTintColor: T.canvas,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: T.ink),
        title: Text('Contents',
            style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.w700, color: T.ink)),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                Text(
                  '${(book?.name ?? '').toUpperCase()} · ${count(chapters.length, 'chapter')} · ${count(pages.total, 'page')}',
                  style: TextStyle(
                      fontSize: 10.5,
                      letterSpacing: 1.3,
                      fontWeight: FontWeight.w700,
                      color: T.muted),
                ),
                const SizedBox(height: 10),
                GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.32,
                  children: [
                    for (var i = 0; i < chapters.length; i++)
                      _card(i, chapters[i], pages),
                  ],
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Add a chapter from the book page'),
                ),
              ],
            ),
    );
  }

  /// One chapter as a card: the number in copper, the title, a short copper
  /// rule and the page count. The chapter the reader stopped at is a filled
  /// copper card, so it is found at a glance.
  Widget _card(int i, Topic t, BookPages pages) {
    final isCurrent = current == t.id;
    final marked = marks.contains(t.id);
    return InkWell(
      onTap: () => _open(t.id),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: BoxDecoration(
            color: isCurrent ? T.indigo : T.card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: isCurrent ? T.indigo : T.border)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('${i + 1}'.padLeft(2, '0'),
                    style: TextStyle(
                        fontFamily: 'Georgia',
                        fontSize: 22,
                        height: 1.1,
                        color: isCurrent
                            ? T.canvas.withValues(alpha: .85)
                            : T.indigo)),
                const Spacer(),
                if (marked)
                  Icon(Icons.bookmark_rounded,
                      size: 14,
                      color: isCurrent ? T.canvas : T.indigo),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Text(t.name,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontFamily: 'Georgia',
                      fontSize: 14.5,
                      height: 1.3,
                      fontWeight:
                          isCurrent ? FontWeight.w700 : FontWeight.w400,
                      color: isCurrent ? T.canvas : T.ink)),
            ),
            const SizedBox(height: 8),
            Container(
                width: 26,
                height: 2,
                color: isCurrent
                    ? T.canvas.withValues(alpha: .6)
                    : T.indigo.withValues(alpha: .5)),
            const SizedBox(height: 8),
            Text(count(pages.pages[i], 'page'),
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isCurrent
                        ? T.canvas.withValues(alpha: .85)
                        : T.muted)),
          ],
        ),
      ),
    );
  }

  Widget _row(int i, Topic t, BookPages pages, bool last) {
    final marked = marks.contains(t.id);
    final isCurrent = current == t.id;
    final hasText = (t.body ?? '').trim().isNotEmpty;
    final state = <String>[
      hasText ? 'Read' : 'No text yet',
      if (t.questionCount > 0) count(t.questionCount, 'question'),
    ].join(' · ');
    return InkWell(
      onTap: () => _open(t.id),
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        decoration: BoxDecoration(
            border: Border(
                bottom: BorderSide(
                    color: last ? Colors.transparent : T.borderSoft))),
        child: Row(
          children: [
            // The current chapter carries a copper edge, the way a bookmark
            // ribbon marks the page you are on.
            Container(
              width: 3,
              height: 44,
              margin: const EdgeInsets.only(right: 12),
              decoration: BoxDecoration(
                  color: isCurrent ? T.indigo : Colors.transparent,
                  borderRadius: BorderRadius.circular(2)),
            ),
            SizedBox(
              width: 22,
              child: Text('${i + 1}',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isCurrent ? T.indigo : T.faint)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(t.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 15,
                            height: 1.25,
                            fontWeight:
                                isCurrent ? FontWeight.w700 : FontWeight.w600,
                            color: isCurrent ? T.indigo : T.ink)),
                    const SizedBox(height: 3),
                    Text(state,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: T.muted)),
                  ],
                ),
              ),
            ),
            if (marked)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Icon(Icons.bookmark_rounded, size: 15, color: T.indigo),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 16, 0),
              child: Text('${pages.pageOf(i)}',
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: T.muted)),
            ),
          ],
        ),
      ),
    );
  }
}
