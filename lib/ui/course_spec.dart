import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'widgets.dart';
import 'medq_dialog.dart';

/// One row of a module's assessment plan: what it is called and what it is
/// worth. Stored inside the specification as one line per row, "Final | 60".
class SpecMark {
  final String label;
  final double marks;
  const SpecMark(this.label, this.marks);
}

/// Reads the assessment field the way people write it: a label, then the marks
/// after a bar, a colon or a space. A line without a number still shows, with
/// zero marks, so nothing typed is silently dropped.
List<SpecMark> parseSpecMarks(String text) {
  final out = <SpecMark>[];
  for (final raw in text.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final m = RegExp(r'^(.*?)[\s|:]*([0-9]+(?:\.[0-9]+)?)\s*$').firstMatch(line);
    if (m == null) {
      out.add(SpecMark(line, 0));
      continue;
    }
    var label = m.group(1)!.trim();
    label = label.replaceAll(RegExp(r'[|:]+$'), '').trim();
    out.add(SpecMark(label.isEmpty ? line : label, double.tryParse(m.group(2)!) ?? 0));
  }
  return out;
}

double specMarkTotal(String text) => parseSpecMarks(text).fold<double>(0, (a, b) => a + b.marks);

/// A specification counts as filled once anything in it was written.
bool specHasContent(Map<String, String> spec) {
  for (final k in const ['objectives', 'ilos', 'content', 'methods', 'assessment']) {
    if ((spec[k] ?? '').trim().isNotEmpty) return true;
  }
  return false;
}

String _fmt(double n) => n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(1);

/// The semester's course specifications: per module, the objectives, the
/// intended learning outcomes, the content, the teaching methods and how the
/// marks are split. Everything is edited here and kept with the semester.
class CourseSpecPage extends StatefulWidget {
  const CourseSpecPage({super.key});

  @override
  State<CourseSpecPage> createState() => _CourseSpecPageState();
}

