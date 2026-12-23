import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'widgets.dart';

/// The term's learning objectives and how many questions each one carries,
/// so a gap shows before the exam rather than after it.
class ObjectivesPage extends StatefulWidget {
  const ObjectivesPage({super.key});

  @override
  State<ObjectivesPage> createState() => _ObjectivesPageState();
}

class _ObjectivesPageState extends State<ObjectivesPage> {
  bool loading = true;
  List<Map<String, Object?>> objectives = const [];
  List<Module> modules = const [];
  int without = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await Dao.learningObjectives();
    final mods = await Dao.modules_();
    final none = await Dao.questionsWithoutObjective();
    if (mounted) {
      setState(() {
        objectives = list;
        modules = mods;
        without = none;
        loading = false;
      });
    }
  }

  String _moduleName(int? id) {
    if (id == null) return 'Whole semester';
    for (final m in modules) {
      if (m.id == id) return m.name;
    }
    return 'Module $id';
  }

  Future<void> _edit({Map<String, Object?>? row}) async {
    final code = TextEditingController(text: '${row?['code'] ?? ''}');
    final text = TextEditingController(text: '${row?['text'] ?? ''}');
    int? moduleId = row?['module_id'] as int?;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(row == null ? 'New objective' : 'Edit objective', style: const TextStyle(fontSize: 16)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: code,
                  decoration: const InputDecoration(labelText: 'Code', hintText: 'e.g. ANC-3'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: text,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Objective', hintText: 'What the student should be able to do'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  initialValue: moduleId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Module'),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('Whole semester')),
                    for (final m in modules)
                      DropdownMenuItem<int?>(value: m.id, child: Text(m.name, overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setLocal(() => moduleId = v),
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
    if (text.text.trim().isEmpty) return;
    await Dao.saveLearningObjective(
      id: row?['id'] as int?,
      moduleId: moduleId,
      code: code.text.trim().isEmpty ? null : code.text.trim(),
      text: text.text.trim(),
    );
    await _load();
  }

  Future<void> _delete(Map<String, Object?> row) async {
    final count = (row['question_count'] ?? 0) as int;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this objective?', style: TextStyle(fontSize: 16)),
        content: Text(
          count == 0
              ? 'Nothing is linked to it.'
              : '$count questions are linked to it. They stay in the bank, just without an objective.',
          style: const TextStyle(fontSize: 13, height: 1.5),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    await Dao.deleteLearningObjective(row['id'] as int);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final totalQuestions = objectives.fold<int>(0, (s, o) => s + ((o['question_count'] ?? 0) as int));
    // A page pushed over the shell needs its own Material surface: without it
    // the text is drawn over the bare canvas with the debug highlight.
    return Scaffold(
      backgroundColor: T.canvas,
      appBar: AppBar(
        backgroundColor: T.canvas,
        foregroundColor: T.ink,
        elevation: 0,
        title: const Text('Learning objectives',
            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: 'Learning objectives',
            subtitle: 'What the semester promises to teach, and what the bank covers',
            actions: [
              TextButton(onPressed: () => AppState.I.go(4), child: const Text('Back to exams')),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: () => _edit(),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('New objective'),
              ),
            ],
          ),
          AppCard(
            title: 'Coverage',
            subtitle: '${objectives.length} objectives · $totalQuestions questions linked · $without questions with no objective',
            child: loading
                ? const Padding(padding: EdgeInsets.symmetric(vertical: 30), child: Center(child: CircularProgressIndicator()))
                : objectives.isEmpty
                    ? Text(
                        'No objectives yet. Add the ones from the course specification, then link each question to one in the question editor.',
                        style: TextStyle(fontSize: 13, color: T.muted, height: 1.55),
                      )
                    : Column(
                        children: [
                          for (final o in objectives) _row(o, totalQuestions),
                        ],
                      ),
          ),
          ],
        ),
      ),
    );
  }

  Widget _row(Map<String, Object?> o, int total) {
    final count = (o['question_count'] ?? 0) as int;
    final code = '${o['code'] ?? ''}'.trim();
    final share = total == 0 ? 0.0 : count / total;
    final color = count == 0 ? T.red : (count < 3 ? T.amber : T.green);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: T.borderSoft))),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (code.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(6)),
                        child: Text(code, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: T.indigo)),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text('${o['text']}',
                          style: TextStyle(fontSize: 12.8, color: T.ink, height: 1.4)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(_moduleName(o['module_id'] as int?),
                    style: TextStyle(fontSize: 11, color: T.muted)),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: share,
                    minHeight: 5,
                    backgroundColor: const Color(0xFFF1EADE),
                    valueColor: AlwaysStoppedAnimation(color),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('$count', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: color)),
              Text('questions', style: TextStyle(fontSize: 10, color: T.muted)),
            ],
          ),
          PopupMenuButton<String>(
            tooltip: 'Objective',
            onSelected: (v) {
              if (v == 'edit') _edit(row: o);
              if (v == 'delete') _delete(o);
            },
            itemBuilder: (ctx) => const [
              PopupMenuItem(value: 'edit', child: Text('Edit')),
              PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
    );
  }
}
