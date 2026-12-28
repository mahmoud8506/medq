import 'package:flutter/material.dart';

import '../book_layout.dart';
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
    if (!mounted) return;
    setState(() {
      book = mod;
      chapters = list;
      marks = m;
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
                AppCard(
                  padding: const EdgeInsets.fromLTRB(6, 4, 6, 6),
                  child: Column(
                    children: [
                      for (var i = 0; i < chapters.length; i++)
                        _row(i, chapters[i], pages, i == chapters.length - 1),
                    ],
                  ),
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

  Widget _row(int i, Topic t, BookPages pages, bool last) {
    final marked = marks.contains(t.id);
    return InkWell(
      onTap: () => _open(t.id),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
        decoration: BoxDecoration(
            border: Border(
                bottom: BorderSide(
                    color: last ? Colors.transparent : T.borderSoft))),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              child: Text('${i + 1}',
                  textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 12, color: T.muted)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.name,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: T.ink)),
                  const SizedBox(height: 2),
                  Text(
                    (t.body ?? '').trim().isEmpty
                        ? 'No text yet'
                        : count(t.questionCount, 'question'),
                    style: TextStyle(fontSize: 11, color: T.muted),
                  ),
                ],
              ),
            ),
            if (marked)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Icon(Icons.bookmark_rounded, size: 15, color: T.indigo),
              ),
            Text('${pages.pageOf(i)}',
                style: TextStyle(fontSize: 12, color: T.muted)),
          ],
        ),
      ),
    );
  }
}
