import 'dart:async';

import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../state.dart';
import '../theme.dart';
import 'add_to_exam.dart';
import 'system.dart';
import 'widgets.dart';

/// One word, one place: the questions, the chapter text, the materials and the
/// exams. The top bar's search box lands here, and every hit opens where it
/// lives - the question editor, the chapter reader, the book, the paper.
class SearchAllPage extends StatefulWidget {
  const SearchAllPage({super.key});

  @override
  State<SearchAllPage> createState() => _SearchAllPageState();
}

class _SearchAllPageState extends State<SearchAllPage> {
  final TextEditingController _field = TextEditingController();
  Timer? _debounce;
  bool loading = false;
  String query = '';
  String? error;
  SearchHits hits = const SearchHits();
  Map<int, List<(int, String, String)>> papersByQuestion = const {};

  @override
  void initState() {
    super.initState();
    final carried = AppState.I.search;
    _field.text = carried;
    if (carried.trim().isNotEmpty) _run(carried);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _field.dispose();
    super.dispose();
  }

  void _typed(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _run(v));
  }

  Future<void> _run(String raw) async {
    final word = raw.trim();
    if (word.isEmpty) {
      setState(() {
        query = '';
        hits = const SearchHits();
        error = null;
        loading = false;
      });
      return;
    }
    setState(() {
      loading = true;
      query = word;
    });
    try {
      final found = await Dao.searchAll(word);
      final papers = await Dao.examPapersFor([for (final q in found.questions) q.id]);
      if (!mounted) return;
      setState(() {
        hits = found;
        papersByQuestion = papers;
        loading = false;
        error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = '$e';
      });
    }
  }

  /// The words around the hit, so a long chapter shows why it matched.
  static String _snippet(String body, String word) {
    final text = body.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.isEmpty) return '';
    final at = text.toLowerCase().indexOf(word.toLowerCase());
    if (at < 0) return text.length > 110 ? '${text.substring(0, 110)}...' : text;
    final start = at - 40 < 0 ? 0 : at - 40;
    final end = at + word.length + 70 > text.length ? text.length : at + word.length + 70;
    return '${start > 0 ? '...' : ''}${text.substring(start, end)}${end < text.length ? '...' : ''}';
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
                  title: 'Search',
                  subtitle: 'One word across the questions, the chapters, the materials and the exams',
                ),
                TextField(
                  controller: _field,
                  autofocus: true,
                  onChanged: _typed,
                  onSubmitted: _run,
                  decoration: InputDecoration(
                    hintText: 'Type a word, e.g. eclampsia',
                    prefixIcon: Icon(Icons.search, size: 18, color: T.faint),
                  ),
                ),
                const SizedBox(height: 6),
                if (loading)
                  const Padding(
                      padding: EdgeInsets.all(36),
                      child: Center(child: CircularProgressIndicator()))
                else if (error != null)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text('The search failed: $error',
                        style: const TextStyle(fontSize: 12.5, color: Color(0xFFB3261E))),
                  )
                else if (query.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(28),
                    child: EmptyState(
                      icon: Icons.search,
                      title: 'Search everything at once',
                      message:
                          'Questions, chapter text, materials and exams come back together, grouped by where they live.',
                    ),
                  )
                else if (hits.total == 0)
                  Padding(
                    padding: const EdgeInsets.all(28),
                    child: EmptyState(
                      icon: Icons.search_off,
                      title: 'Nothing matched "$query"',
                      message: 'Try a shorter word, or a word from the middle of the sentence.',
                    ),
                  )
                else ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 14, bottom: 4),
                    child: Text('${hits.total} hits for "$query"',
                        style: TextStyle(fontSize: 12, color: T.muted)),
                  ),
                  ..._questionRows(),
                  ..._chapterRows(),
                  ..._materialRows(),
                  ..._examRows(),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _questionRows() {
    if (hits.questions.isEmpty) return const [];
    return [
      _heading('Questions', hits.questions.length),
      for (final q in hits.questions)
        _row(
          icon: Icons.help_outline_rounded,
          title: q.text,
          subtitle: [
            if ((q.moduleName ?? '').isNotEmpty) q.moduleName!,
            if ((q.topicName ?? '').isNotEmpty) q.topicName!,
            q.typeLabel,
          ].join(' · '),
          onTap: () => AppState.I.openQuestion(q.id),
          trailing: AddToExamButton(question: q, onAdded: () => _run(query)),
          paper: (papersByQuestion[q.id] ?? const []).isEmpty
              ? null
              : paperMark(papersByQuestion[q.id]!),
        ),
    ];
  }

  List<Widget> _chapterRows() {
    if (hits.chapters.isEmpty) return const [];
    return [
      _heading('Chapters', hits.chapters.length),
      for (final c in hits.chapters)
        _row(
          icon: Icons.menu_book_outlined,
          title: (c['name'] ?? '') as String,
          subtitle: _snippet((c['body'] ?? '') as String, query),
          onTap: () => AppState.I.openTopic((c['id'] as num).toInt()),
        ),
    ];
  }

  List<Widget> _materialRows() {
    if (hits.materials.isEmpty) return const [];
    return [
      _heading('Materials', hits.materials.length),
      for (final m in hits.materials)
        _row(
          icon: Icons.attach_file_rounded,
          title: (m['title'] ?? '') as String,
          subtitle: (m['module_name'] ?? '') as String,
          onTap: () {
            final moduleId = m['module_id'];
            if (moduleId is num) AppState.I.openBook(moduleId.toInt());
          },
        ),
    ];
  }

  List<Widget> _examRows() {
    if (hits.exams.isEmpty) return const [];
    return [
      _heading('Exams', hits.exams.length),
      for (final e in hits.exams)
        _row(
          icon: Icons.description_outlined,
          title: (e['title'] ?? '') as String,
          subtitle: [
            if (((e['code'] ?? '') as String).isNotEmpty) (e['code'] ?? '') as String,
            '${(e['duration_min'] as num?)?.toInt() ?? 0} minutes',
          ].join(' · '),
          onTap: () => AppState.I.openPaper((e['id'] as num).toInt()),
        ),
    ];
  }

  Widget _heading(String label, int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
      child: Text('$label · $count',
          style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: T.muted,
              letterSpacing: 0.4)),
    );
  }

  Widget _row({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Widget? trailing,
    String? paper,
  }) {
    final inPaper = paper != null;
    final frame = questionFrame(inPaper: inPaper, selected: false);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: frame.fill ?? Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: frame.border, width: frame.width),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: T.indigo),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: T.ink, height: 1.35)),
                  if (subtitle.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: T.muted)),
                    ),
                  if (paper != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(paper,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: T.indigoDeep)),
                    ),
                ],
              ),
            ),
            if (trailing != null) trailing,
            Icon(Icons.chevron_right, size: 16, color: T.faint),
          ],
        ),
      ),
    );
  }
}
