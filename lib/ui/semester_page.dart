import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'blueprint_overview.dart';
import 'course_spec.dart';
import 'osce_list.dart';
import 'widgets.dart';

/// The semester page: one place that holds what the semester is made of.
/// Each module carries its course specification and its blueprint numbers
/// together, the way the faculty reads them: what the module promises, and what
/// the bank actually holds for it.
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
    if (!mounted) return;
    setState(() {
      header = h;
      modules = mods;
      specs = loaded;
      topicsByModule = topics;
      blueprint = bp;
      groups = gs;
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

  // ------------------------------------------------------------------- build

  @override
  Widget build(BuildContext context) {
    final term = AppState.I.currentTerm;
    final filled = modules.where((m) => specHasContent(specs[m.id] ?? const {})).length;
    final marks = blueprint.marks;
    final dates = [
      if ((header['start_date'] ?? '').isNotEmpty) 'Starts ${_date(header['start_date'])}',
      if ((header['code'] ?? '').isNotEmpty) 'Semester ${header['code']}',
      if ((header['year'] ?? '').isNotEmpty) 'Year ${header['year']}',
    ].join(' · ');

    if (loading) {
      return const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()));
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: term?.name ?? 'Semester',
            subtitle: dates.isEmpty ? 'Course specifications and blueprint' : dates,
            actions: [
              OutlinedButton.icon(
                onPressed: () async {
                  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BlueprintOverviewPage()));
                  if (mounted) _load();
                },
                icon: const Icon(Icons.insights_outlined, size: 16),
                label: const Text('Full blueprint'),
              ),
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
                Expanded(child: _stat('Marks', _fmt(marks))),
                Expanded(
                  child: _stat('Specs', '$filled of ${modules.length}', warn: filled < modules.length),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (final m in modules) ...[
            _moduleCard(m),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 4),
          _totalsCard(),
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

  Widget _moduleCard(Module m) {
    final spec = specs[m.id] ?? const <String, String>{};
    final hasSpec = specHasContent(spec);
    final questions = blueprint.countByModule[m.id] ?? 0;
    final moduleMarks = blueprint.marksByModule[m.id] ?? 0;
    final share = blueprint.marks <= 0 ? 0.0 : moduleMarks / blueprint.marks;
    final specMarks = specMarkTotal(spec['assessment'] ?? '');
    final expanded = open.contains(m.id);
    final blooms = blueprint.bloomByModule[m.id] ?? const <String, int>{};
    final bloomTotal = blooms.values.fold<int>(0, (a, b) => a + b);

    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(5)),
                child: Text(m.code,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: T.indigo, letterSpacing: 0.2)),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(m.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: T.ink)),
              ),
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
                child: Text(hasSpec ? 'Edit' : 'Write',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: T.indigo)),
              ),
              IconButton(
                tooltip: expanded ? 'Fold' : 'Open',
                onPressed: () => setState(() => expanded ? open.remove(m.id) : open.add(m.id)),
                icon: Icon(expanded ? Icons.expand_less : Icons.expand_more, size: 20, color: T.muted),
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Expanded(
                child: Text(
                  hasSpec
                      ? '${spec['objectives']!.trim().split('\n').length} objectives · '
                          '${spec['ilos']!.trim().split('\n').length} ILOs'
                          '${specMarks > 0 ? ' · ${_fmt(specMarks)} marks' : ''}'
                      : 'No specification yet',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: hasSpec ? T.muted : T.amber),
                ),
              ),
              const SizedBox(width: 8),
              Text('$questions q · ${_fmt(moduleMarks)} m · ${(share * 100).round()}%',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: T.inkSoft)),
            ],
          ),
          const SizedBox(height: 5),
          CoverageBar(share, height: 5),
          if (expanded) ...[
            const SizedBox(height: 10),
            if (hasSpec) ...[
              _specLine('Objectives', spec['objectives'] ?? ''),
              _specLine('ILOs', spec['ilos'] ?? ''),
              _specLine('Content', spec['content'] ?? ''),
              _specLine('Teaching methods', spec['methods'] ?? ''),
              if ((spec['assessment'] ?? '').trim().isNotEmpty) ...[
                Text('Assessment', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: T.muted)),
                const SizedBox(height: 3),
                for (final row in parseSpecMarks(spec['assessment'] ?? ''))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Row(children: [
                      Expanded(child: Text(row.label, style: TextStyle(fontSize: 11.5, color: T.inkSoft))),
                      Text(_fmt(row.marks), style: TextStyle(fontSize: 11, color: T.muted)),
                    ]),
                  ),
              ],
              const SizedBox(height: 8),
            ],
            Text('Topics', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: T.muted)),
            const SizedBox(height: 3),
            for (final t in topicsByModule[m.id] ?? const <Topic>[])
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(t.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: T.inkSoft)),
                    ),
                    Text('${blueprint.countByTopic[t.id] ?? 0} q · ${_fmt(blueprint.marksByTopic[t.id] ?? 0)} m',
                        style: TextStyle(fontSize: 10.5, color: T.muted)),
                  ],
                ),
              ),
            if (bloomTotal > 0) ...[
              const SizedBox(height: 6),
              Text('Bloom', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: T.muted)),
              const SizedBox(height: 3),
              for (final b in const ['Remember', 'Understand', 'Apply', 'Analyze', 'Evaluate', 'Create'])
                if ((blooms[b] ?? 0) > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Row(
                      children: [
                        SizedBox(width: 76, child: Text(b, style: TextStyle(fontSize: 11, color: T.inkSoft))),
                        Expanded(child: CoverageBar((blooms[b] ?? 0) / bloomTotal, height: 4, color: T.amber)),
                        const SizedBox(width: 6),
                        SizedBox(
                          width: 20,
                          child: Text('${blooms[b]}',
                              textAlign: TextAlign.right, style: TextStyle(fontSize: 10.5, color: T.muted)),
                        ),
                      ],
                    ),
                  ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _specLine(String label, String text) {
    if (text.trim().isEmpty) return const SizedBox.shrink();
    final lines = text.trim().split('\n');
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: T.muted)),
          ),
          Expanded(
            child: Text(
              lines.length > 1 ? '${lines.first}  (+${lines.length - 1} more)' : lines.first,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: T.inkSoft, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }

  Widget _totalsCard() {
    final total = blueprint.marks <= 0 ? 1.0 : blueprint.marks;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      title: 'Semester totals',
      subtitle: '${blueprint.questions} questions · ${_fmt(blueprint.marks)} marks · ${modules.length} modules',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final m in modules)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Row(
                children: [
                  Expanded(
                    child: Text('${m.code} · ${m.name}',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: T.inkSoft)),
                  ),
                  Text(
                    '${_fmt(blueprint.marksByModule[m.id] ?? 0)} m · '
                    '${((blueprint.marksByModule[m.id] ?? 0) / total * 100).round()}%',
                    style: TextStyle(fontSize: 11, color: T.muted),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(child: Text('Total', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: T.ink))),
              Text('${_fmt(blueprint.marks)} marks', style: TextStyle(fontSize: 12, color: T.ink)),
            ],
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
                        Expanded(
                          child: Text(g.name, style: TextStyle(fontSize: 12.5, color: T.ink)),
                        ),
                        if (g.studentCount > 0)
                          Text('${g.studentCount} students', style: TextStyle(fontSize: 11, color: T.muted)),
                        IconButton(
                          tooltip: 'Edit',
                          onPressed: () => _editGroup(group: g),
                          icon: Icon(Icons.edit_outlined, size: 15, color: T.muted),
                          visualDensity: VisualDensity.compact,
                        ),
                        IconButton(
                          tooltip: 'Delete',
                          onPressed: () => _deleteGroup(g),
                          icon: Icon(Icons.delete_outline, size: 15, color: T.faint),
                          visualDensity: VisualDensity.compact,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
