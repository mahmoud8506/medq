import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../last_read.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'book_questions_page.dart';
import 'system.dart';
import 'widgets.dart';

/// The books: every module that has chapters, with how much of it has been
/// read. One tap opens the reader on the chapter it was left at.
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
  Map<int, int> read = const {};
  Map<int, int?> at = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final mods = await Dao.modules_();
      final lists = <int, List<Topic>>{};
      final reads = <int, int>{};
      final ats = <int, int?>{};
      for (final m in mods) {
        final list = await Dao.topics(m.id);
        if (list.isEmpty) continue;
        lists[m.id] = list;
        final readSet = await ReadChapters.get(m.id);
        reads[m.id] = list.where((t) => readSet.contains(t.id)).length;
        ats[m.id] = await LastRead.get(m.id);
      }
      if (!mounted) return;
      setState(() {
        books = [for (final m in mods) if (lists.containsKey(m.id)) m];
        chapters = lists;
        read = reads;
        at = ats;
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
                      'Every module that has chapters: the shelf, then the chapter, then its questions',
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
                    message: 'Add a module with chapters and it becomes a book here.',
                  )
                else
                  for (final m in books) ...[
                    _bookCard(m),
                    const SizedBox(height: 10),
                  ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _bookCard(Module m) {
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
          Text(
            lastId == null
                ? 'Not opened yet'
                : 'At chapter ${atChapter + 1}: ${list[atChapter].name}',
            style: TextStyle(fontSize: 11.5, color: T.muted),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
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
          const SizedBox(height: 10),
          Row(
            children: [
              FilledButton(
                onPressed: () => AppState.I.openBook(m.id),
                child: Text(lastId == null ? 'Open the book' : 'Continue reading'),
              ),
              const SizedBox(width: 6),
              // The book's questions are one tap from its shelf card, in the
              // same place on every book.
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
}
