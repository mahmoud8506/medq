import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../last_read.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'blueprint_overview.dart';
import 'course_spec.dart';
import 'system.dart';
import 'widgets.dart';

/// The home page of the week flow: the week he is in, the plan of the whole
/// term under it, the book he is reading, one table of everything the term
/// holds, and the next exam as a single line.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

/// The combined table of the whole term: books, modules, topics, the
/// specification and the blueprint in one view under the weeks plan.
const bool _showTermTable = true;

class _HomePageState extends State<HomePage> {
  bool loading = true;
  String? error;

  ExamDay? nextExam;
  int weeks = 18;
  int week = 1;
  Map<int, WeekSummary> plan = const {};
  List<Module> modules = const [];
  Map<int, bool> specWritten = const {};
  Map<int, int> blueprintByModule = const {};
  Map<int, int> readByModule = const {};
  int blueprintTotal = 0;

  Module? book;
  Topic? chapter;
  int chapterIndex = 0;
  int chapterCount = 0;
  int readCount = 0;
  int _tick = 0;

  @override
  void initState() {
    super.initState();
    _tick = AppState.I.tick;
    AppState.I.addListener(_onState);
    _load();
  }

  @override
  void dispose() {
    AppState.I.removeListener(_onState);
    super.dispose();
  }

