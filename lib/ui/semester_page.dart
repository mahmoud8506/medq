import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'package:file_picker/file_picker.dart';
import 'blueprint_overview.dart';
import 'course_spec.dart';
import 'generate_from_blueprint.dart';
import 'osce_list.dart';
import 'widgets.dart';

/// The semester hub: the six things a semester is made of, in the order they
/// are read - its weeks, what each module promises, what the bank holds for it,
/// the modules themselves, its mock exams and its exams.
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
    final h = termId == null ? <String, String>{} : await Dao.termHeader(termId);
    final ex = await Dao.exams();
    final fl = termId == null ? <Map<String, Object?>>[] : await Dao.termFiles(termId);
    final wn = termId == null ? <int, String>{} : await Dao.weekNames(termId);
    final wk = termId == null ? <int, String>{} : await Dao.weekKinds(termId);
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
      loading = false;
    });
  }

  String _fmt(double n) => n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(1);

  String _date(String? iso) {
    final d = iso == null ? null : DateTime.tryParse(iso);
    if (d == null) return '';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  DateTime? get _start {
    final iso = header['start_date'];
    final d = iso == null || iso.isEmpty ? null : DateTime.tryParse(iso);
    if (d == null) return null;
    return DateTime(d.year, d.month, d.day);
  }

  int get _weeks {
    final start = _start;
    if (start == null) return 0;
    return 18;
  }

  // ------------------------------------------------------------------ groups

  Future<void> _editGroup({ClassGroup? group}) async {
    final name = TextEditingController(text: group?.name ?? '');
    final count = TextEditingController(text: (group?.studentCount ?? 0) == 0 ? '' : '${group!.studentCount}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(group == null ? 'New group' : 'Edit group', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Name', hintText: 'Group A')),
            const SizedBox(height: 10),
            TextField(
              controller: count,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Students (optional)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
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
    if (mounted) setState(() => message = 'Saved the group ${name.text.trim()}');
  }

  Future<void> _deleteGroup(ClassGroup g) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${g.name}?', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: const Text('Sessions that belong to this group stay in the timetable, but without a group.',
            style: TextStyle(fontSize: 13, height: 1.5)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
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
      builder: (ctx) => AlertDialog(
        title: const Text('Add a document', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: TextField(
          controller: title,
          decoration: InputDecoration(labelText: 'Title', hintText: f.name),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add')),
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
    final filled = modules.where((m) => specHasContent(specs[m.id] ?? const {})).length;
    final dates = [
      if ((header['start_date'] ?? '').isNotEmpty) 'Starts ${_date(header['start_date'])}',
      if ((header['code'] ?? '').isNotEmpty) 'Semester ${header['code']}',
      if ((header['year'] ?? '').isNotEmpty) 'Year ${header['year']}',
    ].join(' · ');

    if (loading) {
      return const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()));
    }
    final mockExams = exams.where((e) => e.kind == 'mock').toList();
    final realExams = exams.where((e) => e.kind != 'mock').toList();
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: term?.name ?? 'Semester',
            subtitle: dates.isEmpty ? 'Weeks, specification, blueprint, modules and exams' : dates,
            actions: [
              OutlinedButton.icon(
                onPressed: () => AppState.I.go(13),
                icon: const Icon(Icons.tune, size: 16),
                label: const Text('Semesters'),
              ),
            ],
          ),
          if (message.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(message, style: TextStyle(fontSize: 12, color: T.green)),
            ),
          AppCard(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 9),
            child: Row(
              children: [
                Expanded(child: _stat('Modules', '${modules.length}')),
                Expanded(child: _stat('Questions', '${blueprint.questions}')),
                Expanded(child: _stat('Marks', _fmt(blueprint.marks))),
                Expanded(child: _stat('Specs', '$filled of ${modules.length}', warn: filled < modules.length)),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _weeksSection(),
          const SizedBox(height: 10),
          _specSection(filled),
          const SizedBox(height: 10),
          _blueprintSection(),
          const SizedBox(height: 10),
          _modulesSection(),
          const SizedBox(height: 10),
          _examSection('Mock exams', 'Practice exams that do not count', mockExams),
          const SizedBox(height: 10),
          _examSection('Exams', 'The exams of this semester', realExams),
          const SizedBox(height: 10),
          AppCard(
            title: 'OSCE stations',
            subtitle: 'Every station of the semester, by module and topic',
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: OsceStationList(),
          ),
          const SizedBox(height: 10),
          _groupsCard(),
        ],
      ),
    );
  }

  Widget _stat(String label, String value, {bool warn = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: warn ? T.amber : T.ink)),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: T.muted)),
      ],
    );
  }

  Widget _sectionHeader(String title, String subtitle, {Widget? action}) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: T.ink)),
              if (subtitle.isNotEmpty)
                Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: T.muted)),
            ],
          ),
        ),
        if (action != null) action,
      ],
    );
  }

  // 1 ------------------------------------------------------------------ weeks

  Widget _weeksSection() {
    final start = _start;
    final weeks = _weeks;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionHeader('Semester weeks', start == null ? 'Set the start date in Semester settings' : 'Marked teaching, exam or holiday',
              action: TextButton(onPressed: () => AppState.I.go(12), child: const Text('Schedule'))),
          const SizedBox(height: 8),
          if (start == null)
            Text('No start date yet.', style: TextStyle(fontSize: 12.5, color: T.muted))
          else
            SizedBox(
              height: 32,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: weeks,
                separatorBuilder: (_, __) => const SizedBox(width: 5),
                itemBuilder: (context, i) {
                  final w = i + 1;
                  final kind = weekKinds[w] ?? 'teaching';
                  final (bg, fg) = switch (kind) {
                    'exam' => (T.amberSoft, const Color(0xFFA9701F)),
                    'holiday' => (T.borderSoft, T.faint),
                    _ => (T.greenSoft, T.green),
                  };
                  return InkWell(
                    onTap: () => AppState.I.go(12),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      width: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
                      child: Text('$w', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: fg)),
                    ),
                  );
                },
              ),
            ),
          if ((weekNames.length) > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Named weeks: ${weekNames.entries.map((e) => 'W${e.key} ${e.value}').join(' · ')}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.5, color: T.muted),
              ),
            ),
        ],
      ),
    );
  }

  // 2 ------------------------------------------------------ course specification

  Widget _specSection(int filled) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionHeader('Course specification', '$filled of ${modules.length} modules written'),
          const SizedBox(height: 6),
          for (final m in modules) _specRow(m),
          const Divider(height: 18),
          Row(
            children: [
              Text('Semester documents', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: T.muted)),
              const Spacer(),
              TextButton.icon(
                onPressed: _addDocument,
                icon: const Icon(Icons.upload_file, size: 15),
                label: const Text('Add'),
              ),
            ],
          ),
          if (files.isEmpty)
            Text('Course specification files and other semester documents live here.',
                style: TextStyle(fontSize: 11.5, color: T.muted, height: 1.4))
          else
            for (final f in files)
              Row(
                children: [
                  Icon(Icons.description_outlined, size: 15, color: T.indigo),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text('${f['title'] ?? f['filename'] ?? ''}',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: T.ink)),
                  ),
                  IconButton(
                    tooltip: 'Remove',
                    onPressed: () async {
                      await Dao.deleteTermFile(f['id'] as int);
                      await _load();
                    },
                    icon: Icon(Icons.close, size: 14, color: T.faint),
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                  ),
                ],
              ),
        ],
      ),
    );
  }

  Widget _specRow(Module m) {
    final spec = specs[m.id] ?? const <String, String>{};
    final has = specHasContent(spec);
    final marks = specMarkTotal(spec['assessment'] ?? '');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(5)),
            child: Text(m.code, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: T.indigo)),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(m.name,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: T.ink)),
          ),
          if (has && marks > 0)
            Text('${_fmt(marks)} m', style: TextStyle(fontSize: 11, color: T.muted)),
          TextButton(
            onPressed: () async {
              await showDialog<bool>(
                context: context,
                builder: (_) => CourseSpecSheet(module: m, spec: spec),
              );
              await _load();
            },
            style: TextButton.styleFrom(
              minimumSize: const Size(40, 40),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              visualDensity: VisualDensity.compact,
            ),
            child: Text(has ? 'Edit' : 'Write',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: T.indigo)),
          ),
        ],
      ),
    );
  }

  // 3 --------------------------------------------------------------- blueprint

  Widget _blueprintSection() {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionHeader('Blueprint', '${blueprint.questions} questions · ${_fmt(blueprint.marks)} marks',
              action: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    onPressed: () async {
                      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BlueprintOverviewPage()));
                      if (mounted) _load();
                    },
                    child: const Text('Full'),
                  ),
                  TextButton(
                    onPressed: () async {
                      final made = await generateExamFromBlueprint(context);
                      if (made && mounted) _load();
                    },
                    child: const Text('Generate'),
                  ),
                ],
              )),
          const SizedBox(height: 6),
          for (final m in modules) _blueprintRow(m),
        ],
      ),
    );
  }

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
        onTap: () => setState(() => expanded ? open.remove(m.id) : open.add(m.id)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('${m.code} · ${m.name}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: T.inkSoft)),
                ),
                const SizedBox(width: 8),
                Text('$questions q · ${_fmt(marks)} m · ${(share * 100).round()}%',
                    maxLines: 1,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: T.inkSoft)),
                Icon(expanded ? Icons.expand_less : Icons.expand_more, size: 16, color: T.faint),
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
                    for (final b in const ['Remember', 'Understand', 'Apply', 'Analyze', 'Evaluate', 'Create'])
                      if ((blooms[b] ?? 0) > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: T.amberSoft, borderRadius: BorderRadius.circular(5)),
                          child: Text('${b.substring(0, 3)} ${blooms[b]}',
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: const Color(0xFFA9701F))),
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

  Widget _modulesSection() {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionHeader('Modules', '${modules.length} modules in this semester',
              action: TextButton(onPressed: () => AppState.I.go(1), child: const Text('All'))),
          const SizedBox(height: 4),
          for (final m in modules)
            InkWell(
              onTap: () => AppState.I.openModule(m.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(5)),
                      child: Text(m.code, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: T.indigo)),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(m.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: T.ink)),
                    ),
                    const SizedBox(width: 6),
                    Text('${m.topicCount} topics · ${m.questionCount} q',
                        maxLines: 1, style: TextStyle(fontSize: 10.5, color: T.muted)),
                    Icon(Icons.chevron_right, size: 16, color: T.faint),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  // 5/6 ----------------------------------------------------------------- exams

  Widget _examSection(String title, String subtitle, List<ExamRow> list) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sectionHeader(title, subtitle,
              action: TextButton(onPressed: () => AppState.I.go(4), child: const Text('All'))),
          const SizedBox(height: 4),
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
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: T.ink)),
                      ),
                      const SizedBox(width: 6),
                      Text('${e.questionCount} q · ${e.totalMarks.toStringAsFixed(0)} m · ${e.durationMin} min',
                          maxLines: 1, style: TextStyle(fontSize: 10.5, color: T.muted)),
                      Icon(Icons.chevron_right, size: 16, color: T.faint),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _groupsCard() {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      title: 'Groups',
      subtitle: groups.isEmpty
          ? 'Group A, Group B: the groups this semester teaches'
          : '${groups.length} groups · ${groups.fold<int>(0, (a, b) => a + b.studentCount)} students',
      trailing: TextButton.icon(
        onPressed: () => _editGroup(),
        icon: const Icon(Icons.add, size: 16),
        label: const Text('Group'),
      ),
      child: groups.isEmpty
          ? Text('No groups yet. Add Group A and Group B, then a session can be given to one of them.',
              style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.45))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final g in groups)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        Icon(Icons.groups_outlined, size: 15, color: T.indigo),
                        const SizedBox(width: 8),
                        Expanded(child: Text(g.name, style: TextStyle(fontSize: 12.5, color: T.ink))),
                        if (g.studentCount > 0)
                          Text('${g.studentCount} students', style: TextStyle(fontSize: 11, color: T.muted)),
                        IconButton(
                          tooltip: 'Edit',
                          onPressed: () => _editGroup(group: g),
                          icon: Icon(Icons.edit_outlined, size: 15, color: T.muted),
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                        ),
                        IconButton(
                          tooltip: 'Delete',
                          onPressed: () => _deleteGroup(g),
                          icon: Icon(Icons.delete_outline, size: 15, color: T.faint),
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