class _CourseSpecPageState extends State<CourseSpecPage> {
  bool loading = true;
  List<Module> modules = const [];
  Map<int, Map<String, String>> specs = const {};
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
    if (termId != null) {
      for (final m in mods) {
        loaded[m.id] = await Dao.courseSpec(termId, m.id);
      }
    }
    if (!mounted) return;
    setState(() {
      modules = mods;
      specs = loaded;
      loading = false;
    });
  }

  Future<void> _edit(Module m) async {
    final termId = AppState.I.currentTermId;
    if (termId == null) return;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => CourseSpecSheet(module: m, spec: specs[m.id] ?? const {}),
    );
    if (saved != true) return;
    await _load();
    if (!mounted) return;
    setState(() => message = 'Saved the specification of ${m.code}');
  }

  @override
  Widget build(BuildContext context) {
    final filled = modules.where((m) => specHasContent(specs[m.id] ?? const {})).length;
    var marks = 0.0;
    for (final m in modules) {
      marks += specMarkTotal(specs[m.id]?['assessment'] ?? '');
    }
    return Scaffold(
      backgroundColor: T.canvas,
      appBar: AppBar(
        backgroundColor: T.canvas,
        foregroundColor: T.ink,
        elevation: 0,
        title: const Text('Course spec',
            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          PageHeader(
            title: 'Course specification',
            subtitle: loading
                ? 'Loading the modules...'
                : '$filled of ${modules.length} modules filled · ${_fmt(marks)} marks planned',
          ),
          if (message.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(message, style: TextStyle(fontSize: 12, color: T.green)),
            ),
          if (loading)
            const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()))
          else if (modules.isEmpty)
            AppCard(
              title: 'No modules yet',
              child: Text('Add a module first, then write its specification here.',
                  style: TextStyle(fontSize: 12.5, color: T.muted)),
            )
          else
            for (final m in modules) ...[
              _moduleCard(m),
              const SizedBox(height: 10),
            ],
          ],
        ),
      ),
    );
  }

  Widget _moduleCard(Module m) {
    final spec = specs[m.id] ?? const <String, String>{};
    final has = specHasContent(spec);
    final total = specMarkTotal(spec['assessment'] ?? '');
    final objectives = (spec['objectives'] ?? '').trim();
    final ilos = (spec['ilos'] ?? '').trim();
    final rows = <Widget>[
      if (objectives.isNotEmpty)
        _line('Objectives', objectives.split('\n').first, count: objectives.split('\n').length),
      if (ilos.isNotEmpty) _line('ILOs', ilos.split('\n').first, count: ilos.split('\n').length),
      if ((spec['content'] ?? '').trim().isNotEmpty)
        _line('Content', (spec['content'] ?? '').trim().split('\n').first),
      if ((spec['methods'] ?? '').trim().isNotEmpty)
        _line('Teaching methods', (spec['methods'] ?? '').trim().split('\n').first),
      if (total > 0) _line('Assessment', '${parseSpecMarks(spec['assessment'] ?? '').length} rows · ${_fmt(total)} marks'),
    ];
    return AppCard(
      title: '${m.code} · ${m.name}',
      subtitle: has ? 'Specification written' : 'Nothing written yet',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: has ? T.greenSoft : T.borderSoft,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(has ? 'READY' : 'EMPTY',
                style: TextStyle(
                    fontSize: 9.5, fontWeight: FontWeight.w700, color: has ? T.green : T.faint, letterSpacing: 0.4)),
          ),
          const SizedBox(width: 6),
          TextButton.icon(
            onPressed: () => _edit(m),
            icon: const Icon(Icons.edit_outlined, size: 15),
            label: Text(has ? 'Edit' : 'Write'),
          ),
        ],
      ),
      child: has
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows)
          : Text('Objectives, ILOs, content, teaching methods and the marks split, kept with this semester.',
              style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.45)),
    );
  }

  Widget _line(String label, String value, {int count = 1}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 108,
            child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: T.muted)),
          ),
          Expanded(
            child: Text(
              count > 1 ? '$value  (+${count - 1} more)' : value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: T.inkSoft, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

/// The editor for one module's specification. Returns true when it was saved.
class CourseSpecSheet extends StatefulWidget {
  final Module module;
  final Map<String, String> spec;
  const CourseSpecSheet({super.key, required this.module, required this.spec});

  @override
  State<CourseSpecSheet> createState() => _CourseSpecSheetState();
}

class _CourseSpecSheetState extends State<CourseSpecSheet> {
  late final TextEditingController objectives = TextEditingController(text: widget.spec['objectives'] ?? '');
  late final TextEditingController ilos = TextEditingController(text: widget.spec['ilos'] ?? '');
  late final TextEditingController content = TextEditingController(text: widget.spec['content'] ?? '');
  late final TextEditingController methods = TextEditingController(text: widget.spec['methods'] ?? '');
  late final TextEditingController assessment = TextEditingController(text: widget.spec['assessment'] ?? '');
  bool busy = false;

  @override
  void dispose() {
    objectives.dispose();
    ilos.dispose();
    content.dispose();
    methods.dispose();
    assessment.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final termId = AppState.I.currentTermId;
    if (termId == null) return;
    setState(() => busy = true);
    await Dao.saveCourseSpec(termId, widget.module.id, {
      'objectives': objectives.text.trim(),
      'ilos': ilos.text.trim(),
      'content': content.text.trim(),
      'methods': methods.text.trim(),
      'assessment': assessment.text.trim(),
    });
    if (!mounted) return;
    Navigator.pop(context, true);
  }

  Widget _field(String label, TextEditingController c, {String? hint, int lines = 3}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: c,
        minLines: lines,
        maxLines: null,
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(labelText: label, hintText: hint, alignLabelWithHint: true),
        onChanged: (_) => setState(() {}),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final marks = parseSpecMarks(assessment.text);
    final total = marks.fold<double>(0, (a, b) => a + b.marks);
    return MedqAlertDialog(
      title: Text('${widget.module.code} · ${widget.module.name}',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _field('Objectives', objectives, hint: 'One per line'),
              _field('ILOs', ilos, hint: 'Intended learning outcomes, one per line'),
              _field('Content', content, hint: 'The topics and hours the module covers'),
              _field('Teaching methods', methods, hint: 'Lectures, sections, labs, self-directed learning'),
              _field('Assessment and marks', assessment, hint: 'Final exam | 60\nMidterm | 20\nCoursework | 20', lines: 4),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: const Color(0xFFF7F2E7), borderRadius: BorderRadius.circular(10)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${marks.length} rows · ${_fmt(total)} marks',
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: T.muted)),
                    const SizedBox(height: 6),
                    for (final m in marks.take(6))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: Row(
                          children: [
                            Expanded(
                                child: Text(m.label.isEmpty ? 'Unnamed row' : m.label,
                                    style: TextStyle(fontSize: 11.5, color: T.ink))),
                            Text(_fmt(m.marks), style: TextStyle(fontSize: 11.5, color: T.muted)),
                          ],
                        ),
                      ),
                    if (marks.length > 6)
                      Text('+ ${marks.length - 6} more', style: TextStyle(fontSize: 10.5, color: T.muted)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: busy ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: busy ? null : _save, child: const Text('Save')),
      ],
    );
  }
}

