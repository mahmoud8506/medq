import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'dart:convert';

import '../db/dao.dart';
import '../ics.dart';
import '../material_store.dart';
import '../models.dart';
import '../notifications.dart';
import '../state.dart';
import '../theme.dart';
import 'material_viewer.dart';
import 'save_file.dart';
import 'widgets.dart';

const _dayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// The term page: everything that belongs to one term in one place, with the
/// teaching schedule laid out week by week and edited from here.
class TermPage extends StatefulWidget {
  const TermPage({super.key, this.planOnly = false});

  /// True when the page is opened as the Plan tab: the teaching schedule
  /// fills the screen and the term's files stay on the term page.
  final bool planOnly;

  @override
  State<TermPage> createState() => _TermPageState();
}

class _TermPageState extends State<TermPage> {
  Map<String, String> header = const {};
  List<Map<String, Object?>> files = const [];
  List<StudySession> sessions = const [];
  List<ExamDay> examDays = const [];
  Map<int, String> weekNames = const {};
  List<Module> modules = const [];
  Map<int, List<Topic>> topicsByModule = const {};
  Map<int, int> blueprint = const {};
  List<ExamRow> papers = const [];
  int? planId;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final termId = AppState.I.currentTermId;
    if (termId == null) {
      if (mounted) setState(() => loading = false);
      return;
    }
    final h = await Dao.termHeader(termId);
    final f = await Dao.termFiles(termId);
    final plans = await Dao.studyPlans();
    int? plan = plans.isEmpty ? null : plans.first.id;
    if (plan == null) {
      plan = await Dao.createStudyPlan('${AppState.I.currentTerm?.name ?? 'Term'} timetable');
      AppState.I.refresh();
    }
    final s = await Dao.studySessions(plan);
    final mods = await Dao.modules_();
    final byModule = <int, List<Topic>>{};
    for (final m in mods) {
      byModule[m.id] = await Dao.topics(m.id);
    }
    final bp = await Dao.blueprintTargets(termId);
    final paperRows = await Dao.exams();
    final days = await Dao.examDays();
    final names = await Dao.weekNames(termId);
    if (!mounted) return;
    setState(() {
      header = h;
      files = f;
      weekNames = names;
      modules = mods;
      topicsByModule = byModule;
      blueprint = bp;
      papers = paperRows;
      planId = plan;
      sessions = s;
      examDays = days;
      loading = false;
    });
    // Every reminder is rebuilt from the schedule as it stands now.
    try {
      await Reminders.resync(s, termName: AppState.I.currentTerm?.name);
    } catch (_) {
      // Reminders are a bonus; a failure there never breaks the page.
    }
  }

  DateTime? get _start => DateTime.tryParse(header['start_date'] ?? '');

  String _d(DateTime d) => '${d.day}/${d.month}';

  String _iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // ------------------------------------------------------------- course spec

  Future<void> _uploadSpec() async {
    final termId = AppState.I.currentTermId;
    if (termId == null) return;
    final picked = await FilePicker.pickFiles(type: FileType.any);
    for (final f in picked) {
      final Uint8List bytes = await f.readAsBytes();
      if (bytes.isEmpty) continue;
      final path = await storeMaterialFile(f.name, bytes,
          moduleName: AppState.I.currentTerm?.name ?? 'Semester', topicName: 'Course specification');
      // A copy in the phone's own MedQ folder too, so the semester's documents can
      // be opened from a file manager without going through the app.
      try {
        await saveBytes(f.name, bytes, folders: [AppState.I.currentTerm?.name ?? 'Semester', 'Course specifications']);
      } catch (_) {}
      await Dao.addTermFile(
        termId: termId,
        title: f.name.replaceAll(RegExp(r'\.[^.]+$'), ''),
        filename: f.name,
        mimeType: 'application/pdf',
        bytes: bytes,
        filePath: path,
      );
    }
    await _load();
  }

  Future<void> _openSpec(Map<String, Object?> f) async {
    final bytes = await Dao.termFileBytes(f['id'] as int);
    if (!mounted) return;
    if (bytes != null && bytes.isNotEmpty) {
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => MaterialViewerPage(
          title: '${f['title'] ?? 'File'}',
          filename: f['filename'] as String?,
          mimeType: (f['mime_type'] as String?) ?? 'application/pdf',
          bytes: Uint8List.fromList(bytes),
        ),
      ));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('This file is not stored inside the app.')));
  }

  Widget _specCard() {
    return AppCard(
      title: 'Course specification',
      subtitle: 'Files that belong to this semester',
      trailing: TextButton.icon(
        onPressed: _uploadSpec,
        icon: const Icon(Icons.upload_file, size: 15),
        label: const Text('Upload'),
      ),
      child: files.isEmpty
          ? Text('Attach the course specification and any semester-level document here.',
              style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.5))
          : Column(
              children: [
                for (final f in files)
                  InkWell(
                    onTap: () => _openSpec(f),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          Icon(Icons.description_outlined, size: 16, color: T.indigo),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text('${f['filename'] ?? f['title']}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12.5, color: T.ink)),
                          ),
                          IconButton(
                            tooltip: 'Remove',
                            onPressed: () async {
                              await Dao.deleteTermFile(f['id'] as int);
                              await _load();
                            },
                            icon: Icon(Icons.close, size: 15, color: T.muted),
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

  // --------------------------------------------------------------- schedule

  // ------------------------------------------------------------ blueprint

  /// The term's blueprint: how many questions each topic is expected to carry.
  Widget _blueprintCard() {
    final termId = AppState.I.currentTermId;
    final total = blueprint.values.fold<int>(0, (a, b) => a + b);
    final rows = <Widget>[];
    for (final m in modules) {
      var count = 0;
      var topics = 0;
      for (final t in topicsByModule[m.id] ?? const <Topic>[]) {
        final c = blueprint[t.id] ?? 0;
        if (c > 0) {
          count += c;
          topics++;
        }
      }
      if (count == 0) continue;
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Expanded(child: Text(m.name, style: TextStyle(fontSize: 12.5, color: T.ink))),
          Text('$topics topics · $count questions', style: TextStyle(fontSize: 11.5, color: T.muted)),
        ]),
      ));
    }
    return AppCard(
      title: 'Blueprint',
      subtitle: blueprint.isEmpty
          ? 'How many questions the semester asks for, per topic'
          : '${blueprint.length} topics · $total questions',
      trailing: TextButton(
        onPressed: () {
          if (termId == null) return;
          AppState.I.go(4);
        },
        child: const Text('Exams'),
      ),
      child: blueprint.isEmpty
          ? Text(
              'No blueprint yet. Open an exam, press Fill from blueprint, and the counts you set are kept for this semester.',
              style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.5),
            )
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
    );
  }

  // -------------------------------------------------------------- modules

  /// The term's modules, each one folding open to its topics.
  Widget _modulesCard() {
    if (modules.isEmpty) {
      return AppCard(
        title: 'Modules',
        subtitle: 'Modules and their topics',
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('No modules in this semester yet.', style: TextStyle(fontSize: 12.5, color: T.muted)),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: () => AppState.I.go(1), child: const Text('Modules')),
        ]),
      );
    }
    return AppCard(
      title: 'Modules',
      subtitle: '${modules.length} modules · tap one to see its topics',
      child: Column(
        children: [
          for (final m in modules)
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(left: 6, bottom: 8),
                title: Text(m.name, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: T.ink)),
                subtitle: Text('${m.code} · ${m.topicCount} topics · ${m.questionCount} questions',
                    style: TextStyle(fontSize: 11.5, color: T.muted)),
                children: [
                  for (final t in topicsByModule[m.id] ?? const <Topic>[])
                    ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.only(left: 8, right: 4),
                      title: Text(t.name, style: TextStyle(fontSize: 12.5, color: T.inkSoft)),
                      subtitle: Text('${t.questionCount} questions', style: TextStyle(fontSize: 11, color: T.muted)),
                      trailing: Icon(Icons.chevron_right, size: 16, color: T.faint),
                      onTap: () {
                        AppState.I.closeTermPage();
                        AppState.I.openTopic(t.id);
                      },
                    ),
                  if ((topicsByModule[m.id] ?? const <Topic>[]).isEmpty)
                    Padding(
                      padding: EdgeInsets.only(left: 8, bottom: 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text('No topics yet', style: TextStyle(fontSize: 11.5, color: T.faint)),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // --------------------------------------------------------- exam days

  Widget _examDaysCard({required bool mock}) {
    final days = examDays.where((e) => e.isMock == mock).toList()
      ..sort((a, b) => (a.day ?? DateTime(2100)).compareTo(b.day ?? DateTime(2100)));
    final list = papers.where((e) => e.isMock == mock).toList();
    final empty = days.isEmpty && list.isEmpty;
    return AppCard(
      title: mock ? 'Mock exam' : 'Exam',
      subtitle: mock ? 'Days and papers for this semester' : 'Days and papers for this semester',
      trailing: TextButton(onPressed: () => AppState.I.go(4), child: const Text('Exams')),
      child: empty
          ? Text(
              mock
                  ? 'No mock exam yet. Mark an exam as a mock in the exam editor, or add a mock exam day in the study plan.'
                  : 'No exam yet. Build one in Exams, or add an exam day in the study plan.',
              style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.5),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final e in days)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(children: [
                      Icon(e.isMock ? Icons.science_outlined : Icons.event_outlined, size: 15, color: e.isMock ? T.amber : T.indigo),
                      const SizedBox(width: 8),
                      Expanded(child: Text(e.title, style: TextStyle(fontSize: 12.5, color: T.ink))),
                      Text(e.day == null ? 'Day' : 'Day · ${_d(e.day!)}', style: TextStyle(fontSize: 11.5, color: T.muted)),
                    ]),
                  ),
                for (final e in list)
                  InkWell(
                    onTap: () {
                      AppState.I.closeTermPage();
                      AppState.I.openExam(e.id);
                    },
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 6, top: 2),
                      child: Row(children: [
                        Icon(Icons.description_outlined, size: 15, color: T.indigo),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text('${e.title} · Form ${e.form}',
                              style: TextStyle(fontSize: 12.5, color: T.indigo)),
                        ),
                        Text('${e.questionCount} questions · open', style: TextStyle(fontSize: 11.5, color: T.muted)),
                      ]),
                    ),
                  ),
              ],
            ),
    );
  }

  Future<void> _addSession(DateTime weekStart) async {
    final plan = planId;
    if (plan == null) return;
    final topic = TextEditingController();
    final place = TextEditingController();
    final start = TextEditingController(text: '10:00');
    final end = TextEditingController(text: '11:00');
    var date = weekStart;
    int? moduleId;
    var remind = 30;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Session'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<int>(
                    initialValue: moduleId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Module'),
                    items: [for (final m in modules) DropdownMenuItem(value: m.id, child: Text('${m.code} · ${m.name}'))],
                    onChanged: (v) => setLocal(() => moduleId = v),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: topic,
                    autofocus: true,
                    decoration: const InputDecoration(labelText: 'Topic', hintText: 'e.g. Antenatal care lecture'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: start,
                          decoration: const InputDecoration(labelText: 'From', hintText: '10:00'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: end,
                          decoration: const InputDecoration(labelText: 'To', hintText: '11:00'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(controller: place, decoration: const InputDecoration(labelText: 'Place (optional)')),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text('Day', style: TextStyle(fontSize: 12.5, color: T.muted)),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: date,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2040),
                          );
                          if (picked != null) setLocal(() => date = picked);
                        },
                        icon: const Icon(Icons.calendar_month_outlined, size: 16),
                        label: Text('${_dayNames[date.weekday - 1]} ${_d(date)}'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    initialValue: remind,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Reminder'),
                    items: const [
                      DropdownMenuItem(value: 0, child: Text('No reminder')),
                      DropdownMenuItem(value: 10, child: Text('10 minutes before')),
                      DropdownMenuItem(value: 30, child: Text('30 minutes before')),
                      DropdownMenuItem(value: 60, child: Text('1 hour before')),
                      DropdownMenuItem(value: 1440, child: Text('1 day before')),
                    ],
                    onChanged: (v) => setLocal(() => remind = v ?? 0),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add session')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (topic.text.trim().isEmpty) return;
    if (remind > 0) await _askForReminderPermission();
    await Dao.saveStudySession(StudySession(
      id: 0,
      planId: plan,
      weekday: date.weekday,
      start: start.text.trim(),
      end: end.text.trim(),
      topic: topic.text.trim(),
      place: place.text.trim().isEmpty ? null : place.text.trim(),
      moduleId: moduleId,
      date: _iso(date),
      remindMinutes: remind,
    ));
    await _load();
  }

  /// Said in plain words before the phone's own prompt: why MedQ wants to post
  /// notifications and to use exact alarms.
  Future<void> _askForReminderPermission() async {
    if (!Reminders.supported) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Let the reminder reach you'),
        content: const Text(
          'MedQ will show a notification for this lesson, even while the app is closed. '
          'The phone will ask for two things: permission to show notifications, and permission to use exact alarms so the reminder is not late.',
          style: TextStyle(fontSize: 13, height: 1.5),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not now')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Allow')),
        ],
      ),
    );
    if (go == true) await Reminders.askPermission();
  }

  Future<void> _deleteSession(StudySession s) async {
    await Dao.deleteStudySession(s.id);
    await _load();
  }

  List<StudySession> _sessionsIn(DateTime weekStart) {
    final weekEnd = weekStart.add(const Duration(days: 6));
    final out = <StudySession>[];
    for (final s in sessions) {
      final d = s.date == null ? null : DateTime.tryParse(s.date!);
      if (d != null) {
        if (!d.isBefore(DateTime(weekStart.year, weekStart.month, weekStart.day)) &&
            !d.isAfter(DateTime(weekEnd.year, weekEnd.month, weekEnd.day, 23, 59))) {
          out.add(s);
        }
      } else {
        out.add(s);
      }
    }
    return out;
  }

  DateTime _sessionDate(StudySession s, DateTime weekStart) {
    final d = s.date == null ? null : DateTime.tryParse(s.date!);
    if (d != null) return d;
    final offset = (s.weekday - weekStart.weekday) % 7;
    return weekStart.add(Duration(days: offset));
  }

  Widget _schedule() {
    final start = _start;
    if (start == null) {
      return AppCard(
        title: 'Teaching schedule',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Set the semester start date in Semester settings, and the schedule appears here week by week.',
              style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.5),
            ),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: _editTerm, child: const Text('Semester settings')),
          ],
        ),
      );
    }
    final lastExam = examDays.isEmpty
        ? null
        : examDays.map((e) => e.day).whereType<DateTime>().fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
    var weeks = 16;
    if (lastExam != null) {
      final span = lastExam.difference(start).inDays;
      weeks = (span / 7).ceil() + 1;
      if (weeks < 4) weeks = 4;
      if (weeks > 40) weeks = 40;
    }
    final cards = <Widget>[];
    for (var w = 1; w <= weeks; w++) {
      final weekStart = start.add(Duration(days: (w - 1) * 7));
      final weekEnd = weekStart.add(const Duration(days: 6));
      final inWeek = _sessionsIn(weekStart)..sort((a, b) => _sessionDate(a, weekStart).compareTo(_sessionDate(b, weekStart)));
      final exams = examDays.where((e) {
        final d = e.day;
        return d != null &&
            !d.isBefore(DateTime(weekStart.year, weekStart.month, weekStart.day)) &&
            !d.isAfter(DateTime(weekEnd.year, weekEnd.month, weekEnd.day, 23, 59));
      }).toList();
      cards.add(Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: AppCard(
          title: (weekNames[w] ?? '').isEmpty ? 'Week $w' : 'Week $w · ${weekNames[w]}',
          subtitle: '${_d(weekStart)} - ${weekEnd.day}/${_months[weekEnd.month - 1]}',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton.icon(
                onPressed: () => _renameWeek(w),
                icon: const Icon(Icons.edit_outlined, size: 15),
                label: const Text('Name'),
              ),
              TextButton.icon(
                onPressed: () => _addSession(weekStart),
                icon: const Icon(Icons.add, size: 15),
                label: const Text('Session'),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (inWeek.isEmpty && exams.isEmpty)
                Text('Nothing planned', style: TextStyle(fontSize: 12, color: T.faint)),
              for (final s in inWeek)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Icon(Icons.schedule, size: 14, color: T.indigo),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${_dayNames[_sessionDate(s, weekStart).weekday - 1].substring(0, 3)} ${_d(_sessionDate(s, weekStart))} · ${s.start}-${s.end} · ${s.topic}${(s.place ?? '').isEmpty ? '' : ' · ${s.place}'}',
                          style: TextStyle(fontSize: 12.5, color: T.ink),
                        ),
                      ),
                      if (s.date != null)
                        IconButton(
                          tooltip: 'Remove',
                          onPressed: () => _deleteSession(s),
                          icon: Icon(Icons.close, size: 14, color: T.faint),
                          visualDensity: VisualDensity.compact,
                        ),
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
    return AppCard(
      title: 'Teaching schedule',
      subtitle: 'The semester week by week, with its sessions and exam days',
      child: Column(children: cards),
    );
  }

  Future<void> _renameWeek(int weekNo) async {
    final termId = AppState.I.currentTermId;
    if (termId == null) return;
    final c = TextEditingController(text: weekNames[weekNo] ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Name week $weekNo'),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Week name', hintText: 'e.g. Hypertension week'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Save')),
        ],
      ),
    );
    if (name == null) return;
    await Dao.setWeekName(termId, weekNo, name);
    await _load();
  }

  /// The whole schedule as a calendar file: every dated session and every exam
  /// day, each with its own reminder.
  Future<void> _exportCalendar() async {
    final term = AppState.I.currentTerm;
    final events = <IcsEvent>[];
    for (final s in sessions) {
      final d = s.date == null ? null : DateTime.tryParse(s.date!);
      if (d == null) continue;
      final from = _at(d, s.start);
      final to = _at(d, s.end);
      events.add(IcsEvent(
        title: s.topic,
        start: from,
        end: to.isAfter(from) ? to : from.add(const Duration(hours: 1)),
        place: s.place,
        description: term == null ? null : term.name,
        remindMinutes: s.remindMinutes,
      ));
    }
    for (final e in examDays) {
      final d = e.day;
      if (d == null) continue;
      events.add(IcsEvent(
        title: '${e.isMock ? 'Mock exam' : 'Exam'} · ${e.title}',
        start: DateTime(d.year, d.month, d.day, 9),
        end: DateTime(d.year, d.month, d.day, 11),
        description: term == null ? null : term.name,
        remindMinutes: 1440,
      ));
    }
    if (events.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add dated sessions first, then the calendar file has something to carry.')),
      );
      return;
    }
    final bytes = utf8.encode(buildIcs(events, calendarName: '${term?.name ?? 'MedQ'} schedule'));
    final saved = await saveBytes('${term?.name ?? 'MedQ'} schedule.ics', Uint8List.fromList(bytes));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Calendar file saved to $saved')));
  }

  DateTime _at(DateTime day, String hhmm) {
    final parts = hhmm.split(':');
    final h = int.tryParse(parts.first) ?? 9;
    final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return DateTime(day.year, day.month, day.day, h, m);
  }

  // ---------------------------------------------------------- term settings

  Future<void> _editTerm() async {
    final termId = AppState.I.currentTermId;
    if (termId == null) return;
    final name = TextEditingController(text: AppState.I.currentTerm?.name ?? '');
    final university = TextEditingController(text: header['university'] ?? '');
    final faculty = TextEditingController(text: header['faculty'] ?? '');
    final department = TextEditingController(text: header['department'] ?? '');
    final year = TextEditingController(text: header['year'] ?? '');
    final code = TextEditingController(text: header['code'] ?? '');
    var startDate = _start ?? DateTime.now();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Semester settings'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(controller: name, decoration: const InputDecoration(labelText: 'Semester name')),
                  const SizedBox(height: 12),
                  TextField(controller: university, decoration: const InputDecoration(labelText: 'University')),
                  const SizedBox(height: 12),
                  TextField(controller: faculty, decoration: const InputDecoration(labelText: 'Faculty')),
                  const SizedBox(height: 12),
                  TextField(controller: department, decoration: const InputDecoration(labelText: 'Department')),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: TextField(controller: year, decoration: const InputDecoration(labelText: 'Year'))),
                      const SizedBox(width: 12),
                      Expanded(child: TextField(controller: code, decoration: const InputDecoration(labelText: 'Semester code'))),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text('Semester starts', style: TextStyle(fontSize: 12.5, color: T.muted)),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: startDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2040),
                          );
                          if (picked != null) setLocal(() => startDate = picked);
                        },
                        icon: const Icon(Icons.calendar_month_outlined, size: 16),
                        label: Text(_iso(startDate)),
                      ),
                    ],
                  ),
                ],
              ),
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
    if (name.text.trim().isNotEmpty) await Dao.renameTerm(termId, name.text.trim());
    await Dao.setTermHeader(termId,
        university: university.text.trim(),
        faculty: faculty.text.trim(),
        department: department.text.trim(),
        year: year.text.trim(),
        code: code.text.trim());
    await Dao.setTermStart(termId, _iso(startDate));
    await AppState.I.loadTerms();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final term = AppState.I.currentTerm;
    if (loading) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.5)),
              const SizedBox(height: 14),
              Text('Loading the plan…', style: TextStyle(fontSize: 12.5, color: T.muted)),
            ],
          ),
        ),
      );
    }
    if (term == null) {
      return Center(
        child: EmptyState(
          icon: Icons.calendar_month_outlined,
          title: 'No semester yet',
          message: 'Create a semester first, then its schedule and files live here.',
          action: OutlinedButton(onPressed: () => AppState.I.go(1), child: const Text('Back to modules')),
        ),
      );
    }
    final subtitle = [
      if ((header['university'] ?? '').isNotEmpty) header['university']!,
      if ((header['faculty'] ?? '').isNotEmpty) header['faculty']!,
      if ((header['department'] ?? '').isNotEmpty) header['department']!,
      if ((header['year'] ?? '').isNotEmpty) 'Year ${header['year']}',
      if ((header['code'] ?? '').isNotEmpty) 'Semester ${header['code']}',
    ].join(' · ');
    if (widget.planOnly) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: 'Plan',
              subtitle: 'Teaching schedule · ${term.name}',
              actions: [
                OutlinedButton.icon(
                  onPressed: _exportCalendar,
                  icon: const Icon(Icons.event_available_outlined, size: 16),
                  label: const Text('Export to calendar'),
                ),
                OutlinedButton.icon(
                  onPressed: _editTerm,
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Semester settings'),
                ),
              ],
            ),
            _schedule(),
          ],
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => AppState.I.closeTermPage(),
              icon: const Icon(Icons.arrow_back, size: 16),
              label: const Text('Modules'),
            ),
          ),
          PageHeader(
            title: term.name,
            subtitle: subtitle.isEmpty ? 'Semester page' : subtitle,
            actions: [
              OutlinedButton.icon(
                onPressed: _exportCalendar,
                icon: const Icon(Icons.event_available_outlined, size: 16),
                label: const Text('Export to calendar'),
              ),
              OutlinedButton.icon(
                onPressed: _editTerm,
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Semester settings'),
              ),
            ],
          ),
          _specCard(),
          const SizedBox(height: 14),
          _blueprintCard(),
          const SizedBox(height: 14),
          _schedule(),
          const SizedBox(height: 14),
          _modulesCard(),
          const SizedBox(height: 14),
          _examDaysCard(mock: true),
          const SizedBox(height: 14),
          _examDaysCard(mock: false),
        ],
      ),
    );
  }
}
