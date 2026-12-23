/// A teaching plan: named plans, each holding a weekly timetable of sessions
/// (day, time, topic, place, university).
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'widgets.dart';

const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

class StudyPlanPage extends StatefulWidget {
  const StudyPlanPage({super.key});

  @override
  State<StudyPlanPage> createState() => _StudyPlanPageState();
}

class _StudyPlanPageState extends State<StudyPlanPage> {
  List<StudyPlan> plans = const [];
  int? planId;
  List<StudySession> sessions = const [];
  List<ExamDay> examDays = const [];
  DateTime? termStart;
  Map<int, String> weekNames = const {};
  Map<int, String> weekStarts = const {};
  int? weekCount;
  bool loading = true;
  String? message;
  Timer? _reminder;
  final Set<int> _notified = {};
  int? _termSeen;

  @override
  void initState() {
    super.initState();
    _termSeen = AppState.I.currentTermId;
    AppState.I.addListener(_onState);
    _load();
    // A session that starts while the app is open announces itself once.
    _reminder = Timer.periodic(const Duration(seconds: 30), (_) => _checkDue());
  }

  @override
  void dispose() {
    _reminder?.cancel();
    AppState.I.removeListener(_onState);
    super.dispose();
  }

  void _onState() {
    // Switching term switches to that term's own table.
    if (AppState.I.currentTermId != _termSeen) {
      _termSeen = AppState.I.currentTermId;
      planId = null;
      sessions = const [];
      _load();
    }
  }

