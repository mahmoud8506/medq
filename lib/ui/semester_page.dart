import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../last_read.dart';
import '../theme.dart';
import 'package:file_picker/file_picker.dart';
import 'blueprint_overview.dart';
import 'course_spec.dart';
import 'generate_from_blueprint.dart';
import 'osce_list.dart';
import 'widgets.dart';
import 'system.dart';
import 'medq_dialog.dart';

/// The semester hub: the six things a semester is made of, in the order they
/// are read: term details, modules, blueprint, semester documents, then exams.
class SemesterPage extends StatefulWidget {
  const SemesterPage({super.key});

  @override
  State<SemesterPage> createState() => _SemesterPageState();
}

class _SemesterPageState extends State<SemesterPage> {
  bool loading = true;
  Map<String, String> header = const {};
  List<Module> modules = const [];
  Map<int, Map<String, String>> specs = const {};
  Map<int, List<Topic>> topicsByModule = const {};
  BlueprintData blueprint = BlueprintData.empty;
  List<ClassGroup> groups = const [];
  List<ExamRow> exams = const [];
  List<Map<String, Object?>> files = const [];
  Map<int, String> weekNames = const {};
  Map<int, String> weekKinds = const {};
  final Set<int> open = {};
  String message = '';

  /// Which row of the semester list is unfolded. One at a time, so the page
  /// reads as a list and never turns back into a wall of cards.
  String? openRow;

