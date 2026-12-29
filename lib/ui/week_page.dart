import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'medq_dialog.dart';
import 'system.dart';
import 'widgets.dart';

/// One week of the term: the modules that run through it as blocks, the topics
/// that fall in it under each block, and the sessions of the week. A module
/// that runs over two weeks says which part this week is.
class WeekPage extends StatefulWidget {
  final int week;
  const WeekPage({super.key, required this.week});

  @override
  State<WeekPage> createState() => _WeekPageState();
}

class _WeekPageState extends State<WeekPage> {
  bool loading = true;
  List<WeekModule> modules = const [];
  List<StudySession> sessions = const [];
  Map<int, String> weekKinds = const {};
  List<ExamDay> examDays = const [];
  Set<int> doneTopics = const {};
  int weeks = 18;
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
    final termId = AppState.I.currentTermId;
    if (termId == null) {
      if (mounted) setState(() => loading = false);
      return;
    }
    final plan = await Dao.planWeekCount(termId);
    final header = await Dao.termHeader(termId);
    final kinds = await Dao.weekKinds(termId);
    final mods = await Dao.weekModules(termId, widget.week);
    final plans = await Dao.studyPlans();
    var all = <StudySession>[];
    if (plans.isNotEmpty) {
      all = await Dao.studySessions(plans.first.id);
    }
    final days = await Dao.examDays();
    final done = <int>{};
    for (final wm in mods) {
      for (final t in wm.topics) {
        if (await Dao.topicDone(t.id)) done.add(t.id);
      }
    }
    final range = _weekRange(header['start_date'], widget.week);
    final inWeek = [
      for (final s in all)
        if (_sessionInWeek(s, range)) s
    ];
    if (!mounted) return;
    setState(() {
      modules = mods;
      sessions = inWeek;
      weekKinds = kinds;
      doneTopics = done;
      examDays = [
        for (final d in days)
          if (_dayInWeek(d, range)) d
      ];
      weeks = plan == null || plan <= 0 ? 18 : plan;
      loading = false;
    });
  }

  (DateTime, DateTime)? _weekRange(String? startIso, int week) {
    final d = startIso == null ? null : DateTime.tryParse(startIso);
    if (d == null) return null;
    final first = DateTime(d.year, d.month, d.day).add(Duration(days: (week - 1) * 7));
    return (first, first.add(const Duration(days: 6)));
  }

  bool _dayInWeek(ExamDay d, (DateTime, DateTime)? range) {
    if (range == null) return false;
    final date = DateTime.tryParse(d.date);
    if (date == null) return false;
    return !date.isBefore(range.$1) && !date.isAfter(range.$2);
  }

  bool _sessionInWeek(StudySession s, (DateTime, DateTime)? range) {
    final date = s.date;
    if (date != null && date.isNotEmpty) {
      final d = DateTime.tryParse(date);
      if (d == null) return false;
      if (range == null) return false;
      return !d.isBefore(range.$1) && !d.isAfter(range.$2);
    }
    // A session that repeats every week belongs to the week it names, and to
    // every week when it names none.
    return true;
  }

  int get _topics =>
      modules.fold<int>(0, (a, m) => a + m.topics.length);

  int get _questions =>
      modules.fold<int>(0, (a, m) => a + m.questionCount);

  int get _doneCount => doneTopics.length;

  Future<void> _markDone() async {
    final termId = AppState.I.currentTermId;
    if (termId == null) return;
    final wasDone = weekKinds[widget.week] == 'done';
    await Dao.setWeekKind(termId, widget.week, wasDone ? 'teaching' : 'done');
    // Closing a week takes him to the next one: the term is walked week by
    // week, not marked and left.
    if (!wasDone && widget.week < weeks) {
      AppState.I.openWeek(widget.week + 1);
      return;
    }
    await _load();
  }

  /// Adds a module to this week: it takes the week as its start, and a second
  /// tap on the next week extends it.
  Future<void> _addModule() async {
    final termId = AppState.I.currentTermId;
    if (termId == null) return;
    final all = await Dao.modules_();
    if (!mounted) return;
    final inWeek = {for (final m in modules) m.module.id};
    final picked = await showDialog<Module>(
      context: context,
      builder: (ctx) => MedqDialog(
        title: 'Add a module to week ${widget.week}',
        subtitle: 'A module can run over two weeks; you can stretch it from its row.',
        child: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final m in all)
                ListTile(
                  dense: true,
                  enabled: !inWeek.contains(m.id),
                  title: Text(m.name,
                      style: TextStyle(
                          fontSize: 13,
                          color: inWeek.contains(m.id) ? T.faint : T.ink)),
                  subtitle: Text(
                      '${m.code} · ${count(m.topicCount, 'topic')}',
                      style: TextStyle(fontSize: 11, color: T.muted)),
                  onTap: () => Navigator.pop(ctx, m),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked == null) return;
    await Dao.saveModuleWeeks(picked.id, start: widget.week);
    AppState.I.refresh();
    await _load();
  }

  Future<void> _stretch(WeekModule wm) async {
    final m = wm.module;
    final start = m.weekStart ?? widget.week;
    final end = m.weekEnd ?? start;
    final next = end + 1;
    if (next > weeks) return;
    await Dao.saveModuleWeeks(m.id, start: start, end: next);
    AppState.I.refresh();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(
          child: Padding(
              padding: EdgeInsets.all(32), child: CircularProgressIndicator()));
    }
    final done = weekKinds[widget.week] == 'done';
    return Column(
      children: [
        // A band of clear canvas under the app bar, so a card scrolled up is
        // cut short of the bar's edge instead of running into it.
        const SizedBox(height: 6),
        Expanded(
          child: SingleChildScrollView(
            key: PageStorageKey('week-${widget.week}'),
            clipBehavior: Clip.hardEdge,
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: 'Week ${widget.week}',
                  subtitle:
                      '${count(modules.length, 'module')} · ${count(_topics, 'topic')} · ${count(_questions, 'question')} · ${count(sessions.length, 'session')} · $_doneCount of $_topics topics done',
                  actions: [
                    ActionTile(Icons.grid_view_rounded,
                        tooltip: 'The whole plan',
                        onTap: () => AppState.I.go(22)),
                    ActionTile(Icons.calendar_month_outlined,
                        tooltip: 'The timetable',
                        onTap: () => AppState.I.go(12)),
                  ],
                ),
                _stepper(),
                if (examDays.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _examWeekCard(),
                ],
                const SizedBox(height: 14),
                Text('MODULES THIS WEEK',
                    style: TextStyle(
                        fontSize: 10.5,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w700,
                        color: T.muted)),
                const SizedBox(height: 8),
                if (modules.isEmpty)
                  AppCard(
                    child: EmptyState(
                      icon: Icons.view_week_outlined,
                      title: 'Nothing planned for this week',
                      message:
                          'Add a module to it and its topics come with it. A module that '
                          'needs longer runs over two weeks.',
                      action: OutlinedButton.icon(
                        onPressed: _addModule,
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Add a module'),
                      ),
                    ),
                  )
                else
                  for (final wm in modules) _moduleBlock(wm),
                if (_questions > 0) ...[
                  const SizedBox(height: 12),
                  // The week's review is the filled action, and the wrong-only
                  // run sits on its own line beneath it: the two can never
                  // land on top of each other, whatever the screen width.
                  PrimaryAction(
                    label: 'Start the week\u2019s review',
                    icon: Icons.play_arrow_rounded,
                    onTap: () => AppState.I.practiceWeek(
                        widget.week, 'Week ${widget.week}'),
                  ),
                  Align(
                    alignment: Alignment.center,
                    child: TextButton.icon(
                      onPressed: _reviewWrong,
                      icon: const Icon(Icons.replay_rounded, size: 16),
                      label: const Text('Review what you got wrong'),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                _weekReport(),
                if (sessions.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text('SESSIONS',
                      style: TextStyle(
                          fontSize: 10.5,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w700,
                          color: T.muted)),
                  const SizedBox(height: 8),
                  AppCard(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
                    child: Column(
                      children: [
                        for (final s in sessions) _sessionRow(s),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        PrimaryBar(
          child: Row(
            children: [
              TextButton(
                onPressed: _markDone,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text(done ? 'Week not done' : 'Week done'),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: PrimaryAction(
                  label: 'Add a module',
                  icon: Icons.add,
                  onTap: AppState.I.canEdit ? _addModule : null,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// The week's review in one place when an exam falls in it: the exam, and
  /// every topic of the week with what it holds.
  Widget _examWeekCard() {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Pill('Exam week', color: const Color(0xFFA9701F), bg: T.amberSoft),
                const Spacer(),
                TextButton(
                  onPressed: () => AppState.I.go(17),
                  child: const Text('Review plan'),
                ),
              ],
            ),
            for (final d in examDays)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('${d.title} · ${d.date} · ${d.daysLeft} days left',
                    style: TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600, color: T.ink)),
              ),
            const SizedBox(height: 6),
            Text('Everything this week asks for, in one place:',
                style: TextStyle(fontSize: 10.5, color: T.muted)),
            for (final wm in modules)
              for (final t in wm.topics)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('· ${t.name} — ${count(t.questionCount, 'question')}',
                      style: TextStyle(fontSize: 11, color: T.inkSoft)),
                ),
          ],
        ),
      ),
    );
  }

  /// Only the week's questions he answered wrong, in one run.
  Future<void> _reviewWrong() async {
    final ids = <int>[
      for (final wm in modules)
        for (final t in wm.topics) t.id
    ];
    final wrong = await Dao.wrongQuestionIds(ids);
    if (!mounted) return;
    if (wrong.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Nothing wrong in this week yet: answer some of it first.')));
      return;
    }
    AppState.I.practiceWrong(widget.week, 'Week ${widget.week}', wrong);
  }

  /// The end of the week in three lines: what is finished, what is left, and
  /// how long until the next exam.
  Widget _weekReport() {
    final left = _topics - _doneCount;
    final nextDays = examDays.isEmpty ? null : examDays.first.daysLeft;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('THE WEEK SO FAR',
              style: TextStyle(
                  fontSize: 10,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w700,
                  color: T.muted)),
          const SizedBox(height: 6),
          Text('$_doneCount of $_topics topics done',
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w700, color: T.ink)),
          const SizedBox(height: 2),
          Text(
              left == 0
                  ? 'Nothing left in this week.'
                  : '$left ${left == 1 ? 'topic' : 'topics'} still to go.',
              style: TextStyle(fontSize: 11.5, color: T.muted)),
          const SizedBox(height: 2),
          Text(
              nextDays == null
                  ? 'No exam day in this week.'
                  : '$nextDays ${nextDays == 1 ? 'day' : 'days'} to the next exam.',
              style: TextStyle(fontSize: 11.5, color: T.muted)),
        ],
      ),
    );
  }

  Widget _stepper() {
    final back = widget.week > 1;
    final next = widget.week < weeks;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          // The first week has nothing behind it: the way back simply is not
          // there, instead of a dead button reading "Week 0".
          if (back)
            TextButton(
              onPressed: () => AppState.I.openWeek(widget.week - 1),
              child: Text('Week ${widget.week - 1}'),
            )
          else
            const SizedBox(width: 10),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: weeks == 0 ? 0 : widget.week / weeks,
                minHeight: 5,
                backgroundColor: T.borderSoft,
                valueColor: AlwaysStoppedAnimation<Color>(T.indigo),
              ),
            ),
          ),
          if (next)
            TextButton(
              onPressed: () => AppState.I.openWeek(widget.week + 1),
              child: Text('Week ${widget.week + 1}'),
            )
          else
            const SizedBox(width: 10),
        ],
      ),
    );
  }

  Widget _moduleBlock(WeekModule wm) {
    final m = wm.module;
    final done = weekKinds[widget.week] == 'done';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                      color: T.indigoSoft,
                      borderRadius: BorderRadius.circular(5)),
                  child: Text(m.code,
                      style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: T.indigo)),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(m.name,
                          style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: T.ink,
                              height: 1.3)),
                      const SizedBox(height: 2),
                      Text(
                          '${count(wm.totalTopics, 'topic')} in all · ${count(m.questionCount, 'question')}',
                          style: TextStyle(fontSize: 10.5, color: T.muted)),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                      color: wm.spans ? T.indigoSoft : T.greenSoft,
                      borderRadius: BorderRadius.circular(6)),
                  child: Text(
                      wm.spans ? 'Weeks ${m.weekStart}-${m.weekEnd}' : 'This week',
                      style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: wm.spans ? T.indigo : T.green)),
                ),
              ],
            ),
            if (wm.spans) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.fromLTRB(9, 7, 9, 7),
                decoration: BoxDecoration(
                    color: const Color(0xFFFBF3E7),
                    borderRadius: BorderRadius.circular(10)),
                child: Row(
                  children: [
                    for (var i = 1; i <= wm.parts; i++)
                      Expanded(
                        child: Container(
                          height: 6,
                          margin: const EdgeInsets.only(right: 3),
                          decoration: BoxDecoration(
                              color: i == wm.part
                                  ? T.indigo
                                  : const Color(0xFFEADFCC),
                              borderRadius: BorderRadius.circular(99)),
                        ),
                      ),
                    const SizedBox(width: 6),
                    Text(
                        wm.part == 1
                            ? 'Part 1 of ${wm.parts} this week'
                            : 'Part ${wm.part} of ${wm.parts}',
                        style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w600,
                            color: T.indigoDeep)),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 4),
            for (var i = 0; i < wm.topics.length; i++)
              _topicRow(wm.topics[i], i + 1),
            if (wm.spans && wm.nextTopics > 0)
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 4),
                child: Text(
                    wm.part == 1
                        ? 'Part 2, next week: ${count(wm.nextTopics, 'topic')}'
                        : 'Part ${wm.part + 1} next week',
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: T.indigoDeep)),
              )
            else if (wm.spans)
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 4),
                child: Text('The module finishes this week',
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: T.green)),
              ),
            if (!done && wm.part == wm.parts)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => _stretch(wm),
                  child: const Text('Run it over another week'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _topicRow(Topic t, int number) {
    return InkWell(
      onTap: () => AppState.I.openTopicHub(t.id),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: T.indigoSoft, borderRadius: BorderRadius.circular(8)),
              child: Text('$number',
                  style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: T.indigo)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: T.ink)),
                  const SizedBox(height: 1),
                  Text(count(t.questionCount, 'question'),
                      style: TextStyle(fontSize: 10, color: T.muted)),
                ],
              ),
            ),
            if (doneTopics.contains(t.id))
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Pill('Done', color: T.green, bg: T.greenSoft, small: true),
              ),
            Icon(Icons.chevron_right, size: 16, color: T.faint),
          ],
        ),
      ),
    );
  }

  Widget _sessionRow(StudySession s) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final day = s.weekday >= 1 && s.weekday <= 7 ? days[s.weekday - 1] : '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Container(
            width: 34,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(
                color: T.greenSoft, borderRadius: BorderRadius.circular(8)),
            child: Text(day,
                style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: T.green)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${s.start} · ${s.topic}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600, color: T.ink)),
                if ((s.place ?? '').isNotEmpty)
                  Text(s.place!,
                      style: TextStyle(fontSize: 10, color: T.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