  void _checkDue() {
    if (!mounted || loading) return;
    final now = DateTime.now();
    for (final s in sessions) {
      if (s.done) continue;
      if (s.weekday != now.weekday) continue;
      final startMin = _minutes(s.start);
      final nowMin = now.hour * 60 + now.minute;
      final lead = s.remindMinutes;
      if (nowMin < startMin - lead || nowMin > startMin) continue;
      if (_notified.contains(s.id)) continue;
      _notified.add(s.id);
      final where = [s.place, s.university].where((e) => e != null && e.isNotEmpty).join(' · ');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        duration: const Duration(seconds: 20),
        content: Text('Now: ${s.topic} · ${s.start}–${s.end}${where.isEmpty ? '' : ' · $where'}'),
        action: SnackBarAction(
          label: 'Mark done',
          onPressed: () async {
            await Dao.setSessionDone(s.id, true);
            await _reload();
          },
        ),
      ));
    }
  }

  Future<void> _load() async {
    final list = await Dao.studyPlans();
    var current = planId;
    if (list.isEmpty) {
      await Dao.createStudyPlan('My study plan');
      return _load();
    }
    current ??= list.first.id;
    if (!list.any((p) => p.id == current)) current = list.first.id;
    final rows = await Dao.studySessions(current!);
    final days = await Dao.examDays();
    final termId = AppState.I.currentTermId;
    final header = termId == null ? const <String, String>{} : await Dao.termHeader(termId);
    final start = DateTime.tryParse(header['start_date'] ?? '');
    var wNames = const <int, String>{};
    var wStarts = const <int, String>{};
    int? wCount;
    if (termId != null) {
      wNames = await Dao.weekNames(termId);
      wStarts = await Dao.weekStarts(termId);
      wCount = await Dao.planWeekCount(termId);
    }
    if (!mounted) return;
    setState(() {
      plans = list;
      planId = current;
      sessions = rows;
      examDays = days;
      termStart = start;
      weekNames = wNames;
      weekStarts = wStarts;
      weekCount = wCount;
      loading = false;
    });
  }

  Future<void> _reload() async {
    final rows = await Dao.studySessions(planId!);
    final days = await Dao.examDays();
    if (mounted) {
      setState(() {
        sessions = rows;
        examDays = days;
      });
    }
  }

  Future<void> _addExamDay() async {
    final title = TextEditingController();
    var date = DateTime.now().add(const Duration(days: 7));
    var kind = 'exam';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Exam day'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: title,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'What is it', hintText: 'e.g. Final OB-GYN exam'),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: date,
                          firstDate: DateTime(2024),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) setLocal(() => date = picked);
                      },
                      icon: const Icon(Icons.calendar_month_outlined, size: 16),
                      label: Text('${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}'),
                    ),
                    const SizedBox(width: 12),
                    ChoiceChip(
                      label: const Text('Exam'),
                      selected: kind == 'exam',
                      onSelected: (_) => setLocal(() => kind = 'exam'),
                    ),
                    const SizedBox(width: 6),
                    ChoiceChip(
                      label: const Text('Mock exam'),
                      selected: kind == 'mock',
                      onSelected: (_) => setLocal(() => kind = 'mock'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    final name = title.text.trim();
    if (name.isEmpty) return;
    final iso = '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
    await Dao.addExamDay(title: name, date: iso, kind: kind);
    await _reload();
  }

  Widget _examDaysCard() {
    return AppCard(
      title: 'Exam days',
      subtitle: 'Exams and mock exams in this semester',
      trailing: TextButton.icon(
        onPressed: _addExamDay,
        icon: const Icon(Icons.add, size: 15),
        label: const Text('Add exam day'),
      ),
      child: Column(
        children: [
          for (final d in examDays)
            InkWell(
              onTap: () => _editExamDay(d),
              borderRadius: BorderRadius.circular(10),
              child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: d.isMock ? T.amberSoft : T.indigoSoft,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Column(
                      children: [
                        Text('${d.day?.day ?? ''}',
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: d.isMock ? T.amber : T.indigo)),
                        Text(_monthShort(d.day),
                            style: TextStyle(fontSize: 9.5, color: d.isMock ? T.amber : T.indigo)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(d.title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: T.ink)),
                        Text(
                          '${d.isMock ? 'Mock exam' : 'Exam'} · ${_daysLeftLabel(d.daysLeft)}',
                          style: TextStyle(fontSize: 11.5, color: T.muted),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove',
                    onPressed: () async {
                      await Dao.deleteExamDay(d.id);
                      await _reload();
                    },
                    icon: Icon(Icons.close, size: 16, color: T.muted),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ),
            ),
        ],
      ),
    );
  }

  /// Changes how many weeks the plan shows. The semester start date still
  /// decides the dates; this only adds or drops weeks at the end.
  Future<void> _changeWeekCount(int delta) async {
    final termId = AppState.I.currentTermId;
    if (termId == null) {
      _say('Set the semester start date first.');
      return;
    }
    final current = weekCount ?? (termStart == null ? 16 : 16);
    final next = (current + delta).clamp(1, 60);
    await Dao.setPlanWeekCount(termId, next);
    if (!mounted) return;
    setState(() => weekCount = next);
    _say(delta > 0 ? 'Week $next added.' : 'Week $next removed.');
  }

  Future<void> _editWeek(int weekNo, DateTime startDate) async {
    final termId = AppState.I.currentTermId;
    if (termId == null) return;
    final nameCtrl = TextEditingController(text: weekNames[weekNo] ?? '');
    var date = startDate;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Week $weekNo'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(hintText: 'Name this week, e.g. Cardiology week')),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: Text('Starts ${date.day}/${date.month}/${date.year}')),
                  TextButton(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: date,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) setLocal(() => date = picked);
                    },
                    child: const Text('Change date'),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await Dao.clearWeek(termId, weekNo);
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('Reset this week'),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    final name = nameCtrl.text.trim();
    nameCtrl.dispose();
    if (saved != true) return;
    await Dao.setWeek(termId, weekNo, name: name, startDate: _iso(date));
    if (!mounted) return;
    setState(() {
      weekNames = {...weekNames, weekNo: name};
      weekStarts = {...weekStarts, weekNo: _iso(date)};
    });
    _say('Week $weekNo saved.');
  }

  Future<void> _editExamDay(ExamDay d) async {
    final titleCtrl = TextEditingController(text: d.title);
    var date = d.day ?? DateTime.now();
    var kind = d.kind;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Exam day'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: titleCtrl, decoration: const InputDecoration(hintText: 'Title')),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: Text('${date.day}/${date.month}/${date.year}')),
                  TextButton(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: date,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) setLocal(() => date = picked);
                    },
                    child: const Text('Change date'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: kind,
                items: const [
                  DropdownMenuItem(value: 'exam', child: Text('Exam')),
                  DropdownMenuItem(value: 'mock', child: Text('Mock exam')),
                ],
                onChanged: (v) => setLocal(() => kind = v ?? 'exam'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () async {
                await Dao.deleteExamDay(d.id);
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('Remove'),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    final title = titleCtrl.text.trim();
    titleCtrl.dispose();
    if (ok != true) return;
    if (title.isEmpty) {
      _say('Give the exam day a title.');
      return;
    }
    await Dao.updateExamDay(d.id, title: title, date: _iso(date), kind: kind);
    await _reload();
    _say('Exam day saved.');
  }

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  static String _monthShort(DateTime? d) {
    if (d == null) return '';
    const names = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return names[d.month - 1];
  }

  static String _daysLeftLabel(int days) {
    if (days == 0) return 'today';
    if (days == 1) return 'tomorrow';
    if (days > 1) return 'in $days days';
    return '${-days} days ago';
  }

  StudySession? get _next {
    if (sessions.isEmpty) return null;
    final now = DateTime.now();
    StudySession? best;
    var bestGap = 1 << 30;
    for (final s in sessions) {
      if (s.done) continue;
      var ahead = (s.weekday - now.weekday) % 7;
      final start = _minutes(s.start);
      if (ahead == 0 && start <= now.hour * 60 + now.minute) ahead = 7;
      if (ahead < bestGap) {
        bestGap = ahead;
        best = s;
      }
    }
    return best;
  }

  static int _minutes(String hhmm) {
    final parts = hhmm.split(':');
    return (int.tryParse(parts.first) ?? 0) * 60 + (parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0);
  }

  static String _fmt(String hhmm) => hhmm;

  Future<void> _newPlan() async {
    final name = await _askText('New study plan', 'Plan name', 'e.g. CMS 241 revision');
    if (name == null || name.trim().isEmpty) return;
    await Dao.createStudyPlan(name.trim());
    await _load();
  }

  Future<void> _renamePlan() async {
    final plan = plans.firstWhere((p) => p.id == planId);
    final name = await _askText('Rename plan', 'Plan name', plan.name, initial: plan.name);
    if (name == null || name.trim().isEmpty) return;
    await Dao.renameStudyPlan(plan.id, name.trim());
    await _load();
  }

  Future<void> _deletePlan() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this plan?'),
        content: const Text('The plan and every session in it are removed. Questions and exams are not touched.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Delete', style: TextStyle(color: T.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await Dao.deleteStudyPlan(planId!);
    planId = null;
    await _load();
  }

  Future<String?> _askText(String title, String label, String hint, {String initial = ''}) {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(controller: c, autofocus: true, decoration: InputDecoration(labelText: label, hintText: hint)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Save')),
        ],
      ),
    );
  }

  Future<void> _addSession({StudySession? edit}) async {
    final modules = await Dao.modules_();
    final result = await showDialog<StudySession>(
      context: context,
      builder: (ctx) => _SessionDialog(modules: modules, existing: edit, planId: planId!),
    );
    if (result == null) return;
    await Dao.saveStudySession(result);
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final next = _next;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: 'Study plan',
            subtitle:
                '${AppState.I.currentTerm?.name ?? 'All terms'} · your weekly teaching and revision table for this semester, with the next session always on top',
            actions: [
              FilledButton.icon(
                onPressed: () => _addSession(),
                icon: const Icon(Icons.add, size: 17),
                label: const Text('Add session'),
              ),
            ],
          ),
          Row(
            children: [
              SizedBox(
                width: 260,
                child: DropdownButtonFormField<int>(
                  initialValue: planId,
                  decoration: const InputDecoration(labelText: 'Plan'),
                  items: [for (final p in plans) DropdownMenuItem(value: p.id, child: Text(p.name, style: const TextStyle(fontSize: 13)))],
                  onChanged: (v) async {
                    if (v == null) return;
                    setState(() => planId = v);
                    await _reload();
                  },
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(onPressed: _newPlan, icon: const Icon(Icons.add, size: 16), label: const Text('New plan')),
              const SizedBox(width: 8),
              OutlinedButton.icon(onPressed: _renamePlan, icon: const Icon(Icons.edit_outlined, size: 16), label: const Text('Rename')),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: plans.length > 1 ? _deletePlan : null,
                icon: const Icon(Icons.delete_outline, size: 16),
                label: const Text('Delete plan'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (examDays.isNotEmpty) ...[
            _examDaysCard(),
            const SizedBox(height: 16),
          ],
          if (next != null) _nextCard(next),
          const SizedBox(height: 16),
          _weeksSection(),
          for (var day = 1; day <= 7; day++) _dayCard(day),
        ],
      ),
    );
  }

  /// The term laid out week by week: each week with its real dates, the
  /// sessions that fall in it, and any exam or mock exam day.
  Widget _weeksSection() {
    final start = termStart;
    if (start == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: T.amberSoft, borderRadius: BorderRadius.circular(10)),
          child: Text(
            'Set the semester start date when you create the semester, and the weeks appear here with their dates.',
            style: TextStyle(fontSize: 12.5, color: T.inkSoft, height: 1.5),
          ),
        ),
      );
    }
    final lastExam = examDays.isEmpty ? null : examDays.map((e) => e.day).whereType<DateTime>().fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
    var weeks = 16;
    if (lastExam != null) {
      final span = lastExam.difference(start).inDays;
      weeks = (span / 7).ceil() + 1;
      if (weeks < 4) weeks = 4;
      if (weeks > 40) weeks = 40;
    }
    if (weekCount != null) weeks = weekCount!.clamp(1, 60);
    final cards = <Widget>[];
    for (var w = 1; w <= weeks; w++) {
      final moved = DateTime.tryParse(weekStarts[w] ?? '');
      final weekStart = moved ?? start.add(Duration(days: (w - 1) * 7));
      final weekEnd = weekStart.add(const Duration(days: 6));
      final inWeek = <String>[];
      for (final s in sessions) {
        final offset = (s.weekday - weekStart.weekday) % 7;
        final day = weekStart.add(Duration(days: offset));
        inWeek.add('${_days[s.weekday - 1].substring(0, 3)} ${day.day}/${day.month} · ${s.start}-${s.end} · ${s.topic}');
      }
      final exams = examDays.where((e) {
        final d = e.day;
        return d != null && !d.isBefore(DateTime(weekStart.year, weekStart.month, weekStart.day)) && !d.isAfter(DateTime(weekEnd.year, weekEnd.month, weekEnd.day, 23, 59));
      }).toList();
      cards.add(Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: AppCard(
          title: 'Week $w${(weekNames[w] ?? '').isEmpty ? '' : ' · ${weekNames[w]}'}',
          subtitle: '${weekStart.day}/${weekStart.month} - ${weekEnd.day}/${weekEnd.month}',
          trailing: IconButton(
            tooltip: 'Edit this week',
            onPressed: () => _editWeek(w, weekStart),
            icon: Icon(Icons.edit_outlined, size: 15, color: T.muted),
            visualDensity: VisualDensity.compact,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (inWeek.isEmpty && exams.isEmpty)
                Text('Nothing planned', style: TextStyle(fontSize: 12, color: T.faint)),
              for (final line in inWeek)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Icon(Icons.schedule, size: 14, color: T.indigo),
                      const SizedBox(width: 8),
                      Expanded(child: Text(line, style: TextStyle(fontSize: 12.5, color: T.ink))),
                    ],
                  ),
                ),
              for (final e in exams)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Icon(e.isMock ? Icons.assignment_outlined : Icons.event_note_outlined,
                          size: 14, color: e.isMock ? T.amber : T.red),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text('${e.isMock ? 'Mock exam' : 'Exam'} · ${e.title}',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: T.ink)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ));
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('The semester, week by week',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: T.ink)),
              const Spacer(),
              TextButton.icon(
                onPressed: () => _changeWeekCount(1),
                icon: const Icon(Icons.add, size: 15),
                label: const Text('Add week'),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ...cards,
        ],
      ),
    );
  }

  Widget _nextCard(StudySession s) {
    final now = DateTime.now();
    var ahead = (s.weekday - now.weekday) % 7;
    if (ahead == 0 && _minutes(s.start) <= now.hour * 60 + now.minute) ahead = 7;
    final when = switch (ahead) {
      0 => 'today',
      1 => 'tomorrow',
      _ => _days[s.weekday - 1],
    };
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [T.indigo, T.indigoDeep]),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.schedule, color: Colors.white, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Up next - $when at ${_fmt(s.start)}',
                    style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 3),
                Text(
                  [s.topic, if (s.place != null && s.place!.isNotEmpty) s.place!, if (s.university != null && s.university!.isNotEmpty) s.university!].join(' · '),
                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () async {
              await Dao.setSessionDone(s.id, true);
              await _reload();
            },
            child: const Text('Mark done', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _dayCard(int day) {
    final todays = sessions.where((s) => s.weekday == day).toList()..sort((a, b) => a.start.compareTo(b.start));
    final isToday = DateTime.now().weekday == day;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        title: _days[day - 1],
        subtitle: todays.isEmpty ? 'Nothing planned' : '${todays.length} session${todays.length == 1 ? '' : 's'}',
        trailing: isToday
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(6)),
                child: Text('Today', style: TextStyle(fontSize: 11, color: T.indigo, fontWeight: FontWeight.w700)),
              )
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (todays.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text('No session on ${_days[day - 1].toLowerCase()}.',
                    style: TextStyle(fontSize: 12.5, color: T.muted)),
              ),
            for (final s in todays) _sessionRow(s),
          ],
        ),
      ),
    );
  }

  Widget _sessionRow(StudySession s) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: s.done ? T.greenSoft : const Color(0xFFFBF6EE),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: s.done ? const Color(0xFFCBDCC6) : T.borderSoft),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 108,
            child: Text('${_fmt(s.start)} - ${_fmt(s.end)}',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: T.indigo)),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.topic,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: s.done ? T.muted : T.ink,
                      decoration: s.done ? TextDecoration.lineThrough : null,
                    )),
                if ([s.place, s.university].any((v) => v != null && v.isNotEmpty))
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text([if (s.place!.isNotEmpty) s.place!, if (s.university!.isNotEmpty) s.university!].join(' · '),
                        style: TextStyle(fontSize: 11.5, color: T.muted)),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: s.done ? 'Mark not done' : 'Mark done',
            onPressed: () async {
              await Dao.setSessionDone(s.id, !s.done);
              await _reload();
            },
            icon: Icon(s.done ? Icons.check_circle : Icons.check_circle_outline,
                size: 19, color: s.done ? T.green : T.faint),
          ),
          IconButton(
            tooltip: 'Edit',
            onPressed: () => _addSession(edit: s),
            icon: Icon(Icons.edit_outlined, size: 17, color: T.faint),
          ),
          IconButton(
            tooltip: 'Remove',
            onPressed: () async {
              await Dao.deleteStudySession(s.id);
              await _reload();
            },
            icon: Icon(Icons.delete_outline, size: 17, color: T.faint),
          ),
        ],
      ),
    );
  }
}