  void _onState() {
    if (AppState.I.tick != _tick) {
      _tick = AppState.I.tick;
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final termId = AppState.I.currentTermId;
      final days = await Dao.examDays();
      ExamDay? next;
      for (final d in days) {
        if (d.daysLeft >= 0) {
          next = d;
          break;
        }
      }

      var totalWeeks = 18;
      var current = 1;
      var summaries = <int, WeekSummary>{};
      var mods = <Module>[];
      var specs = <int, bool>{};
      var bpByModule = <int, int>{};
      var readMap = <int, int>{};
      var bpTotal = 0;

      if (termId != null) {
        final planned = await Dao.planWeekCount(termId);
        if (planned != null && planned > 0) totalWeeks = planned;
        final header = await Dao.termHeader(termId);
        final start = header['start_date'] == null
            ? null
            : DateTime.tryParse(header['start_date']!);
        if (start != null) {
          final now = DateTime.now();
          final daysIn =
              DateTime(now.year, now.month, now.day).difference(start).inDays;
          final w = (daysIn / 7).floor() + 1;
          current = w < 1 ? 1 : (w > totalWeeks ? totalWeeks : w);
        }
        summaries = await Dao.weekSummaries(termId);
        mods = await Dao.modules_();
        final reads = <int, int>{};
        for (final m in mods) {
          final spec = await Dao.courseSpec(termId, m.id);
          specs[m.id] = specHasContent(spec);
          final readSet = await ReadChapters.get(m.id);
          reads[m.id] = readSet.length;
        }
        readMap = reads;
        final bp = await BlueprintData.load();
        bpByModule = bp.countByModule;
        bpTotal = bp.questions;
      }

      // The book he is on: the last one he opened, with its chapters.
      final lastBook = await LastBook.get();
      Module? bookMod;
      Topic? chapterTopic;
      var index = 0;
      var count = 0;
      var read = 0;
      if (lastBook != null) {
        for (final m in mods) {
          if (m.id == lastBook) bookMod = m;
        }
        if (bookMod != null) {
          final list = await Dao.topics(bookMod.id);
          final lastId = await LastRead.get(bookMod.id);
          final at = list.indexWhere((t) => t.id == lastId);
          index = at < 0 ? 0 : at;
          count = list.length;
          if (list.isNotEmpty) chapterTopic = list[index];
          final readSet = await ReadChapters.get(bookMod.id);
          read = list.where((t) => readSet.contains(t.id)).length;
        }
      }

      if (!mounted) return;
      setState(() {
        nextExam = next;
        weeks = totalWeeks;
        week = current;
        plan = summaries;
        modules = mods;
        specWritten = specs;
        blueprintByModule = bpByModule;
        readByModule = readMap;
        blueprintTotal = bpTotal;
        book = bookMod;
        chapter = chapterTopic;
        chapterIndex = index;
        chapterCount = count;
        readCount = read;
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

  @override
  Widget build(BuildContext context) {
    final term = AppState.I.currentTerm;
    final questions = modules.fold<int>(0, (a, m) => a + m.questionCount);
    return SingleChildScrollView(
      key: const PageStorageKey('home-scroll'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: 'Welcome${AppState.I.user == null ? '' : ', ${AppState.I.user!.username}'}',
            subtitle: term == null
                ? 'No semester open yet'
                : '${count(questions, 'question')} · ${count(modules.length, 'module')}',
          ),
          if (loading)
            const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()))
          else if (error != null)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text('Could not read the bank: $error',
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFFB3261E))),
            )
          else ...[
            _weekHero(),
            _section('THE WEEKS'),
            _weeksPlan(),
            _section('THE BOOK YOU ARE ON'),
            _bookCard(),
            if (_showTermTable) ...[
              _section('THE TERM AT A GLANCE'),
              _termTable(),
            ],
            const SizedBox(height: 14),
            _examLine(),
          ],
        ],
      ),
    );
  }

  Widget _section(String text) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(text,
            style: TextStyle(
                fontSize: 10.5,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w700,
                color: T.muted)),
      );

  Widget _card({required Widget child, EdgeInsets? padding}) => Container(
        padding: padding ?? const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: T.card,
          borderRadius: T.cardRadius,
          border: Border.all(color: T.border),
          boxShadow: T.cardShadow,
        ),
        child: child,
      );

  /// The week he is in, and the one filled action of the page.
  Widget _weekHero() {
    final s = plan[week];
    final lines = <String>[
      if (s != null) count(s.modules, 'module'),
      if (s != null) count(s.topics, 'topic'),
      if (s != null) count(s.questions, 'question'),
    ];
    return _card(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('THIS WEEK',
              style: TextStyle(
                  fontSize: 10,
                  letterSpacing: 1.3,
                  fontWeight: FontWeight.w700,
                  color: T.muted)),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('Week $week',
                  style: TextStyle(
                      fontFamily: 'Georgia',
                      fontSize: 34,
                      height: 1,
                      fontWeight: FontWeight.w700,
                      color: T.indigoDeep)),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('of $weeks',
                    style: TextStyle(fontSize: 11.5, color: T.muted)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
              s == null || s.firstModule == null
                  ? 'Nothing planned for this week yet'
                  : (s.firstModule ?? ''),
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: T.ink)),
          const SizedBox(height: 2),
          Text(lines.isEmpty ? 'Add a module to it and its topics come with it'
              : lines.join(' · '),
              style: TextStyle(fontSize: 11.5, color: T.muted)),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => AppState.I.openWeek(week),
            child: const Text('Open the week'),
          ),
        ],
      ),
    );
  }

  Widget _weeksPlan() {
    final shown = <int>[];
    for (var w = 1; w <= weeks; w++) {
      if (w < week - 2) continue;
      if (w > week + 3) continue;
      shown.add(w);
    }
    return _card(
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < shown.length; i++)
            Container(
              decoration: BoxDecoration(
                border: Border(
                    top: BorderSide(
                        color: i == 0 ? Colors.transparent : T.borderSoft)),
              ),
              child: _weekRow(shown[i]),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => AppState.I.go(22),
              child: Text('All $weeks weeks'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _weekRow(int w) {
    final s = plan[w];
    final done = w < week;
    final now = w == week;
    final bg = now ? T.indigo : (done ? T.greenSoft : T.indigoSoft);
    final fg = now ? Colors.white : (done ? T.green : T.indigo);
    return InkWell(
      onTap: () => AppState.I.openWeek(w),
      child: Container(
        color: now ? const Color(0xFFFDF7EC) : null,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 2),
        child: Row(
          children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: bg, borderRadius: BorderRadius.circular(9)),
              child: Text('$w',
                  style: TextStyle(
                      fontSize: 10, fontWeight: FontWeight.w700, color: fg)),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      s?.firstModule == null
                          ? 'Not planned yet'
                          : (s!.firstModule ?? ''),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: s?.firstModule == null ? T.muted : T.ink)),
                  const SizedBox(height: 1),
                  Text(
                      s == null
                          ? 'Give it its modules'
                          : '${count(s.modules, 'module')} · ${count(s.topics, 'topic')} · ${count(s.questions, 'question')}',
                      style: TextStyle(fontSize: 10, color: T.muted)),
                ],
              ),
            ),
            if (now)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Text('this week',
                    style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: T.indigoDeep)),
              ),
            Icon(Icons.chevron_right, size: 16, color: T.faint),
          ],
        ),
      ),
    );
  }

  Widget _bookCard() {
    final b = book;
    final t = chapter;
    if (b == null || t == null) {
      return _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('No book opened yet',
                style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700, color: T.ink)),
            const SizedBox(height: 4),
            Text('Open a book and the chapter you stop at waits for you here.',
                style: TextStyle(fontSize: 11.5, color: T.muted)),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => AppState.I.go(20),
              child: const Text('The shelf'),
            ),
          ],
        ),
      );
    }
    return _card(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                    color: T.indigoSoft, borderRadius: BorderRadius.circular(11)),
                child: Icon(Icons.menu_book_outlined, size: 17, color: T.indigo),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(b.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: T.ink)),
                    const SizedBox(height: 1),
                    Text('Module ${b.code} · ${count(chapterCount, 'chapter')}',
                        style: TextStyle(fontSize: 10.5, color: T.muted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 0; i < chapterCount; i++)
                Expanded(
                  child: Container(
                    height: 6,
                    margin: const EdgeInsets.only(right: 3),
                    decoration: BoxDecoration(
                        color: i < chapterIndex
                            ? const Color(0xFFD8BE99)
                            : (i == chapterIndex ? T.indigo : const Color(0xFFEFE6D6)),
                        borderRadius: BorderRadius.circular(99)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
              'At chapter ${chapterIndex + 1}: ${t.name} · $readCount of $chapterCount read',
              style: TextStyle(fontSize: 11, color: T.muted)),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => AppState.I.openTopic(t.id),
              child: const Text('Continue reading'),
            ),
          ),
        ],
      ),
    );
  }

  /// One table for the whole term: every module with its topics, questions,
  /// whether its specification is written, what the blueprint asks of it and
  /// how much of its book is read, then a total row.
  Widget _termTable() {
    if (modules.isEmpty) {
      return _card(
        child: Text('No modules in this semester yet.',
            style: TextStyle(fontSize: 12, color: T.muted)),
      );
    }
    final rows = <Widget>[
      _tableRow(const ['Module', 'Topics', 'Qs', 'Spec', 'BP', 'Read'],
          header: true),
    ];
    for (final m in modules) {
      final bp = blueprintByModule[m.id] ?? 0;
      rows.add(_tableRow([
        '${m.code} ${m.name}',
        '${m.topicCount}',
        '${m.questionCount}',
        specWritten[m.id] == true ? '\u2713' : '\u2013',
        bp == 0 ? '\u2013' : '$bp',
        '${readByModule[m.id] ?? 0}/${m.topicCount}',
      ], warn: specWritten[m.id] != true, warnIndex: 3));
    }
    final totalTopics = modules.fold<int>(0, (a, m) => a + m.topicCount);
    final totalQuestions = modules.fold<int>(0, (a, m) => a + m.questionCount);
    final written = specWritten.values.where((v) => v).length;
    rows.add(_tableRow([
      'The semester',
      '$totalTopics',
      '$totalQuestions',
      '$written of ${modules.length}',
      '$blueprintTotal',
      '${readByModule.values.fold<int>(0, (a, b) => a + b)}/${modules.fold<int>(0, (a, m) => a + m.topicCount)}',
    ], total: true));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _card(
          padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: rows,
          ),
        ),
        const SizedBox(height: 6),
        Text(
            'Spec \u2713 means the course specification is written for that module; '
            '\u2013 means it is still empty. BP is what the blueprint asks of it.',
            style: TextStyle(fontSize: 9.5, color: T.faint, height: 1.4)),
      ],
    );
  }

  Widget _tableRow(List<String> cells,
      {bool header = false, bool total = false, bool warn = false, int warnIndex = -1}) {
    const widths = [0.0, 40.0, 32.0, 34.0, 28.0, 38.0];
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: BoxDecoration(
        border: Border(
            top: BorderSide(color: header ? Colors.transparent : T.borderSoft)),
        color: total ? const Color(0xFFFBF3E7) : null,
        borderRadius: total ? BorderRadius.circular(8) : null,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(cells[0],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: header
                    ? TextStyle(
                        fontSize: 8,
                        letterSpacing: .5,
                        fontWeight: FontWeight.w700,
                        color: T.faint)
                    : TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: T.ink)),
          ),
          for (var i = 1; i < cells.length; i++)
            SizedBox(
              width: widths[i],
              child: Text(
                cells[i],
                maxLines: 1,
                textAlign: TextAlign.right,
                style: header
                    ? TextStyle(
                        fontSize: 8,
                        letterSpacing: .5,
                        fontWeight: FontWeight.w700,
                        color: T.faint)
                    : TextStyle(
                        fontSize: 10.5,
                        fontWeight: total ? FontWeight.w700 : FontWeight.w400,
                        color: warn && i == warnIndex ? T.amber : T.inkSoft),
              ),
            ),
        ],
      ),
    );
  }

  Widget _examLine() {
    final e = nextExam;
    if (e == null) {
      return _card(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Text('No exam day ahead. Add it in the semester.',
            style: TextStyle(fontSize: 12, color: T.muted)),
      );
    }
    return _card(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      child: InkWell(
        onTap: () => AppState.I.go(4),
        child: Row(
          children: [
            Text('${e.daysLeft}',
                style: TextStyle(
                    fontFamily: 'Georgia',
                    fontSize: 24,
                    height: 1,
                    fontWeight: FontWeight.w700,
                    color: T.indigoDeep)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(e.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: T.ink)),
                  const SizedBox(height: 1),
                  Text('days left · ${e.date}',
                      style: TextStyle(fontSize: 10.5, color: T.muted)),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 18, color: T.faint),
          ],
        ),
      ),
    );
  }
}
