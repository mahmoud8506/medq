import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../auto_backup.dart';
import 'analytics.dart';
import 'blueprint_overview.dart';
import 'study_paths.dart';
import 'widgets.dart';
import 'system.dart';
import 'export_actions.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  Stats? stats;
  Map<String, int>? quality;
  int dueCount = 0;
  List<BackupCopy> backups = const [];
  List<ExamDay> examDays = const [];
  List<StudySession> sessions = const [];
  List<Module> books = const [];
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
    final s = await Dao.stats();
    Map<String, int>? q;
    var due = 0;
    var copies = const <BackupCopy>[];
    var days = const <ExamDay>[];
    var sess = const <StudySession>[];
    var bookList = const <Module>[];
    try {
      q = await Dao.bankQuality();
      due = await Dao.dueCount();
      copies = await listBackups();
      days = await Dao.examDays();
      final plans = await Dao.studyPlans();
      if (plans.isNotEmpty) sess = await Dao.studySessions(plans.first.id);
      bookList = await Dao.modules_();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      stats = s;
      quality = q;
      dueCount = due;
      backups = copies;
      examDays = days;
      sessions = sess;
      books = bookList;
    });
  }

  static String _when(DateTime at) {
    final now = DateTime.now();
    final time =
        '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    final same =
        at.year == now.year && at.month == now.month && at.day == now.day;
    if (same) return 'today at $time';
    final y = now.subtract(const Duration(days: 1));
    if (at.year == y.year && at.month == y.month && at.day == y.day)
      return 'yesterday at $time';
    return '${at.day}/${at.month}/${at.year} at $time';
  }

  @override
  Widget build(BuildContext context) {
    final s = stats;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: 'Dashboard',
                  subtitle: s == null
                      ? 'Loading your bank...'
                      : '${countFormatted(formatCount(s.questions), s.questions, 'question')}'
                          ' · ${countFormatted('${s.modules}', s.modules, 'module')}'
                          ' · ${countFormatted('${s.exams}', s.exams, 'exam')}',
                  actions: [
                    ActionTile(
                      Icons.insights_outlined,
                      tooltip: 'Performance',
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => const AnalyticsPage())),
                    ),
                    if (AppState.I.canEdit)
                      ExcelActions(onImport: () => AppState.I.go(5)),
                  ],
                ),
                _semesterCard(),
                _bookCard(),
                _upNextCard(),
                _dueCard(),
                _qualityCard(),
                _semesterCard2(),
                _backupCard(),
                if (s == null)
                  const Padding(
                      padding: EdgeInsets.only(top: 60),
                      child: Center(child: CircularProgressIndicator()))
                else ...[
                  LayoutBuilder(builder: (context, c) {
                    final w = c.maxWidth;
                    final perRow = w >= 900 ? 4 : (w >= 560 ? 2 : 1);
                    final gap = 14.0;
                    final itemWidth = (w - gap * (perRow - 1)) / perRow;
                    final cards = [
                      StatCard(
                        label: 'Questions',
                        value: formatCount(s.questions),
                        sub:
                            '${s.byType['mcq'] ?? 0} MCQ · ${s.byType['tf'] ?? 0} true/false',
                        icon: Icons.help_outline_rounded,
                      ),
                      StatCard(
                        label: 'Modules',
                        value: '${s.modules}',
                        sub: count(s.topics, 'topic'),
                        icon: Icons.layers_outlined,
                        accent: T.teal,
                        accentBg: T.tealSoft,
                      ),
                      StatCard(
                        label: 'Exams',
                        value: '${s.exams}',
                        sub: 'draft and published',
                        icon: Icons.description_outlined,
                        accent: T.red,
                        accentBg: T.redSoft,
                      ),
                      StatCard(
                        label: 'With explanation',
                        value: '${(s.coverage * 100).round()}%',
                        sub:
                            '${formatCount(s.withExplanation)} of ${formatCount(s.questions)}',
                        icon: Icons.check_circle_outline_rounded,
                        accent: T.green,
                        accentBg: T.greenSoft,
                      ),
                    ];
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final c2 in cards)
                          SizedBox(width: itemWidth, child: c2)
                      ],
                    );
                  }),
                  const SizedBox(height: 16),
                  LayoutBuilder(builder: (context, c) {
                    final wide = c.maxWidth >= 600;
                    final left = _coverageCard(s);
                    final right = _typesCard(s);
                    if (!wide) {
                      return Column(
                          children: [left, const SizedBox(height: 16), right]);
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 5, child: left),
                        const SizedBox(width: 16),
                        Expanded(flex: 4, child: right),
                      ],
                    );
                  }),
                  const SizedBox(height: 16),
                  _needsWorkCard(s),
                ],
              ],
            ),
          ),
        ),
        if (AppState.I.canEdit)
          PrimaryBar(
            child: PrimaryAction(
              label: 'New question',
              icon: Icons.add,
              onTap: () => AppState.I.newQuestion(),
            ),
          ),
      ],
    );
  }

  /// The books of this semester, on the home page, with the book glyph.
  Widget _bookCard() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        title: 'Book',
        leading: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
              color: T.indigoSoft, borderRadius: BorderRadius.circular(10)),
          child: Icon(Icons.menu_book_rounded, size: 18, color: T.indigo),
        ),
        subtitle: books.isEmpty
            ? 'A book is a module with its chapters'
            : '${count(books.length, 'book')} · tap one to read its chapters',
        stackTrailingWhenNarrow: true,
        trailing: TextButton(
          onPressed: () => AppState.I.go(14),
          child: const Text('All books'),
        ),
        child: books.isEmpty
            ? EmptyState(
                icon: Icons.menu_book_rounded,
                title: 'No books yet',
                message:
                    'Add a book from Semester: it holds its chapters, their pictures, tables and questions.',
                action: TextButton(
                    onPressed: () => AppState.I.go(14),
                    child: const Text('Go to Semester')),
              )
            : Column(
                children: [
                  for (var i = 0; i < books.length && i < 4; i++)
                    _bookRow(books[i], i == books.length - 1 || i == 3),
                ],
              ),
      ),
    );
  }

  Widget _bookRow(Module m, bool last) {
    return Container(
      decoration: BoxDecoration(
          border: Border(
              bottom: BorderSide(
                  color: last ? Colors.transparent : T.borderSoft))),
      child: InkWell(
        onTap: () => AppState.I.openBook(m.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                    color: T.indigoSoft, borderRadius: BorderRadius.circular(10)),
                child: Icon(Icons.menu_book_rounded, size: 18, color: T.indigo),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.name,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: T.ink)),
                    const SizedBox(height: 2),
                    Text('${m.code} · ${count(m.topicCount, 'chapter')}',
                        style: TextStyle(fontSize: 10.5, color: T.muted)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, size: 17, color: T.faint),
            ],
          ),
        ),
      ),
    );
  }

  Widget _coverageCard(Stats s) {
    return AppCard(
      title: 'Module coverage',
      subtitle: 'How many questions in each module have an explanation',
      trailing: TextButton(
        onPressed: () => AppState.I.go(1),
        child: const Text('All modules'),
      ),
      child: Column(
        children: [
          for (final m in s.moduleRows) ...[
            InkWell(
              onTap: () => AppState.I.openModule(m.id),
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                              color: T.indigo, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(m.name,
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: T.ink)),
                        ),
                        Text('${m.questionCount} q',
                            style: TextStyle(fontSize: 11.5, color: T.muted)),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 40,
                          child: Text('${(m.coverage * 100).round()}%',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: m.coverage >= 0.8
                                      ? T.green
                                      : (m.coverage >= 0.5 ? T.amber : T.red))),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    CoverageBar(m.coverage,
                        color: T.indigo
                            .withValues(alpha: 0.45 + 0.55 * m.coverage)),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _typesCard(Stats s) {
    final total = s.questions == 0 ? 1 : s.questions;
    final order = ['mcq', 'tf', 'essay', 'case'];
    final labels = {
      'mcq': 'Multiple choice',
      'tf': 'True / False',
      'essay': 'Essay',
      'case': 'Case scenario'
    };
    final colors = {
      'mcq': T.indigo,
      'tf': T.teal,
      'essay': T.amber,
      'case': T.red
    };
    return AppCard(
      title: 'Question types',
      subtitle: 'Distribution across the whole bank',
      child: Column(
        children: [
          for (final t in order)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                          child: Text(labels[t]!,
                              style: TextStyle(
                                  fontSize: 12.5,
                                  color: T.inkSoft,
                                  fontWeight: FontWeight.w500))),
                      Text('${s.byType[t] ?? 0}',
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: T.ink)),
                      const SizedBox(width: 6),
                      Text('${(((s.byType[t] ?? 0) / total) * 100).round()}%',
                          style: TextStyle(fontSize: 11, color: T.faint)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  CoverageBar((s.byType[t] ?? 0) / total,
                      color: colors[t]!, height: 5),
                ],
              ),
            ),
          const Divider(height: 18),
          Row(
            children: [
              Text('Difficulty',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: T.muted)),
              const Spacer(),
              for (final d in ['easy', 'medium', 'hard'])
                Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: d == 'easy'
                              ? T.green
                              : (d == 'hard' ? T.red : T.amber),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text('${s.byDifficulty[d] ?? 0}',
                          style: TextStyle(
                              fontSize: 11.5,
                              color: T.inkSoft,
                              fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _needsWorkCard(Stats s) {
    return AppCard(
      title: 'Needs work',
      subtitle:
          'Questions with no explanation yet, or missing a module or topic',
      trailing: Pill('${s.needsWork.length}', color: T.amber, bg: T.amberSoft),
      child: s.needsWork.isEmpty
          ? const EmptyState(
              icon: Icons.check_circle_outline_rounded,
              title: 'Everything is complete',
              message:
                  'Every question has an explanation, a module and a topic.',
            )
          : Column(
              children: [
                for (final q in s.needsWork)
                  InkWell(
                    onTap: () => AppState.I.openQuestion(q.id),
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Pill.type(q.type),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  questionSnippet(q),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 12.5,
                                      color: T.inkSoft,
                                      height: 1.4),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    if (q.code != null)
                                      Text(q.code!,
                                          style: TextStyle(
                                              fontSize: 10.5,
                                              color: T.faint,
                                              fontWeight: FontWeight.w600)),
                                    const SizedBox(width: 8),
                                    Text(
                                      !q.hasExplanation
                                          ? 'No explanation'
                                          : 'No topic',
                                      style: TextStyle(
                                          fontSize: 10.5,
                                          color: T.amber,
                                          fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(Icons.chevron_right, size: 18, color: T.faint),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _semesterCard() {
    final t = AppState.I.currentTerm;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        title: 'Semester',
        stackTrailingWhenNarrow: true,
        subtitle: 'The semester the whole app works inside',
        trailing: FilledButton(
            onPressed: () => AppState.I.go(13), child: const Text('Manage')),
        child: Row(
          children: [
            Expanded(
              child: Text(t?.name ?? 'No semester yet',
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: T.indigoDeep)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                  color: T.indigoSoft, borderRadius: BorderRadius.circular(6)),
              child: Text('ACTIVE',
                  style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: T.indigoDeep)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _upNextCard() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    ExamDay? nextExam;
    for (final e in examDays) {
      final d = e.day;
      if (d == null || d.isBefore(today)) continue;
      if (nextExam == null || d.isBefore(nextExam.day!)) nextExam = e;
    }
    StudySession? nextSession;
    DateTime? sessionWhen;
    for (final s in sessions) {
      final d = DateTime.tryParse(s.date ?? '');
      if (d == null) continue;
      final when = DateTime(d.year, d.month, d.day);
      if (when.isBefore(today)) continue;
      if (sessionWhen == null || when.isBefore(sessionWhen)) {
        sessionWhen = when;
        nextSession = s;
      }
    }
    if (nextExam == null && nextSession == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: AppCard(
          title: 'Up next',
          subtitle: 'The nearest exam, lecture or teaching session',
          child: Text(
              'Nothing scheduled yet. Exam days and teaching sessions appear here.',
              style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.5)),
        ),
      );
    }
    Widget line(String big, String small, String title, String sub, String tag,
            Color tagColor) =>
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                    color: tagColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(9)),
                child: Column(children: [
                  Text(big,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: tagColor)),
                  Text(small, style: TextStyle(fontSize: 8, color: tagColor)),
                ]),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: T.ink)),
                      Text(sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: T.muted)),
                    ]),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                    color: tagColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6)),
                child: Text(tag,
                    style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        color: tagColor)),
              ),
            ],
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        title: 'Up next',
        subtitle: 'The nearest exam, lecture or teaching session',
        child: Column(
          children: [
            if (nextExam != null)
              line(
                  '${nextExam.day!.difference(today).inDays}',
                  'DAYS',
                  nextExam.title,
                  '${nextExam.day!.day}/${nextExam.day!.month}/${nextExam.day!.year}',
                  nextExam.isMock ? 'MOCK' : 'EXAM',
                  T.red),
            if (nextSession != null)
              line(
                  '${sessionWhen!.difference(today).inDays}',
                  'DAYS',
                  nextSession.topic,
                  '${sessionWhen.day}/${sessionWhen.month} · ${nextSession.start}-${nextSession.end}',
                  'LECTURE',
                  T.teal),
          ],
        ),
      ),
    );
  }

  Widget _dueCard() {
    final total = stats?.questions ?? 0;
    final ratio = total == 0 ? 0.0 : (dueCount / total).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        title: 'Due for review',
        subtitle: 'Questions whose review day has come',
        child: Row(
          children: [
            SizedBox(
              width: 74,
              height: 74,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 74,
                    height: 74,
                    child: CircularProgressIndicator(
                      value: ratio,
                      strokeWidth: 7,
                      backgroundColor: T.borderSoft,
                      valueColor: AlwaysStoppedAnimation<Color>(T.indigo),
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('$dueCount',
                          style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: T.indigoDeep)),
                      Text('DUE',
                          style: TextStyle(
                              fontSize: 8, letterSpacing: 0.6, color: T.muted)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$dueCount of $total questions are due today',
                      style: TextStyle(
                          fontSize: 12.5, color: T.inkSoft, height: 1.4)),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const TryPage(onlyDue: true))),
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text('Start review'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _qualityCard() {
    final q = quality;
    final noExpl = q?['no_explanation'] ?? 0;
    final noCorrect = q?['no_correct'] ?? 0;
    final dups = q?['duplicates'] ?? 0;
    Widget tag(String text, Color color) => Container(
          margin: const EdgeInsets.only(right: 7, bottom: 7),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
              color: color.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(6)),
          child: Text(text,
              style: TextStyle(
                  fontSize: 10.5, fontWeight: FontWeight.w600, color: color)),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        title: 'Bank quality',
        subtitle: 'What still needs a hand before an exam',
        child: Wrap(
          children: [
            if (noExpl > 0) tag('$noExpl without explanation', T.red),
            if (noCorrect > 0)
              tag('$noCorrect without a correct answer', T.amber),
            if (dups > 0) tag('$dups possible duplicates', T.muted),
            if (noExpl == 0 && noCorrect == 0 && dups == 0)
              Text('Every question is complete.',
                  style: TextStyle(fontSize: 12, color: T.green)),
          ],
        ),
      ),
    );
  }

  /// One card for the semester page, where the specifications and the
  /// blueprint live together module by module.
  Widget _semesterCard2() {
    return AppCard(
      title: 'Semester',
      subtitle: 'Course specifications and the blueprint, module by module',
      trailing: TextButton(
          onPressed: () => AppState.I.go(14), child: const Text('Open')),
      child: Text(
        'What each module promises to teach and how it is marked, next to what the bank actually holds for it.',
        style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.45),
      ),
    );
  }

  Widget _backupCard() {
    final last = backups.isEmpty ? null : backups.first;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AppCard(
        title: 'Backup',
        subtitle: last == null
            ? 'No automatic copy yet'
            : 'Last automatic copy: ${_when(last.at)} · ${last.sizeLabel}',
        trailing: OutlinedButton(
          onPressed: () async {
            final copy = await backupNow();
            if (!mounted) return;
            await _load();
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(copy == null
                  ? 'No backup folder on this device.'
                  : 'A copy was saved (${copy.sizeLabel}).'),
            ));
          },
          child: const Text('Back up now'),
        ),
        child: Text(
          'MedQ keeps its own copies of the whole bank on this device, on the rhythm set in Settings.',
          style: TextStyle(fontSize: 12, color: T.muted, height: 1.5),
        ),
      ),
    );
  }
}

// Legacy module colours from the first theme, mapped onto the warm academic
// palette so older modules keep a stable identity instead of bright bars.
const _legacyWarm = <String, String>{
  '#4F46E5': '#8C5A2B',
  '#0D9488': '#4B6B4A',
  '#7C3AED': '#6E4520',
  '#DB2777': '#B4552F',
  '#2563EB': '#9C6644',
  '#16A34A': '#5C6B3F',
  '#DC2626': '#A33A2A',
};

Color _hex(String hex) {
  final h = (_legacyWarm[hex.toUpperCase()] ?? hex).replaceAll('#', '');
  return Color(int.parse('FF$h', radix: 16));
}
