import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'dart:convert';

import '../db/dao.dart';
import '../ics.dart';
import '../material_store.dart';
import '../models.dart';
import '../notifications.dart';
import '../pdf.dart';
import '../state.dart';
import '../theme.dart';
import 'material_viewer.dart';
import 'save_file.dart';
import 'timetable.dart';
import 'medq_dialog.dart';
import 'session_form.dart';
import 'widgets.dart';
import 'system.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../print_view.dart';
import 'export_actions.dart';

const _dayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday'
];
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec'
];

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
  Map<int, String> weekKinds = const {};
  List<ClassGroup> classGroups = const [];
  List<Module> modules = const [];
  Map<int, List<Topic>> topicsByModule = const {};
  Map<int, int> blueprint = const {};
  List<ExamRow> papers = const [];
  int? planId;

  /// How long the plan is: the timetable reads the same number, so a week added
  /// to the plan shows up here and a week added here shows up in the plan.
  int? plannedWeeks;
  List<StudyPlan> plans = const [];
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
    var planList = await Dao.studyPlans();
    int? plan = planList.any((p) => p.id == planId)
        ? planId
        : (planList.isEmpty ? null : planList.first.id);
    if (plan == null) {
      plan = await Dao.createStudyPlan(
          '${AppState.I.currentTerm?.name ?? 'Term'} timetable');
      AppState.I.refresh();
      planList = await Dao.studyPlans();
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
    final kinds = await Dao.weekKinds(termId);
    final planned = await Dao.planWeekCount(termId);
    final groups = await Dao.classGroups(termId);
    if (!mounted) return;
    setState(() {
      header = h;
      files = f;
      weekNames = names;
      weekKinds = kinds;
      plannedWeeks = planned;
      classGroups = groups;
      modules = mods;
      topicsByModule = byModule;
      blueprint = bp;
      papers = paperRows;
      planId = plan;
      plans = planList;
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

  String _iso(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  // ------------------------------------------------------------- course spec

  Future<void> _uploadSpec() async {
    final termId = AppState.I.currentTermId;
    if (termId == null) return;
    final picked = await FilePicker.pickFiles(type: FileType.any);
    for (final f in picked) {
      final Uint8List bytes = await f.readAsBytes();
      if (bytes.isEmpty) continue;
      final path = await storeMaterialFile(f.name, bytes,
          moduleName: AppState.I.currentTerm?.name ?? 'Semester',
          topicName: 'Course specification');
      // A copy in the phone's own MedQ folder too, so the semester's documents can
      // be opened from a file manager without going through the app.
      try {
        await saveBytes(f.name, bytes, folders: [
          AppState.I.currentTerm?.name ?? 'Semester',
          'Course specifications'
        ]);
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
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('This file is not stored inside the app.')));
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
          ? Text(
              'Attach the course specification and any semester-level document here.',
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
                          Icon(Icons.description_outlined,
                              size: 16, color: T.indigo),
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
          Expanded(
              child:
                  Text(m.name, style: TextStyle(fontSize: 12.5, color: T.ink))),
          Text('$topics topics · $count questions',
              style: TextStyle(fontSize: 11.5, color: T.muted)),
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
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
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
          Text('No modules in this semester yet.',
              style: TextStyle(fontSize: 12.5, color: T.muted)),
          const SizedBox(height: 8),
          OutlinedButton(
              onPressed: () => AppState.I.go(1), child: const Text('Modules')),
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
              data:
                  Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(left: 6, bottom: 8),
                title: Text(m.name,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: T.ink)),
                subtitle: Text(
                    '${m.code} · ${m.topicCount} topics · ${m.questionCount} questions',
                    style: TextStyle(fontSize: 11.5, color: T.muted)),
                children: [
                  for (final t in topicsByModule[m.id] ?? const <Topic>[])
                    ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.only(left: 8, right: 4),
                      title: Text(t.name,
                          style: TextStyle(fontSize: 12.5, color: T.inkSoft)),
                      subtitle: Text('${t.questionCount} questions',
                          style: TextStyle(fontSize: 11, color: T.muted)),
                      trailing:
                          Icon(Icons.chevron_right, size: 16, color: T.faint),
                      onTap: () {
                        AppState.I.openTopic(t.id);
                      },
                    ),
                  if ((topicsByModule[m.id] ?? const <Topic>[]).isEmpty)
                    Padding(
                      padding: EdgeInsets.only(left: 8, bottom: 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text('No topics yet',
                            style: TextStyle(fontSize: 11.5, color: T.faint)),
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
      ..sort((a, b) =>
          (a.day ?? DateTime(2100)).compareTo(b.day ?? DateTime(2100)));
    final list = papers.where((e) => e.isMock == mock).toList();
    final empty = days.isEmpty && list.isEmpty;
    return AppCard(
      title: mock ? 'Mock exam' : 'Exam',
      subtitle: mock
          ? 'Days and papers for this semester'
          : 'Days and papers for this semester',
      trailing: TextButton(
          onPressed: () => AppState.I.go(4), child: const Text('Exams')),
      child: empty
          ? Text(
              mock
                  ? 'No mock exam yet. Mark an exam as a mock in the exam editor, or add a mock exam day on the Schedule page.'
                  : 'No exam yet. Build one in Exams, or add an exam day on the Schedule page.',
              style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.5),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final e in days)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(children: [
                      Icon(
                          e.isMock
                              ? Icons.science_outlined
                              : Icons.event_outlined,
                          size: 15,
                          color: e.isMock ? T.amber : T.indigo),
                      const SizedBox(width: 8),
                      Expanded(
                          child: Text(e.title,
                              style: TextStyle(fontSize: 12.5, color: T.ink))),
                      Text(e.day == null ? 'Day' : 'Day · ${_d(e.day!)}',
                          style: TextStyle(fontSize: 11.5, color: T.muted)),
                    ]),
                  ),
                for (final e in list)
                  InkWell(
                    onTap: () {
                      AppState.I.openExam(e.id);
                    },
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 6, top: 2),
                      child: Row(children: [
                        Icon(Icons.description_outlined,
                            size: 15, color: T.indigo),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text('${e.title} · Form ${e.form}',
                              style:
                                  TextStyle(fontSize: 12.5, color: T.indigo)),
                        ),
                        Text('${e.questionCount} questions · open',
                            style: TextStyle(fontSize: 11.5, color: T.muted)),
                      ]),
                    ),
                  ),
              ],
            ),
    );
  }

  /// One hour after "HH:MM", for the default end time of a new session.
  static String _plusHour(String hhmm) {
    final parts = hhmm.split(':');
    final h = (int.tryParse(parts.first) ?? 10) + 1;
    final m = parts.length > 1 ? parts[1] : '00';
    return '${h.toString().padLeft(2, '0')}:$m';
  }

  Future<void> _addSession(DateTime day, [String? from]) async {
    final plan = planId;
    if (plan == null) return;
    final mods = await Dao.modules_();
    final topics = <Topic>[];
    final codes = <int, String>{};
    for (final m in mods) {
      codes[m.id] = m.code;
      topics.addAll(await Dao.topics(m.id));
    }
    if (!mounted) return;
    final made = await SessionDialog.show(
      context,
      planId: plan,
      groups: classGroups,
      topics: topics,
      moduleCodes: codes,
      day: day,
      initialStart: from,
    );
    if (made == null) return;
    await Dao.saveStudySession(made);
    await _load();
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
        if (!d.isBefore(
                DateTime(weekStart.year, weekStart.month, weekStart.day)) &&
            !d.isAfter(
                DateTime(weekEnd.year, weekEnd.month, weekEnd.day, 23, 59))) {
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
    final termId = AppState.I.currentTermId;
    final plan = planId;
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
            OutlinedButton(
                onPressed: _editTerm, child: const Text('Semester settings')),
          ],
        ),
      );
    }
    if (termId == null || plan == null) return const SizedBox.shrink();
    return TimetableSection(
      termId: termId,
      planId: plan,
      start: start,
      sessions: sessions,
      weekNames: weekNames,
      weekKinds: weekKinds,
      plannedWeeks: plannedWeeks,
      examDays: examDays,
      modules: modules,
      groups: classGroups,
      topicsByModule: topicsByModule,
      onAddSession: _addSession,
      onReload: _load,
    );
  }

  Future<void> _renameWeek(int weekNo) async {
    final termId = AppState.I.currentTermId;
    if (termId == null) return;
    final c = TextEditingController(text: weekNames[weekNo] ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: Text('Name week $weekNo'),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(
              labelText: 'Week name', hintText: 'e.g. Hypertension week'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, c.text),
              child: const Text('Save')),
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
        const SnackBar(
            content: Text(
                'Add dated sessions first, then the calendar file has something to carry.')),
      );
      return;
    }
    final bytes = utf8.encode(
        buildIcs(events, calendarName: '${term?.name ?? 'MedQ'} schedule'));
    final saved = await saveBytes(
        '${term?.name ?? 'MedQ'} schedule.ics', Uint8List.fromList(bytes));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Calendar file saved to $saved')));
  }

  DateTime _at(DateTime day, String hhmm) {
    final parts = hhmm.split(':');
    final h = int.tryParse(parts.first) ?? 9;
    final m = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return DateTime(day.year, day.month, day.day, h, m);
  }

  // ------------------------------------------------------------ print

  /// Prints the timetable: this week or every week of the semester, one week
  /// per A4 landscape page, with the module, topic, room and group of each
  /// session, saved as a PDF in the export folder.
  Future<void> _printSchedule() async {
    final start = _start;
    if (start == null) return;
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Print the schedule',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, 'week'),
            child: const Text('This week'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, 'all'),
            child: const Text('All weeks of the semester'),
          ),
        ],
      ),
    );
    if (choice == null) return;
    if (kIsWeb) {
      final weeks = _scheduleWeeks(all: choice == 'all');
      final buf = StringBuffer()
        ..write(
            '<!doctype html><html><head><meta charset="utf-8"><title>MedQ schedule</title>')
        ..write('<style>@page{size:A4 landscape;margin:12mm}'
            'body{font-family:Georgia,serif;color:#2b2a26;margin:0}'
            'h1{font-size:16px;margin:0 0 2px;color:#8c5a2b}'
            'p.sub{font-size:10px;color:#7a7367;margin:0 0 8px}'
            'h2{font-size:13px;margin:14px 0 2px;color:#2b2a26}'
            'table{border-collapse:collapse;width:100%;font-size:9px;margin-top:4px}'
            'th{background:#8c5a2b;color:#fff;text-align:left;padding:4px;border:1px solid #d9c9b4}'
            'td{padding:4px;border:1px solid #d9c9b4;vertical-align:top}'
            'tr:nth-child(even) td{background:#fbf5ec}thead{display:table-header-group}'
            '.exam{font-size:10px;margin:4px 0;color:#8c5a2b}'
            '</style></head><body>');
      buf.write(
          '<h1>${AppState.I.currentTerm?.name ?? 'Semester'} schedule</h1>');
      buf.write(
          '<p class="sub">${weeks.length} week${weeks.length == 1 ? '' : 's'}</p>');
      for (final w in weeks) {
        buf.write('<h2>${w['title']}</h2><p class="sub">${w['subtitle']}</p>');
        final rows = w['rows'] as List<List<String>>;
        if (rows.isEmpty) {
          buf.write('<p class="sub">No sessions this week.</p>');
        } else {
          buf.write('<table><thead><tr>');
          for (final h in const [
            'Day',
            'Time',
            'Module',
            'Topic',
            'Room',
            'Group'
          ]) {
            buf.write('<th>$h</th>');
          }
          buf.write('</tr></thead><tbody>');
          for (final r in rows) {
            buf.write('<tr>');
            for (final c in r) {
              buf.write('<td>$c</td>');
            }
            buf.write('</tr>');
          }
          buf.write('</tbody></table>');
        }
        for (final e in w['exams'] as List<String>) {
          buf.write('<p class="exam">$e</p>');
        }
      }
      buf.write('</body></html>');
      final where = await openPrintHtml('MedQ schedule', buf.toString());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'Opened the print view in $where - save it as PDF from the print dialog.')));
      return;
    }
    try {
      final doc = _scheduleDoc(all: choice == 'all');
      final bytes = await doc.build();
      final name =
          'MedQ schedule ${(AppState.I.currentTerm?.name ?? 'semester').replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')}.pdf';
      final saved = await saveBytes(name, bytes);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Saved to $saved')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not build the PDF: $e')));
    }
  }

  /// The printed schedule as plain data: one block per week, with its table
  /// rows and its exam lines. The PDF and the browser print view both read it.
  List<Map<String, Object>> _scheduleWeeks({required bool all}) {
    final start = _start!;
    final first = DateTime(start.year, start.month, start.day)
        .subtract(Duration(days: (start.weekday - DateTime.sunday) % 7));
    var weeks = 16;
    final lastExam = examDays
        .map((e) => e.day)
        .whereType<DateTime>()
        .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
    if (lastExam != null)
      weeks = (lastExam.difference(first).inDays / 7).ceil() + 1;
    weeks = weeks.clamp(4, 40);
    final moduleCode = {for (final m in modules) m.id: m.code};
    final groupName = {for (final g in classGroups) g.id: g.name};
    final weeksToPrint = all
        ? [for (var w = 1; w <= weeks; w++) w]
        : [_currentWeek(first, weeks)];
    final out = <Map<String, Object>>[];
    for (final w in weeksToPrint) {
      final from = first.add(Duration(days: (w - 1) * 7));
      final to = from.add(const Duration(days: 4));
      final rows = <List<String>>[];
      final inWeek = <StudySession>[];
      for (final s in sessions) {
        final raw = s.date;
        if (raw == null) {
          inWeek.add(s);
          continue;
        }
        final d = DateTime.tryParse(raw);
        if (d == null) continue;
        if (!d.isBefore(from) &&
            !d.isAfter(to.add(const Duration(hours: 23, minutes: 59))))
          inWeek.add(s);
      }
      inWeek.sort((a, b) {
        final da = a.date == null
            ? from.add(Duration(days: (a.weekday - DateTime.sunday) % 7))
            : DateTime.parse(a.date!);
        final db = b.date == null
            ? from.add(Duration(days: (b.weekday - DateTime.sunday) % 7))
            : DateTime.parse(b.date!);
        final c = da.compareTo(db);
        return c != 0 ? c : a.start.compareTo(b.start);
      });
      for (final s in inWeek) {
        final day = s.date == null
            ? from.add(Duration(days: (s.weekday - DateTime.sunday) % 7))
            : DateTime.parse(s.date!);
        rows.add([
          _dayNames[(day.weekday - 1) % 7].substring(0, 3),
          '${s.start}-${s.end}',
          s.moduleId == null ? '' : (moduleCode[s.moduleId] ?? ''),
          s.topic,
          s.place ?? '',
          s.groupId == null ? '' : (groupName[s.groupId] ?? ''),
        ]);
      }
      final exams = examDays
          .where((e) {
            final d = e.day;
            return d != null &&
                !d.isBefore(from) &&
                !d.isAfter(to.add(const Duration(hours: 23, minutes: 59)));
          })
          .map((e) =>
              '${e.isMock ? 'Mock exam' : 'Exam'}: ${e.title} · ${_d(e.day!)}')
          .toList();
      out.add({
        'title': '${AppState.I.currentTerm?.name ?? 'Semester'} · Week $w'
            '${(weekNames[w] ?? '').isEmpty ? '' : ' · ${weekNames[w]}'}',
        'subtitle': '${_d(from)} - ${_d(to)} · ${weekKinds[w] ?? 'teaching'}',
        'rows': rows,
        'exams': exams,
      });
    }
    return out;
  }

  PdfDoc _scheduleDoc({required bool all}) {
    final doc = PdfDoc(title: 'MedQ schedule', landscape: true);
    for (final block in _scheduleWeeks(all: all)) {
      doc.heading(block['title'] as String, size: 15);
      doc.text(block['subtitle'] as String, size: 9);
      doc.space(6);
      final rows = block['rows'] as List<List<String>>;
      if (rows.isEmpty) {
        doc.text('No sessions this week.', size: 10);
      } else {
        doc.table(
            const ['Day', 'Time', 'Module', 'Topic', 'Room', 'Group'], rows,
            flex: const [2, 3, 3, 8, 4, 4]);
      }
      final exams = block['exams'] as List<String>;
      if (exams.isNotEmpty) {
        doc.space(6);
        for (final e in exams) {
          doc.text(e, size: 10);
        }
      }
      doc.pageBreak();
    }
    return doc;
  }

  /// The week of the semester that contains today, or week one.
  int _currentWeek(DateTime first, int weeks) {
    final now = DateTime.now();
    final diff = now.difference(first).inDays;
    if (diff < 0) return 1;
    return (diff ~/ 7 + 1).clamp(1, weeks);
  }

  // ---------------------------------------------------------- term settings

  // ------------------------------------------------------------------ plans

  Future<void> _newPlan() async {
    final name = await _askText('New plan', 'Plan name', 'e.g. CMS 241 revision');
    if (name == null || name.trim().isEmpty) return;
    final id = await Dao.createStudyPlan(name.trim());
    setState(() => planId = id);
    await _load();
  }

  Future<void> _renamePlan() async {
    final plan = plans.where((p) => p.id == planId).firstOrNull;
    if (plan == null) return;
    final name = await _askText('Rename plan', 'Plan name', plan.name, initial: plan.name);
    if (name == null || name.trim().isEmpty) return;
    await Dao.renameStudyPlan(plan.id, name.trim());
    await _load();
  }

  Future<void> _deletePlan() async {
    final id = planId;
    if (id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqDialog(
        title: 'Delete this plan?',
        subtitle: 'The plan and every session in it are removed. Questions and exams are not touched.',
        saveLabel: 'Delete',
        onCancel: () => Navigator.pop(ctx, false),
        onSave: () => Navigator.pop(ctx, true),
        child: const SizedBox.shrink(),
      ),
    );
    if (ok != true) return;
    await Dao.deleteStudyPlan(id);
    setState(() => planId = null);
    await _load();
  }

  Future<String?> _askText(String title, String label, String hint, {String initial = ''}) {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => MedqDialog(
        title: title,
        saveLabel: 'Save',
        onCancel: () => Navigator.pop(ctx),
        onSave: () => Navigator.pop(ctx, c.text),
        child: TextField(
            controller: c,
            autofocus: true,
            decoration: InputDecoration(labelText: label, hintText: hint)),
      ),
    );
  }

  Future<void> _editTerm() async {
    final termId = AppState.I.currentTermId;
    if (termId == null) return;
    final name =
        TextEditingController(text: AppState.I.currentTerm?.name ?? '');
    final university = TextEditingController(text: header['university'] ?? '');
    final faculty = TextEditingController(text: header['faculty'] ?? '');
    final department = TextEditingController(text: header['department'] ?? '');
    final year = TextEditingController(text: header['year'] ?? '');
    final code = TextEditingController(text: header['code'] ?? '');
    var startDate = _start ?? DateTime.now();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => MedqAlertDialog(
          title: const Text('Semester settings'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                      controller: name,
                      decoration:
                          const InputDecoration(labelText: 'Semester name')),
                  const SizedBox(height: 12),
                  TextField(
                      controller: university,
                      decoration:
                          const InputDecoration(labelText: 'University')),
                  const SizedBox(height: 12),
                  TextField(
                      controller: faculty,
                      decoration: const InputDecoration(labelText: 'Faculty')),
                  const SizedBox(height: 12),
                  TextField(
                      controller: department,
                      decoration:
                          const InputDecoration(labelText: 'Department')),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                          child: TextField(
                              controller: year,
                              decoration:
                                  const InputDecoration(labelText: 'Year'))),
                      const SizedBox(width: 12),
                      Expanded(
                          child: TextField(
                              controller: code,
                              decoration: const InputDecoration(
                                  labelText: 'Semester code'))),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text('Semester starts',
                          style: TextStyle(fontSize: 12.5, color: T.muted)),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: startDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2040),
                          );
                          if (picked != null)
                            setLocal(() => startDate = picked);
                        },
                        icon:
                            const Icon(Icons.calendar_month_outlined, size: 16),
                        label: Text(_iso(startDate)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (name.text.trim().isNotEmpty)
      await Dao.renameTerm(termId, name.text.trim());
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
              const SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(strokeWidth: 2.5)),
              const SizedBox(height: 14),
              Text('Loading the plan…',
                  style: TextStyle(fontSize: 12.5, color: T.muted)),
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
          message:
              'Create a semester first, then its schedule and files live here.',
          action: OutlinedButton(
              onPressed: () => AppState.I.go(1),
              child: const Text('Back to modules')),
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
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: 'Schedule',
            subtitle: 'Teaching schedule · ${term.name}',
            actions: [
              ActionTile(
                Icons.print_outlined,
                tooltip: 'Print the schedule',
                onTap: _start == null ? null : _printSchedule,
              ),
            ],
            menu: [
              PageMenuItem('Export to calendar', Icons.event_available_outlined,
                  _exportCalendar),
              PageMenuItem(
                  'Semester settings', Icons.settings_outlined, _editTerm),
            ],
          ),
          LayoutBuilder(builder: (context, c) {
            final compact = c.maxWidth < 560;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                // The caption sits above the field instead of floating on
                // its border, so the word never covers the field it names.
                SizedBox(
                  width: compact ? c.maxWidth : 260,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 2, bottom: 5),
                        child: Text('Plan',
                            style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: .4,
                                color: T.muted)),
                      ),
                      DropdownButtonFormField<int>(
                        initialValue: planId,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          isDense: true,
                          contentPadding:
                              EdgeInsets.symmetric(horizontal: 12, vertical: 13),
                        ),
                        items: [
                          for (final p in plans)
                            DropdownMenuItem(
                                value: p.id,
                                child: Text(p.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 13)))
                        ],
                        onChanged: (v) async {
                          if (v == null) return;
                          setState(() => planId = v);
                          await _load();
                        },
                      ),
                    ],
                  ),
                ),
                if (compact) ...[
                  ActionTile(Icons.add, tooltip: 'New plan', onTap: _newPlan),
                  ActionTile(Icons.edit_outlined, tooltip: 'Rename plan', onTap: _renamePlan),
                  ActionTile(Icons.delete_outline,
                      tooltip: 'Delete plan', onTap: plans.length > 1 ? _deletePlan : null),
                ] else ...[
                  OutlinedButton.icon(
                      onPressed: _newPlan,
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('New plan')),
                  OutlinedButton.icon(
                      onPressed: _renamePlan,
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Rename')),
                  OutlinedButton.icon(
                      onPressed: plans.length > 1 ? _deletePlan : null,
                      icon: const Icon(Icons.delete_outline, size: 16),
                      label: const Text('Delete plan')),
                ],
              ],
            );
          }),
          const SizedBox(height: 12),
          _schedule(),
          const SizedBox(height: 14),
          _examDaysCard(mock: true),
          const SizedBox(height: 14),
          _examDaysCard(mock: false),
        ],
      ),
    );
  }
}
