import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'book_contents_page.dart';
import 'system.dart';
import 'widgets.dart';

class _Hit {
  final Topic chapter;
  final int index;
  final String before;
  final String match;
  final String after;

  const _Hit(this.chapter, this.index, this.before, this.match, this.after);
}

/// Search inside one book: the word in every chapter's text, with the sentence
/// it sits in. Tapping a result closes this page and opens that chapter.
class BookSearchPage extends StatefulWidget {
  final int moduleId;

  const BookSearchPage({super.key, required this.moduleId});

  @override
  State<BookSearchPage> createState() => _BookSearchPageState();
}

class _BookSearchPageState extends State<BookSearchPage> {
  final ctrl = TextEditingController();
  bool loading = true;
  List<Topic> chapters = const [];
  List<_Hit> hits = const [];
  bool allBooks = false;
  Map<int, String> bookOf = const {};

  @override
  void initState() {
    super.initState();
    // Put back the word and the scope this search was showing before a result
    // was opened, so back from a chapter lands on the same results.
    ctrl.text = AppState.I.searchQuery;
    allBooks = AppState.I.searchAllBooks;
    _load();
  }

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final mods = await Dao.modules_();
    final names = {for (final m in mods) m.id: m.name};
    final books = allBooks
        ? mods
        : mods.where((m) => m.id == widget.moduleId).toList();
    final list = <Topic>[];
    for (final m in books) {
      list.addAll(await Dao.topics(m.id));
    }
    if (!mounted) return;
    setState(() {
      chapters = list;
      bookOf = names;
      loading = false;
    });
    if (ctrl.text.trim().isNotEmpty) _search(ctrl.text);
  }

  void _setScope(bool all) {
    if (all == allBooks) return;
    AppState.I.searchAllBooks = all;
    setState(() {
      allBooks = all;
      loading = true;
      hits = const [];
    });
    _load();
  }

  void _search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      setState(() => hits = const []);
      return;
    }
    final found = <_Hit>[];
    for (var i = 0; i < chapters.length; i++) {
      // A chapter whose title matches comes first, with the title in the line.
      final title = chapters[i].name;
      if (title.toLowerCase().contains(q)) {
        final at = title.toLowerCase().indexOf(q);
        found.add(_Hit(chapters[i], i, title.substring(0, at),
            title.substring(at, at + q.length), title.substring(at + q.length)));
      }
      final body = chapters[i].body ?? '';
      final lower = body.toLowerCase();
      var from = 0;
      while (found.length < 60) {
        final at = lower.indexOf(q, from);
        if (at < 0) break;
        final start = at < 40 ? 0 : at - 40;
        final end = (at + q.length + 60).clamp(0, body.length);
        found.add(_Hit(
          chapters[i],
          i,
          body.substring(start, at),
          body.substring(at, at + q.length),
          body.substring(at + q.length, end),
        ));
        from = at + q.length;
      }
    }
    setState(() => hits = found);
  }

  void _open(Topic t) {
    // The chapter opens over the search, so back returns to these results with
    // the query still in place.
    // This page is a route when it is opened from a chapter, so it closes
    // itself first and the reader shows the chapter that was chosen.
    openTopicFrom(context, t.id);
  }

  Widget _scopeChip(String label, bool active, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
            color: active ? T.indigoSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: active ? T.indigoSoft : T.border)),
        child: Text(label,
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: active ? T.indigo : T.muted)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: T.canvas,
      appBar: AppBar(
        backgroundColor: T.canvas,
        surfaceTintColor: T.canvas,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: T.ink),
        title: Text(allBooks ? 'Search all books' : 'Search the book',
            style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.w700, color: T.ink)),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                Row(
                  children: [
                    _scopeChip('This book', !allBooks, () => _setScope(false)),
                    const SizedBox(width: 8),
                    _scopeChip('All books', allBooks, () => _setScope(true)),
                  ],
                ),
                const SizedBox(height: 10),
                AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: TextField(
                    controller: ctrl,
                    autofocus: true,
                    onChanged: (v) {
                      AppState.I.searchQuery = v;
                      _search(v);
                    },
                    style: const TextStyle(fontSize: 14),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      icon: Icon(Icons.search, size: 18),
                      hintText: 'A word or a phrase',
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (ctrl.text.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      hits.isEmpty
                          ? 'No match in this book'
                          : '${count(hits.length, 'match')} in ${count(hits.map((h) => h.chapter.id).toSet().length, 'chapter')}',
                      style: TextStyle(
                          fontSize: 10.5,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w700,
                          color: T.muted),
                    ),
                  ),
                for (final h in hits)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      onTap: () => _open(h.chapter),
                      child: AppCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                      allBooks
                                          ? '${bookOf[h.chapter.moduleId] ?? ''} · ${h.chapter.name}'
                                          : h.chapter.name,
                                      style: TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: T.ink)),
                                ),
                                Text('page ${h.index + 1}',
                                    style: TextStyle(
                                        fontSize: 11, color: T.muted)),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text.rich(
                              TextSpan(children: [
                                TextSpan(text: '…${h.before}'),
                                TextSpan(
                                    text: h.match,
                                    style: TextStyle(
                                        backgroundColor: T.amberSoft,
                                        fontWeight: FontWeight.w600)),
                                TextSpan(text: '${h.after}…'),
                              ]),
                              style: TextStyle(
                                  fontFamily: 'Georgia',
                                  fontSize: 13,
                                  height: 1.6,
                                  color: T.inkSoft),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (ctrl.text.trim().isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Type a word to search every chapter of this book. The results open the chapter at the place where the word is.',
                      style: TextStyle(fontSize: 12.5, height: 1.6, color: T.muted),
                    ),
                  ),
              ],
            ),
    );
  }
}