/// The dashboard's course specification card: how much of the semester has a
/// written specification, and the way in to edit it.
class CourseSpecCard extends StatefulWidget {
  const CourseSpecCard({super.key});

  @override
  State<CourseSpecCard> createState() => _CourseSpecCardState();
}

class _CourseSpecCardState extends State<CourseSpecCard> {
  bool loading = true;
  List<Module> modules = const [];
  Map<int, Map<String, String>> specs = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final termId = AppState.I.currentTermId;
    final mods = await Dao.modules_();
    final loaded = <int, Map<String, String>>{};
    if (termId != null) {
      for (final m in mods) {
        loaded[m.id] = await Dao.courseSpec(termId, m.id);
      }
    }
    if (!mounted) return;
    setState(() {
      modules = mods;
      specs = loaded;
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final filled = modules.where((m) => specHasContent(specs[m.id] ?? const {})).length;
    var marks = 0.0;
    for (final m in modules) {
      marks += specMarkTotal(specs[m.id]?['assessment'] ?? '');
    }
    final missing = modules.where((m) => !specHasContent(specs[m.id] ?? const {})).take(3).toList();
    return AppCard(
      title: 'Course specification',
      subtitle: loading
          ? 'Reading the modules...'
          : '$filled of ${modules.length} modules written · ${_fmt(marks)} marks planned',
      trailing: TextButton(
        onPressed: () async {
          await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CourseSpecPage()));
          if (mounted) _load();
        },
        child: const Text('Open'),
      ),
      child: loading
          ? const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: LinearProgressIndicator(minHeight: 2))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CoverageBar(modules.isEmpty ? 0 : filled / modules.length, height: 6, color: T.green),
                const SizedBox(height: 8),
                if (modules.isEmpty)
                  Text('No modules in this semester yet.', style: TextStyle(fontSize: 12.5, color: T.muted))
                else if (missing.isEmpty)
                  Text('Every module has objectives, ILOs, content, methods and its marks split.',
                      style: TextStyle(fontSize: 12.5, color: T.inkSoft, height: 1.45))
                else
                  Text(
                    'Still to write: ${missing.map((m) => m.code).join(', ')}'
                    '${modules.length - filled > missing.length ? ' and ${modules.length - filled - missing.length} more' : ''}.',
                    style: TextStyle(fontSize: 12.5, color: T.inkSoft, height: 1.45),
                  ),
              ],
            ),
    );
  }
}
