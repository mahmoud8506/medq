import 'package:flutter/material.dart';

import '../book_layout.dart';
import '../db/dao.dart';
import '../last_read.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'book_questions_page.dart';
import 'system.dart';
import 'widgets.dart';

/// The book: the term's textbook, made of its modules, and under each module
/// its chapters. A chapter is a topic of the plan, so its row says which week
/// it sits in, and opening it puts the reader on that topic's page, whose
/// questions close the chapter.
class BooksPage extends StatefulWidget {
  const BooksPage({super.key});

  @override
  State<BooksPage> createState() => _BooksPageState();
}

class _BooksPageState extends State<BooksPage> {
  bool loading = true;
  String? error;
  List<Module> books = const [];
  Map<int, List<Topic>> chapters = const {};
  Map<int, Set<int>> readSets = const {};
  Map<int, int> read = const {};
  Map<int, int?> at = const {};
  Map<int, int> pages = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final mods = await Dao.modules_();
      final lists = <int, List<Topic>>{};
      final sets = <int, Set<int>>{};
      final reads = <int, int>{};
      final ats = <int, int?>{};
      final pgs = <int, int>{};
      for (final m in mods) {
        final list = await Dao.topics(m.id);
        if (list.isEmpty) continue;
        lists[m.id] = list;
        final readSet = await ReadChapters.get(m.id);
        sets[m.id] = readSet;
        reads[m.id] = list.where((t) => readSet.contains(t.id)).length;
        ats[m.id] = await LastRead.get(m.id);
        pgs[m.id] = bookPagination(list).total;
      }
      if (!mounted) return;
      setState(() {
        books = [for (final m in mods) if (lists.containsKey(m.id)) m];
        chapters = lists;
        readSets = sets;
        read = reads;
        at = ats;
        pages = pgs;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = '$e';
      });
    }
  }

  int get _chapterTotal =>
      books.fold(0, (n, m) => n + (chapters[m.id]?.length ?? 0));
  int get _readTotal => books.fold(0, (n, m) => n + (read[m.id] ?? 0));
  int get _pageTotal => books.fold(0, (n, m) => n + (pages[m.id] ?? 0));

  /// The week a chapter sits in: its own pin when it has one, otherwise the
  /// weeks its module runs through. A module that has not been placed in the
  /// plan says so instead of guessing a number.
  String _weekOf(Module m, Topic t) {
    final pinned = t.weekNo;
    if (pinned != null) return 'Week $pinned';
    final start = m.weekStart;
    final end = m.weekEnd;
    if (start == null) return 'Not placed in the plan';
    if (end == null || end == start) return 'Week $start';
    return 'Weeks $start-$end';
  }

  int _pagesOf(Topic t) {
    final length = t.bodyLength ?? (t.body ?? '').trim().length;
    return length == 0 ? 1 : (length / charsPerPage).ceil();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: 'Book',
                  subtitle:
                      'The book holds the modules; under each module its chapters, and every chapter is a topic of the plan',
                ),
                if (loading)
                  const Padding(
                      padding: EdgeInsets.all(40),
                      child: Center(child: CircularProgressIndicator()))
                else if (error != null)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text('Could not read the books: $error',
                        style: const TextStyle(fontSize: 12.5, color: Color(0xFFB3261E))),
                  )
                else if (books.isEmpty)
                  const EmptyState(
                    icon: Icons.menu_book_outlined,
                    title: 'No chapters yet',
                    message: 'Add a module with chapters and it becomes part of the book here.',
                  )
                else ...[
                  _bookCard(),
                  const SizedBox(height: 14),
                  for (final m in books) ...[
                    _moduleCard(m),
                    const SizedBox(height: 10),
                  ],
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// The whole book in one card: how many modules, chapters and pages it holds
  /// and how much of it has been read.
  Widget _bookCard() {
    final total = _chapterTotal;
    final done = _readTotal;
    return AppCard(
      title: 'The book',
      subtitle:
          '${count(books.length, 'module')} · ${count(total, 'chapter')} · ${count(_pageTotal, 'page')}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : done / total,
              minHeight: 6,
              backgroundColor: T.borderSoft,
              valueColor: AlwaysStoppedAnimation<Color>(T.indigo),
            ),
          ),
          const SizedBox(height: 6),
          Text('$done of $total chapters read',
              style: TextStyle(fontSize: 11, color: T.muted)),
          const SizedBox(height: 4),
          Text('A chapter opens on its topic page: the same week, the same '
              'questions as the plan.',
              style: TextStyle(fontSize: 11, color: T.faint, height: 1.35)),
        ],
      ),
    );
  }

  Widget _moduleCard(Module m) {
    final list = chapters[m.id] ?? const <Topic>[];
    final readCount = read[m.id] ?? 0;
    final lastId = at[m.id];
    final index = list.indexWhere((t) => t.id == lastId);
    final atChapter = index < 0 ? 0 : index;
    return AppCard(
      title: m.name,
      subtitle:
          'Module ${m.code} · ${count(list.length, 'chapter')} · ${count(m.questionCount, 'question')}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _weekChip(m),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  lastId == null
                      ? 'Not opened yet'
                      : 'At chapter ${atChapter + 1}: ${list[atChapter].name}',
                  style: TextStyle(fontSize: 11.5, color: T.muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: list.isEmpty ? 0 : readCount / list.length,
              minHeight: 6,
              backgroundColor: T.borderSoft,
              valueColor: AlwaysStoppedAnimation<Color>(T.indigo),
            ),
          ),
          const SizedBox(height: 6),
          Text('${count(readCount, 'chapter')} of ${list.length} read',
              style: TextStyle(fontSize: 11, color: T.muted)),
          const SizedBox(height: 4),
          // The chapters of this module, in the order they are written.
          for (var i = 0; i < list.length; i++)
            _chapterRow(m, i, list[i], readSets[m.id] ?? const <int>{}),
          const SizedBox(height: 8),
          Row(
            children: [
              FilledButton(
                onPressed: () => AppState.I.openBook(m.id),
                child: Text(lastId == null ? 'Open the book' : 'Continue reading'),
              ),
              const SizedBox(width: 6),
              // The book's questions are one tap from its module card, in the
              // same place on every module.
              TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => BookQuestionsPage(
                        moduleId: m.id,
                        title: 'Questions in ${m.name}'))),
                child: const Text('Questions'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _weekChip(Module m) {
    final start = m.weekStart;
    final end = m.weekEnd;
    final label = start == null
        ? 'Not placed'
        : (end == null || end == start ? 'Week $start' : 'Weeks $start-$end');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: start == null ? T.borderSoft : T.indigoSoft,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: .3,
          color: start == null ? T.muted : T.indigo,
        ),
      ),
    );
  }

  /// One chapter under its module: its number, its title, the week it sits in,
  /// how long it is, whether it has been read, and a way straight to the
  /// questions of that topic.
  Widget _chapterRow(Module m, int i, Topic t, Set<int> readSet) {
    final body = (t.body ?? '').trim();
    final isRead = readSet.contains(t.id);
    final meta = '${_weekOf(m, t)} · ${count(t.questionCount, 'question')} · '
        '${body.isEmpty ? 'no text yet' : count(_pagesOf(t), 'page')}';
    return InkWell(
      onTap: () => AppState.I.openTopic(t.id),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
        child: Row(
          children: [
            SizedBox(
              width: 26,
              child: Text('${i + 1}'.padLeft(2, '0'),
                  style: TextStyle(
                      fontFamily: 'Georgia',
                      fontSize: 12.5,
                      color: T.indigo.withValues(alpha: .5))),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.name,
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: T.ink),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 1),
                  Text(meta,
                      style: TextStyle(fontSize: 10.5, color: T.muted),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            if (isRead)
              Icon(Icons.check_circle, size: 14, color: T.green),
            IconButton(
              tooltip: "This topic's questions",
              onPressed: () => AppState.I.openTopicQuestions(t.id),
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.quiz_outlined, size: 16, color: T.muted),
            ),
          ],
        ),
      ),
    );
  }
}