  /// Chapters read per module, and the sessions of the semester, so the rows
  /// can carry a real number instead of a label.
  Map<int, int> readByModule = const {};
  int sessionCount = 0;
  String nextSessionTopic = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final termId = AppState.I.currentTermId;
    final mods = await Dao.modules_();
    final loaded = <int, Map<String, String>>{};
    final topics = <int, List<Topic>>{};
    if (termId != null) {
      for (final m in mods) {
        loaded[m.id] = await Dao.courseSpec(termId, m.id);
        topics[m.id] = await Dao.topics(m.id);
      }
    }
    final bp = await BlueprintData.load();
    final gs = await Dao.classGroups(termId);
    final h =
        termId == null ? <String, String>{} : await Dao.termHeader(termId);
    final ex = await Dao.exams();
    final fl =
        termId == null ? <Map<String, Object?>>[] : await Dao.termFiles(termId);
    final plannedWeeks = termId == null ? null : await Dao.planWeekCount(termId);
    final wn = termId == null ? <int, String>{} : await Dao.weekNames(termId);
    final wk = termId == null ? <int, String>{} : await Dao.weekKinds(termId);
    final reads = <int, int>{};
    for (final m in mods) {
      final list = topics[m.id] ?? const <Topic>[];
      final readSet = await ReadChapters.get(m.id);
      reads[m.id] = list.where((t) => readSet.contains(t.id)).length;
    }
    var sittings = 0;
    var firstTopic = '';
    final plans = await Dao.studyPlans();
    if (plans.isNotEmpty) {
      final rows = await Dao.studySessions(plans.first.id);
      sittings = rows.length;
      if (rows.isNotEmpty) firstTopic = rows.first.topic;
    }
    if (!mounted) return;
    setState(() {
      header = h;
      modules = mods;
      specs = loaded;
      topicsByModule = topics;
      blueprint = bp;
      groups = gs;
      exams = ex;
      files = fl;
      weekNames = wn;
      weekKinds = wk;
      planWeeks = plannedWeeks == null || plannedWeeks <= 0 ? 18 : plannedWeeks;
      readByModule = reads;
      sessionCount = sittings;
      nextSessionTopic = firstTopic;
      loading = false;
    });
  }

  String _fmt(double n) =>
      n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(1);

  String _date(String? iso) {
    final d = iso == null ? null : DateTime.tryParse(iso);
    if (d == null) return '';
    const months = [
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
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  DateTime? get _start {
    final iso = header['start_date'];
    final d = iso == null || iso.isEmpty ? null : DateTime.tryParse(iso);
    if (d == null) return null;
    return DateTime(d.year, d.month, d.day);
  }

  /// The number of weeks the plan holds: he sets it, and it changes when he
  /// adds or removes a week from the plan.
  int planWeeks = 18;

  int get _weeks {
    final start = _start;
    if (start == null) return 0;
    return planWeeks;
  }

  // ------------------------------------------------------------------ groups

  Future<void> _editGroup({ClassGroup? group}) async {
    final name = TextEditingController(text: group?.name ?? '');
    final count = TextEditingController(
        text: (group?.studentCount ?? 0) == 0 ? '' : '${group!.studentCount}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: Text(group == null ? 'New group' : 'Edit group',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: name,
                decoration: const InputDecoration(
                    labelText: 'Name', hintText: 'Group A')),
            const SizedBox(height: 10),
            TextField(
              controller: count,
              keyboardType: TextInputType.number,
              decoration:
                  const InputDecoration(labelText: 'Students (optional)'),
            ),
          ],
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
    );
    if (ok != true || name.text.trim().isEmpty) return;
    await Dao.saveClassGroup(
      id: group?.id,
      termId: AppState.I.currentTermId,
      name: name.text.trim(),
      studentCount: int.tryParse(count.text.trim()) ?? 0,
    );
    await _load();
    if (mounted)
      setState(() => message = 'Saved the group ${name.text.trim()}');
  }

  Future<void> _deleteGroup(ClassGroup g) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: Text('Delete ${g.name}?',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: const Text(
            'Sessions that belong to this group stay in the timetable, but without a group.',
            style: TextStyle(fontSize: 13, height: 1.5)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: T.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await Dao.deleteClassGroup(g.id);
    await _load();
    if (mounted) setState(() => message = 'Deleted ${g.name}');
  }

  // --------------------------------------------------------------- documents

  Future<void> _addDocument() async {
    final termId = AppState.I.currentTermId;
    if (termId == null) return;
    final title = TextEditingController();
    final picked = await FilePicker.pickFiles(type: FileType.any);
    if (picked.isEmpty) return;
    final f = picked.firstOrNull;
    if (f == null) return;
    final bytes = await f.readAsBytes();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: const Text('Add a document',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: TextField(
          controller: title,
          decoration: InputDecoration(labelText: 'Title', hintText: f.name),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Add')),
        ],
      ),
    );
    if (ok != true) return;
    await Dao.addTermFile(
      termId: termId,
      title: title.text.trim().isEmpty ? f.name : title.text.trim(),
      filename: f.name,
      mimeType: '',
      bytes: bytes,
    );
    await _load();
    if (mounted) setState(() => message = 'Added ${f.name}');
  }

  // ------------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final term = AppState.I.currentTerm;
    final filled =
        modules.where((m) => specHasContent(specs[m.id] ?? const {})).length;
    final dates = [
      if ((header['start_date'] ?? '').isNotEmpty)
        'Starts ${_date(header['start_date'])}',
      if ((header['code'] ?? '').isNotEmpty) 'Semester ${header['code']}',
      if ((header['year'] ?? '').isNotEmpty) 'Year ${header['year']}',
    ].join(' · ');

    if (loading) {
      return const Center(
          child: Padding(
              padding: EdgeInsets.all(32), child: CircularProgressIndicator()));
    }
    final mockExams = exams.where((e) => e.kind == 'mock').toList();
    final realExams = exams.where((e) => e.kind != 'mock').toList();
    return SingleChildScrollView(
      key: const PageStorageKey('semester-scroll'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 104),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: term?.name ?? 'Semester',
subtitle: dates.isEmpty ? 'Weeks, modules, blueprint and documents' : dates,
            actions: [
              ActionTile(Icons.tune_rounded,
                  tooltip: 'Semesters', onTap: () => AppState.I.go(13)),
            ],
          ),
          if (message.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child:
                  Text(message, style: TextStyle(fontSize: 12, color: T.green)),
            ),
          _weekHero(),
          const SizedBox(height: 18),
          _sectionLabel('THE SEMESTER'),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: T.card,
              borderRadius: T.cardRadius,
              border: Border.all(color: T.border),
              boxShadow: T.cardShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _workRow(
                  'Weeks',
                  'Week $_week of $_weeks',
                  first: true,
                  open: openRow == 'weeks',
                  onTap: () => _toggleRow('weeks'),
                  child: _weeksBody(),
                ),
                _workRow(
                  'Course specification',
                  '$filled of ${modules.length} written',
                  open: openRow == 'spec',
                  onTap: () => _toggleRow('spec'),
                  child: _specBody(),
                ),
                _workRow(
                  'Blueprint',
                  '${blueprint.questions} questions · ${_fmt(blueprint.marks)} marks',
                  open: openRow == 'blueprint',
                  onTap: () => _toggleRow('blueprint'),
                  child: _blueprintBody(),
                ),
                _workRow(
                  'Modules',
                  count(modules.length, 'module'),
                  open: openRow == 'modules',
                  onTap: () => _toggleRow('modules'),
                  child: _modulesBody(),
                ),
                _workRow(
                  'Book',
                  '$_readTotal of $_chapterTotal read',
                  open: openRow == 'book',
                  onTap: () => _toggleRow('book'),
                  child: _bookBody(),
                ),
                _workRow(
                  'Schedule',
                  'Week $_week of $_weeks',
                  open: false,
                  onTap: () => AppState.I.go(12),
                ),
                _workRow(
                  'Teaching schedule',
                  sessionCount == 0
                      ? 'No lessons yet'
                      : count(sessionCount, 'lesson'),
                  open: false,
                  onTap: () => AppState.I.go(15),
                ),
                _workRow(
                  'Mock exams',
                  count(mockExams.length, 'paper'),
                  open: openRow == 'mock',
                  onTap: () => _toggleRow('mock'),
                  child: _examRows(mockExams),
                ),
                _workRow(
                  'Exams',
                  count(realExams.length, 'paper'),
                  open: openRow == 'exams',
                  onTap: () => _toggleRow('exams'),
                  child: _examRows(realExams),
                ),
                _workRow(
                  'OSCE stations',
                  'By module and topic',
                  open: openRow == 'osce',
                  onTap: () => _toggleRow('osce'),
                  child: OsceStationList(),
                ),
                _workRow(
                  'Groups',
                  groups.isEmpty
                      ? 'No groups yet'
                      : '${groups.length} groups · ${groups.fold<int>(0, (a, b) => a + b.studentCount)} students',
                  open: openRow == 'groups',
                  onTap: () => _toggleRow('groups'),
                  child: _groupRows(),
                ),
                _workRow(
                  'Documents',
                  count(files.length, 'file'),
                  open: openRow == 'documents',
                  onTap: () => _toggleRow('documents'),
                  child: _documentRows(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _sectionLabel('SETUP'),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 2,
            children: [
              _quietLink('Import & Export', 5),
              _quietLink('Materials', 6),
              _quietLink('Practice', 3),
              _quietLink('Search', 16),
              _quietLink('Review plan', 17),
              _quietLink('This week', 19),
              _quietLink('Share', 18),
              if (AppState.I.isAdmin) _quietLink('Users & roles', 8),
            ],
          ),
        ],
      ),
    );
  }



  // ------------------------------------------------------------- the new hub

  /// The week the semester is in: counted from the start date and never past
  /// the last week, so the hero always says something true.
  int get _week {
    final start = _start;
    if (start == null) return 1;
    final now = DateTime.now();
    final days =
        DateTime(now.year, now.month, now.day).difference(start).inDays;
    final w = (days / 7).floor() + 1;
    if (w < 1) return 1;
    return w > _weeks ? _weeks : w;
  }

  int get _chapterTotal =>
      modules.fold<int>(0, (a, m) => a + (topicsByModule[m.id]?.length ?? 0));

  int get _readTotal => modules.fold<int>(0, (a, m) => a + (readByModule[m.id] ?? 0));

  void _toggleRow(String key) =>
      setState(() => openRow = openRow == key ? null : key);

  Widget _sectionLabel(String text) => Text(text,
      style: TextStyle(
          fontSize: 10.5,
          letterSpacing: 1.2,
          fontWeight: FontWeight.w700,
          color: T.muted));

  Widget _quietLink(String label, int index) => TextButton(
        onPressed: () => AppState.I.go(index),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          minimumSize: const Size(0, 34),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: Text(label, style: TextStyle(fontSize: 12, color: T.muted)),
      );

  /// One line of the semester: what it is, the number it carries, and a
  /// chevron. Tapping unfolds the work underneath instead of leaving the page,
  /// so the hub reads as a list and never as a wall of cards.
  Widget _workRow(
    String label,
    String value, {
    required bool open,
    VoidCallback? onTap,
    Widget? child,
    bool first = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: first ? Colors.transparent : T.borderSoft),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 13, 10, 13),
              child: Row(
                children: [
                  Expanded(
                    child: Text(label,
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: T.ink)),
                  ),
                  Text(value, style: TextStyle(fontSize: 12, color: T.muted)),
                  const SizedBox(width: 2),
                  AnimatedRotation(
                    turns: open ? 0.25 : 0,
                    duration: const Duration(milliseconds: 160),
                    child: Icon(Icons.chevron_right_rounded,
                        size: 19, color: T.faint),
                  ),
                ],
              ),
            ),
          ),
          if (open && child != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: child,
            ),
        ],
      ),
    );
  }

  /// The one thing that matters this week: which week it is, what it holds,
  /// and the only filled button on the page.
  Widget _weekHero() {
    final sessions = sessionCount == 0
        ? 'No sessions on the timetable yet'
        : '${count(sessionCount, 'lesson')} on the timetable'
            '${nextSessionTopic.isEmpty ? '' : ' · $nextSessionTopic'}';
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: T.card,
        borderRadius: T.cardRadius,
        border: Border.all(color: T.border),
        boxShadow: T.cardShadow,
      ),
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
              Text('Week $_week',
                  style: TextStyle(
                      fontFamily: 'Georgia',
                      fontSize: 34,
                      height: 1,
                      fontWeight: FontWeight.w700,
                      color: T.indigoDeep)),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('of $_weeks',
                    style: TextStyle(fontSize: 11.5, color: T.muted)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(sessions, style: TextStyle(fontSize: 12, color: T.muted)),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => AppState.I.go(12),
            child: const Text('Open this week'),
          ),
        ],
      ),
    );
  }

  Widget _weeksBody() {
    final start = _start;
    if (start == null) {
      return Text('No start date yet. Set it in the semester settings.',
          style: TextStyle(fontSize: 12, color: T.muted));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Every week of the term, wrapped rather than run off the card, so
        // the last week is never cut in half at the edge.
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (var w = 1; w <= _weeks; w++)
              InkWell(
                onTap: () => AppState.I.go(12),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: w == _week
                          ? T.indigo
                          : switch (weekKinds[w] ?? 'teaching') {
                              'exam' => T.amberSoft,
                              'holiday' => T.borderSoft,
                              _ => T.greenSoft,
                            },
                      borderRadius: BorderRadius.circular(8)),
                  child: Text('$w',
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: w == _week
                              ? Colors.white
                              : switch (weekKinds[w] ?? 'teaching') {
                                  'exam' => const Color(0xFFA9701F),
                                  'holiday' => T.faint,
                                  _ => T.green,
                                })),
                ),
              ),
          ],
        ),
        if (weekNames.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Named weeks: ${weekNames.entries.map((e) => 'W${e.key} ${e.value}').join(' · ')}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: T.muted),
            ),
          ),
      ],
    );
  }

  Widget _specBody() {
    if (modules.isEmpty) {
      return Text('No modules in this semester yet.',
          style: TextStyle(fontSize: 12, color: T.muted));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final m in modules)
          InkWell(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) =>
                    CourseSpecSheet(module: m, spec: specs[m.id] ?? const {}))),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                        color: T.indigoSoft,
                        borderRadius: BorderRadius.circular(5)),
                    child: Text(m.code,
                        style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                            color: T.indigo)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(m.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: T.ink)),
                  ),
                  Text(
                      specHasContent(specs[m.id] ?? const {})
                          ? 'Written'
                          : 'Not written',
                      style: TextStyle(
                          fontSize: 11,
                          color: specHasContent(specs[m.id] ?? const {})
                              ? T.green
                              : T.amber)),
                  Icon(Icons.chevron_right, size: 16, color: T.faint),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _blueprintBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final m in modules) _blueprintRow(m),
        Row(
          children: [
            TextButton(
              onPressed: () async {
                await Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const BlueprintOverviewPage()));
                if (mounted) _load();
              },
              child: const Text('The full blueprint'),
            ),
            TextButton(
              onPressed: () async {
                final made = await generateExamFromBlueprint(context);
                if (made && mounted) _load();
              },
              child: const Text('Generate a paper'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _modulesBody() {
    if (modules.isEmpty) {
      return Text('No modules in this semester yet.',
          style: TextStyle(fontSize: 12, color: T.muted));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(builder: (context, constraints) {
          final width = constraints.maxWidth;
          final columns = width >= 900
              ? 4
              : width >= 600
                  ? 3
                  : width >= 280
                      ? 2
                      : 1;
          const spacing = 10.0;
          final cardWidth = (width - spacing * (columns - 1)) / columns;
          return Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: [
              for (final m in modules)
                SizedBox(width: cardWidth, child: _moduleCard(m)),
            ],
          );
        }),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => AppState.I.go(1),
            child: const Text('All modules'),
          ),
        ),
      ],
    );
  }

  Widget _bookBody() {
    if (modules.isEmpty) {
      return Text('A book is a module with its chapters. Add one to start.',
          style: TextStyle(fontSize: 12, color: T.muted));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < modules.length; i++)
          _bookRow(modules[i], i == modules.length - 1),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => AppState.I.go(20),
            child: const Text('The shelf'),
          ),
        ),
      ],
    );
  }

  Widget _examRows(List<ExamRow> list) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (list.isEmpty)
          Text('None yet.', style: TextStyle(fontSize: 12, color: T.muted))
        else
          for (final e in list)
            InkWell(
              onTap: () => AppState.I.openPaper(e.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(e.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.5, color: T.ink)),
                    ),
                    const SizedBox(width: 6),
                    Text(
                        '${e.questionCount} q · ${e.totalMarks.toStringAsFixed(0)} m · ${e.durationMin} min',
                        maxLines: 1,
                        style: TextStyle(fontSize: 10.5, color: T.muted)),
                    Icon(Icons.chevron_right, size: 16, color: T.faint),
                  ],
                ),
              ),
            ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => AppState.I.go(4),
            child: const Text('All exams'),
          ),
        ),
      ],
    );
  }

  Widget _groupRows() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (groups.isEmpty)
          Text(
              'No groups yet. Add Group A and Group B, then a session can be given to one of them.',
              style: TextStyle(fontSize: 12, color: T.muted, height: 1.45))
        else
          for (final g in groups)
            Row(
              children: [
                Icon(Icons.groups_outlined, size: 15, color: T.indigo),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(g.name,
                        style: TextStyle(fontSize: 12.5, color: T.ink))),
                if (g.studentCount > 0)
                  Text('${g.studentCount} students',
                      style: TextStyle(fontSize: 11, color: T.muted)),
                IconButton(
                  tooltip: 'Edit',
                  onPressed: () => _editGroup(group: g),
                  icon: Icon(Icons.edit_outlined, size: 15, color: T.muted),
                  visualDensity: VisualDensity.compact,
                  constraints:
                      const BoxConstraints(minWidth: 40, minHeight: 40),
                ),
                IconButton(
                  tooltip: 'Delete',
                  onPressed: () => _deleteGroup(g),
                  icon: Icon(Icons.delete_outline, size: 15, color: T.faint),
                  visualDensity: VisualDensity.compact,
                  constraints:
                      const BoxConstraints(minWidth: 40, minHeight: 40),
                ),
              ],
            ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _editGroup(),
            icon: const Icon(Icons.add, size: 15),
            label: const Text('New group'),
          ),
        ),
      ],
    );
  }

  Widget _documentRows() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (files.isEmpty)
          Text(
              'Course specification files and other semester documents live here.',
              style: TextStyle(fontSize: 11.5, color: T.muted, height: 1.4))
        else
          for (final f in files)
            Row(
              children: [
                Icon(Icons.description_outlined, size: 15, color: T.indigo),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('${f['title'] ?? f['filename'] ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: T.ink)),
                ),
                IconButton(
                  tooltip: 'Remove',
                  onPressed: () async {
                    await Dao.deleteTermFile(f['id'] as int);
                    await _load();
                  },
                  icon: Icon(Icons.close, size: 14, color: T.faint),
                  visualDensity: VisualDensity.compact,
                  constraints:
                      const BoxConstraints(minWidth: 40, minHeight: 40),
                ),
              ],
            ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _addDocument,
            icon: const Icon(Icons.upload_file, size: 15),
            label: const Text('Add a document'),
          ),
        ),
      ],
    );
  }

  // Book -------------------------------------------------------------------

  /// The books of this semester: one per module, each opening its chapters.
  Widget _bookRow(Module m, bool last) {
    final chapters = topicsByModule[m.id]?.length ?? 0;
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
                child: Icon(Icons.menu_book_outlined, size: 17, color: T.indigo),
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
                    Text('${m.code} · $chapters chapters · ${m.questionCount} questions',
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

  // 1 ------------------------------------------------------------------ weeks

  // 2 -------------------------------------------------------------- documents

  // 3 --------------------------------------------------------------- blueprint

  Widget _blueprintRow(Module m) {
    final questions = blueprint.countByModule[m.id] ?? 0;
    final marks = blueprint.marksByModule[m.id] ?? 0;
    final share = blueprint.marks <= 0 ? 0.0 : marks / blueprint.marks;
    final blooms = blueprint.bloomByModule[m.id] ?? const <String, int>{};
    final total = blooms.values.fold<int>(0, (a, b) => a + b);
    final expanded = open.contains(m.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        onTap: () =>
            setState(() => expanded ? open.remove(m.id) : open.add(m.id)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('${m.code} · ${m.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: T.inkSoft)),
                ),
                const SizedBox(width: 8),
                Text(
                    '$questions q · ${_fmt(marks)} m · ${(share * 100).round()}%',
                    maxLines: 1,
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: T.inkSoft)),
                Icon(expanded ? Icons.expand_less : Icons.expand_more,
                    size: 16, color: T.faint),
              ],
            ),
            const SizedBox(height: 4),
            CoverageBar(share, height: 5),
            if (expanded && total > 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final b in const [
                      'Remember',
                      'Understand',
                      'Apply',
                      'Analyze',
                      'Evaluate',
                      'Create'
                    ])
                      if ((blooms[b] ?? 0) > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                              color: T.amberSoft,
                              borderRadius: BorderRadius.circular(5)),
                          child: Text('${b.substring(0, 3)} ${blooms[b]}',
                              style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFFA9701F))),
                        ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  // 4 ----------------------------------------------------------------- modules

  String? _specFirstLine(Map<String, String> spec) {
    for (final field in const [
      ('Content', 'content'),
      ('Objectives', 'objectives'),
      ('ILOs', 'ilos'),
      ('Teaching methods', 'methods'),
      ('Assessment', 'assessment'),
    ]) {
      final value = (spec[field.$2] ?? '').trim();
      if (value.isNotEmpty) return '${field.$1}: ${value.split('\n').first.trim()}';
    }
    return null;
  }

  Widget _moduleCard(Module m) {
    final spec = specs[m.id] ?? const <String, String>{};
    final has = specHasContent(spec);
    final firstLine = _specFirstLine(spec);
    final topics = topicsByModule[m.id] ?? const <Topic>[];
    return Material(
      color: T.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: T.border),
      ),
      child: InkWell(
        onTap: () => AppState.I.openModule(m.id),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(5)),
                  child: Text(m.code, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: T.indigo)),
                ),
              ),
              const SizedBox(height: 6),
              Text(m.name,
                  softWrap: true, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: T.ink, height: 1.25)),
              const SizedBox(height: 8),
              if (topics.isEmpty)
                Text('No topics in this module yet.', style: TextStyle(fontSize: 10.5, color: T.muted, height: 1.3))
              else
                for (final topic in topics)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: Icon(Icons.circle, size: 4, color: T.faint),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(topic.name,
                              softWrap: true, style: TextStyle(fontSize: 10.5, color: T.muted, height: 1.3)),
                        ),
                      ],
                    ),
                  ),
              const SizedBox(height: 5),
              Text('${m.topicCount} topics · ${m.questionCount} questions',
                  textAlign: TextAlign.right, style: TextStyle(fontSize: 10, color: T.inkSoft)),
              const Divider(height: 18),
              if (has)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(firstLine ?? 'Specification written.',
                      softWrap: true, style: TextStyle(fontSize: 10.5, color: T.muted, height: 1.3)),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('No specification written.',
                      style: TextStyle(fontSize: 10.5, color: T.muted, fontStyle: FontStyle.italic)),
                ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () async {
                      await showDialog<bool>(
                        context: context,
                        builder: (_) => CourseSpecSheet(module: m, spec: spec),
                      );
                      await _load();
                    },
                    style: TextButton.styleFrom(
                      minimumSize: const Size(44, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 7),
                      visualDensity: VisualDensity.compact,
                    ),
                    child: Text('Write', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: T.indigo)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // 5/6 ----------------------------------------------------------------- exams

}