class _SessionDialog extends StatefulWidget {
  final List<Module> modules;
  final StudySession? existing;
  final int planId;
  const _SessionDialog({required this.modules, required this.planId, this.existing});

  @override
  State<_SessionDialog> createState() => _SessionDialogState();
}

class _SessionDialogState extends State<_SessionDialog> {
  late int weekday = widget.existing?.weekday ?? DateTime.now().weekday;
  late final _start = TextEditingController(text: widget.existing?.start ?? '18:00');
  late final _end = TextEditingController(text: widget.existing?.end ?? '19:30');
  late final _topic = TextEditingController(text: widget.existing?.topic ?? '');
  late final _place = TextEditingController(text: widget.existing?.place ?? '');
  late final _university = TextEditingController(text: widget.existing?.university ?? '');
  int? moduleId;

  @override
  void initState() {
    super.initState();
    moduleId = widget.existing?.moduleId;
  }

  static String? _bad(String v) {
    final m = RegExp(r'^([01]?\d|2[0-3]):[0-5]\d$').hasMatch(v.trim());
    return m ? null : 'Use HH:MM, e.g. 18:00';
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.existing == null ? 'Add a session' : 'Edit the session'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButtonFormField<int>(
                initialValue: weekday,
                decoration: const InputDecoration(labelText: 'Day'),
                items: [for (var d = 1; d <= 7; d++) DropdownMenuItem(value: d, child: Text(_days[d - 1], style: const TextStyle(fontSize: 13)))],
                onChanged: (v) => setState(() => weekday = v ?? weekday),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: TextField(controller: _start, decoration: const InputDecoration(labelText: 'From', hintText: '18:00'))),
                  const SizedBox(width: 12),
                  Expanded(child: TextField(controller: _end, decoration: const InputDecoration(labelText: 'To', hintText: '19:30'))),
                ],
              ),
              const SizedBox(height: 12),
              TextField(controller: _topic, decoration: const InputDecoration(labelText: 'Topic', hintText: 'e.g. Antenatal care')),
              const SizedBox(height: 12),
              TextField(controller: _place, decoration: const InputDecoration(labelText: 'Place', hintText: 'e.g. Lecture hall B')),
              const SizedBox(height: 12),
              TextField(controller: _university, decoration: const InputDecoration(labelText: 'University', hintText: 'e.g. Mansoura University')),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: moduleId,
                decoration: const InputDecoration(labelText: 'Module (optional)'),
                items: [
                  const DropdownMenuItem<int>(value: null, child: Text('None', style: TextStyle(fontSize: 13))),
                  for (final m in widget.modules)
                    DropdownMenuItem(value: m.id, child: Text('${m.code} - ${m.name}', style: const TextStyle(fontSize: 13))),
                ],
                onChanged: (v) => setState(() => moduleId = v),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (_topic.text.trim().isEmpty) return;
            if (_bad(_start.text) != null || _bad(_end.text) != null) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Times look wrong. Use HH:MM, e.g. 18:00.')));
              return;
            }
            Navigator.pop(
              context,
              StudySession(
                id: widget.existing?.id ?? 0,
                planId: widget.planId,
                weekday: weekday,
                start: _start.text.trim(),
                end: _end.text.trim(),
                topic: _topic.text.trim(),
                place: _place.text.trim().isEmpty ? null : _place.text.trim(),
                university: _university.text.trim().isEmpty ? null : _university.text.trim(),
                moduleId: moduleId,
                done: widget.existing?.done ?? false,
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
