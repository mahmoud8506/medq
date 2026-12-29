import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'exam_paper.dart';
import 'generate_from_blueprint.dart';
import 'medq_dialog.dart';
import 'widgets.dart';
import 'system.dart';

/// Builds a paper: pick the modules, pull questions in, set the marks.
class ExamBuilderPage extends StatefulWidget {
  const ExamBuilderPage({super.key, this.examId});

  final int? examId;

  @override
  State<ExamBuilderPage> createState() => _ExamBuilderPageState();
}

class _ExamBuilderPageState extends State<ExamBuilderPage> {
  final title = TextEditingController();
  final code = TextEditingController();
  final duration = TextEditingController(text: '120');
  final count = TextEditingController(text: '10');

  List<Module> modules = [];
  final Set<int> pickedModules = {};
  final List<Question> chosen = [];
  final Map<int, double> marks = {};
  String form = 'A';
  List<Map<String, Object?>> forms = [];
  int? formId;
  String status = 'draft';
  String kind = 'exam';
  String type = 'all';
  String difficulty = 'any';
  String search = '';
  final searchCtrl = TextEditingController();
  List<Question> results = [];
  bool loading = true;
  bool saving = false;
  String? message;
  int? savedId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    modules = await Dao.modules_();
    if (widget.examId != null) {
      final e = await Dao.exam(widget.examId!);
      if (e != null) {
        title.text = e.title;
        code.text = e.code ?? '';
        duration.text = '${e.durationMin}';
        form = e.form;
        status = e.status;
        kind = e.kind;
        savedId = e.id;
        forms = await Dao.examForms(e.id);
        formId = forms.first['id'] as int;
        final qs = await Dao.examQuestions(e.id, formId: formId);
        chosen.addAll(qs);
        for (final q in qs) {
          marks[q.id] = q.marks;
        }
      }
    }
    if (mounted) setState(() => loading = false);
  }

  Map<String, Object?>? get _currentForm {
    for (final f in forms) {
      if (f['id'] == formId) return f;
    }
    return forms.isEmpty ? null : forms.first;
  }

  Future<void> _selectForm(int id) async {
    final id0 = savedId;
    setState(() {
      formId = id;
      chosen.clear();
      marks.clear();
      results = [];
    });
    if (id0 == null) return;
    final qs = await Dao.examQuestions(id0, formId: id);
    if (!mounted) return;
    setState(() {
      chosen.addAll(qs);
      for (final q in qs) {
        marks[q.id] = q.marks;
      }
    });
  }

  Future<void> _addForm({bool copyCurrent = false}) async {
    final id = savedId ?? await _save();
    if (id == null) return;
    final letter = String.fromCharCode(65 + forms.length);
    final newId = copyCurrent
        ? await Dao.duplicateExamForm(id, formId ?? forms.first['id'] as int, 'Form $letter')
        : await Dao.addExamForm(id, 'Form $letter');
    forms = await Dao.examForms(id);
    await _selectForm(newId);
    if (mounted) setState(() {});
  }

  Future<void> _renameForm() async {
    final id = formId;
    if (id == null) return;
    final current = forms.firstWhere((f) => f['id'] == id, orElse: () => forms.first);
    final c = TextEditingController(text: '${current['name']}');
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => MedqDialog(
        title: 'Rename this form',
        saveLabel: 'Save',
        onCancel: () => Navigator.pop(ctx),
        onSave: () => Navigator.pop(ctx, c.text),
        child: TextField(
            controller: c,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Form name')),
      ),
    );
    if (name == null || name.trim().isEmpty) return;
    await Dao.renameExamForm(id, name.trim());
    forms = await Dao.examForms(savedId!);
    if (mounted) setState(() {});
  }

  Future<void> _deleteForm() async {
    final id = formId;
    if (id == null || forms.length < 2) return;
    await Dao.deleteExamForm(id);
    forms = await Dao.examForms(savedId!);
    await _selectForm(forms.first['id'] as int);
    if (mounted) setState(() {});
  }

  /// The blueprint: how many questions each topic of the term should give.
  /// Saved per term, and used to fill the current form in one go.
  Future<void> _blueprint() async {
    final termId = AppState.I.currentTermId;
    if (termId == null) {
      setState(() => message = 'Pick a semester first.');
      return;
    }
    final targets = await Dao.blueprintTargets(termId);
    final rows = <Map<String, Object?>>[];
    for (final m in modules) {
      final topics = await Dao.topics(m.id);
      for (final t in topics) {
        rows.add({
          'label': '${m.code} · ${t.name}',
          'topicId': t.id,
          'controller': TextEditingController(text: '${targets[t.id] ?? 0}'),
          'available': t.questionCount,
        });
      }
    }
    if (!mounted) return;
    if (rows.isEmpty) {
      setState(() => message = 'This semester has no topics yet.');
      return;
    }
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: const Text('Blueprint from the course specification'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Set how many questions each topic gives to the exam. Saved with the semester, and the exam can be filled from it in one click.',
                  style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.5),
                ),
                const SizedBox(height: 12),
                for (final r in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(child: Text('${r['label']}', style: const TextStyle(fontSize: 12.5))),
                        Text('${r['available']} in bank',
                            style: TextStyle(fontSize: 10.5, color: T.faint)),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 64,
                          child: TextField(
                            controller: r['controller'] as TextEditingController,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(isDense: true),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save blueprint')),
        ],
      ),
    );
    if (saved != true) return;
    final counts = <int, int>{};
    for (final r in rows) {
      final n = int.tryParse((r['controller'] as TextEditingController).text.trim()) ?? 0;
      if (n > 0) counts[r['topicId'] as int] = n;
    }
    await Dao.saveBlueprintTargets(termId, counts);
    if (mounted) setState(() => message = 'Blueprint saved: ${counts.values.fold<int>(0, (a, b) => a + b)} questions across ${counts.length} topics.');
  }

  /// Fill the current form from the saved blueprint.
  Future<void> _fillFromBlueprint() async {
    final termId = AppState.I.currentTermId;
    if (termId == null) return;
    final counts = await Dao.blueprintTargets(termId);
    if (counts.isEmpty) {
      setState(() => message = 'No blueprint saved for this semester yet.');
      return;
    }
    var added = 0;
    for (final entry in counts.entries) {
      final list = await Dao.randomQuestions(topicId: entry.key, count: entry.value, type: type == 'all' ? null : type);
      for (final q in list) {
        if (!chosen.any((c) => c.id == q.id)) {
          chosen.add(q);
          added++;
        }
      }
    }
    if (mounted) {
      setState(() => message = 'Added ${added == 1 ? '1 question' : '$added questions'} from the blueprint.');
    }
  }

  /// A mix by specification: so many from the chapters picked above, and so
  /// many from the questions students miss most often.
  Future<void> _addMix() async {
    final fromChapters = TextEditingController(text: '20');
    final fromMissed = TextEditingController(text: '5');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: const Text('Pick a mix'),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Take a set number from the chapters chosen above, and another set from the questions students get wrong most often. The exam keeps both, in the order they are added.',
                style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.5),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: fromChapters,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'From the chapters'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: fromMissed,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'From the most missed'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add them')),
        ],
      ),
    );
    if (ok != true) return;
    final a = int.tryParse(fromChapters.text.trim()) ?? 0;
    final b = int.tryParse(fromMissed.text.trim()) ?? 0;
    var added = 0;
    if (a > 0) {
      final list = await Dao.randomQuestions(
        moduleIds: pickedModules.toList(),
        count: a,
        type: type == 'all' ? null : type,
        difficulty: difficulty == 'any' ? null : difficulty,
      );
      for (final q in list) {
        if (!chosen.any((c) => c.id == q.id)) {
          chosen.add(q);
          added++;
        }
      }
    }
    if (b > 0) {
      final rows = await Dao.mostMissed(limit: b);
      for (final r in rows) {
        final id = (r['id'] as num?)?.toInt();
        if (id == null) continue;
        if (chosen.any((c) => c.id == id)) continue;
        final full = await Dao.question(id);
        if (full == null) continue;
        chosen.add(full);
        added++;
      }
    }
    if (!mounted) return;
    setState(() => message = added == 0
        ? 'Nothing to add yet: answer some questions first, or pick more chapters.'
        : 'Added $added questions: $a from the chapters, up to $b from the most missed.');
  }

  Future<void> _addRandom() async {
    final n = int.tryParse(count.text.trim()) ?? 10;
    final list = await Dao.randomQuestions(
      moduleIds: pickedModules.toList(),
      count: n,
      type: type == 'all' ? null : type,
      difficulty: difficulty == 'any' ? null : difficulty,
    );
    setState(() {
      for (final q in list) {
        if (!chosen.any((c) => c.id == q.id)) chosen.add(q);
      }
      message = 'Added ${list.length == 1 ? '1 question' : '${list.length} questions'}';
    });
  }

  Future<void> _searchQuestions(String text) async {
    search = text;
    if (text.trim().length < 2) {
      setState(() => results = []);
      return;
    }
    final list = await Dao.questions(QuestionFilter(query: text.trim(), limit: 12));
    if (mounted) setState(() => results = list);
  }

  double marksOf(Question q) => marks[q.id] ?? q.marks;

  double get totalMarks => chosen.fold(0, (sum, q) => sum + marksOf(q));

  /// Deletes the whole exam with its forms and its question order, after asking.
  Future<void> _deleteExam() async {
    final id = savedId;
    if (id == null) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: const Text('Delete this exam?'),
        content: const Text('The exam and its forms are deleted. The questions themselves stay in the bank.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (yes != true) return;
    await Dao.deleteExam(id);
    AppState.I.refresh();
    AppState.I.closeEditor();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Exam deleted.')));
    }
  }

  Future<int?> _save({bool goToPaper = false}) async {
    if (title.text.trim().isEmpty) {
      setState(() => message = 'Give the exam a title first.');
      return null;
    }
    setState(() => saving = true);
    final id = await Dao.saveExam(
      id: savedId,
      title: title.text.trim(),
      code: code.text.trim().isEmpty ? null : code.text.trim(),
      durationMin: int.tryParse(duration.text.trim()) ?? 120,
      form: form,
      status: status,
      totalMarks: totalMarks,
      kind: kind,
    );
    // An exam always has at least one form; a new exam gets Form A.
    final list = await Dao.examForms(id);
    formId ??= list.first['id'] as int;
    forms = list;
    await Dao.setExamQuestions(id, [for (final q in chosen) q.id],
        marks: [for (final q in chosen) marksOf(q)], formId: formId);
    savedId = id;
    if (mounted) {
      setState(() {
        saving = false;
        message = 'Saved';
      });
      AppState.I.refresh();
    }
    if (goToPaper) AppState.I.openPaper(id);
    return id;
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: savedId == null ? 'New exam' : 'Edit exam',
            subtitle: 'Pick the questions, set the marks, then preview the paper',
            actions: [
              ActionTile(Icons.visibility_outlined,
                  tooltip: 'Preview the paper', onTap: saving ? null : () => _save(goToPaper: true)),
              if (savedId != null)
                ActionTile(Icons.delete_outline,
                    tooltip: 'Delete exam', onTap: saving ? null : _deleteExam),
            ],
          ),
          if (message != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(color: T.greenSoft, borderRadius: BorderRadius.circular(10)),
                child: Text(message!, style: TextStyle(fontSize: 12, color: T.green)),
              ),
            ),
          AppCard(
            title: 'Exam details',
            child: LayoutBuilder(builder: (context, c) {
              final wide = c.maxWidth >= 620;
              final titleField = TextField(controller: title, decoration: const InputDecoration(labelText: 'Title'));
              final codeField = TextField(controller: code, decoration: const InputDecoration(labelText: 'Code'));
              final durationField = TextField(
                controller: duration,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Duration (minutes)'),
              );
              final formField = DropdownButtonFormField<String>(
                initialValue: form,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Form'),
                items: const [
                  DropdownMenuItem(value: 'A', child: Text('Form A')),
                  DropdownMenuItem(value: 'B', child: Text('Form B')),
                ],
                onChanged: (v) => setState(() => form = v ?? 'A'),
              );
              final statusField = DropdownButtonFormField<String>(
                initialValue: status,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Status'),
                items: const [
                  DropdownMenuItem(value: 'draft', child: Text('Draft')),
                  DropdownMenuItem(value: 'published', child: Text('Published')),
                ],
                onChanged: (v) => setState(() => status = v ?? 'draft'),
              );
              final kindField = DropdownButtonFormField<String>(
                initialValue: kind,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Exam or mock'),
                items: const [
                  DropdownMenuItem(value: 'exam', child: Text('Exam')),
                  DropdownMenuItem(value: 'mock', child: Text('Mock exam')),
                ],
                onChanged: (v) => setState(() => kind = v ?? 'exam'),
              );
              if (!wide) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    titleField,
                    const SizedBox(height: 14),
                    codeField,
                    const SizedBox(height: 14),
                    durationField,
                    const SizedBox(height: 14),
                    formField,
                    const SizedBox(height: 14),
                    statusField,
                    const SizedBox(height: 14),
                    kindField,
                  ],
                );
              }
              return Column(
                children: [
                  Row(
                    children: [
                      Expanded(flex: 3, child: titleField),
                      const SizedBox(width: 12),
                      Expanded(flex: 2, child: codeField),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(flex: 3, child: durationField),
                      const SizedBox(width: 12),
                      Expanded(flex: 2, child: formField),
                      const SizedBox(width: 12),
                      Expanded(flex: 2, child: statusField),
                      const SizedBox(width: 12),
                      Expanded(flex: 2, child: kindField),
                    ],
                  ),
                ],
              );
            }),
          ),
          const SizedBox(height: 16),
          AppCard(
            title: 'Forms',
            subtitle: 'Each form is its own paper with the same exam details',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    for (final f in forms)
                      ChoiceChip(
                        label: Text('${f['name']}', style: const TextStyle(fontSize: 12)),
                        selected: formId == f['id'],
                        onSelected: (_) => _selectForm(f['id'] as int),
                      ),
                    TextButton.icon(
                      onPressed: () => _addForm(),
                      icon: const Icon(Icons.add, size: 15),
                      label: const Text('Add form'),
                    ),
                    TextButton.icon(
                      onPressed: () => _addForm(copyCurrent: true),
                      icon: const Icon(Icons.copy_all_outlined, size: 15),
                      label: const Text('Duplicate this form'),
                    ),
                    if (formId != null) ...[
                      TextButton(onPressed: _renameForm, child: const Text('Rename')),
                      if (forms.length > 1)
                        TextButton(
                          onPressed: _deleteForm,
                          child: Text('Delete form', style: TextStyle(color: T.red)),
                        ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Questions below belong to ${forms.isEmpty ? 'this form' : forms.firstWhere((f) => f['id'] == formId, orElse: () => forms.first)['name']}.',
                  style: TextStyle(fontSize: 12, color: T.muted),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 16,
                  runSpacing: 4,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Checkbox(
                          value: (_currentForm?['shuffle_questions'] ?? 0) == 1,
                          onChanged: (v) async {
                            final id = formId;
                            if (id == null) return;
                            await Dao.setExamFormShuffle(id, questions: v == true);
                            forms = await Dao.examForms(savedId!);
                            if (mounted) setState(() {});
                          },
                        ),
                        const Text('Shuffle the questions', style: TextStyle(fontSize: 12.5)),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Checkbox(
                          value: (_currentForm?['shuffle_options'] ?? 0) == 1,
                          onChanged: (v) async {
                            final id = formId;
                            if (id == null) return;
                            await Dao.setExamFormShuffle(id, options: v == true);
                            forms = await Dao.examForms(savedId!);
                            if (mounted) setState(() {});
                          },
                        ),
                        const Text('Shuffle the answer options', style: TextStyle(fontSize: 12.5)),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            title: 'Add questions',
            subtitle: 'Random from the modules you pick, or search for one',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in modules)
                      FilterChip(
                        label: Text('${m.code} · ${m.name}', style: const TextStyle(fontSize: 11.5)),
                        selected: pickedModules.contains(m.id),
                        selectedColor: T.indigoSoft,
                        checkmarkColor: T.indigo,
                        onSelected: (v) => setState(() {
                          if (v) {
                            pickedModules.add(m.id);
                          } else {
                            pickedModules.remove(m.id);
                          }
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    SizedBox(
                      width: 110,
                      child: TextField(
                        controller: count,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'How many'),
                      ),
                    ),
                    SizedBox(
                      width: 190,
                      child: DropdownButtonFormField<String>(
                        initialValue: type,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Type'),
                        items: const [
                          DropdownMenuItem(value: 'all', child: Text('MCQ and True/False')),
                          DropdownMenuItem(value: 'mcq', child: Text('MCQ only')),
                          DropdownMenuItem(value: 'tf', child: Text('True / False only')),
                          DropdownMenuItem(value: 'essay', child: Text('Essay only')),
                        ],
                        onChanged: (v) => setState(() => type = v ?? 'all'),
                      ),
                    ),
                    SizedBox(
                      width: 150,
                      child: DropdownButtonFormField<String>(
                        initialValue: difficulty,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Difficulty'),
                        items: const [
                          DropdownMenuItem(value: 'any', child: Text('Any')),
                          DropdownMenuItem(value: 'easy', child: Text('Easy')),
                          DropdownMenuItem(value: 'medium', child: Text('Medium')),
                          DropdownMenuItem(value: 'hard', child: Text('Hard')),
                        ],
                        onChanged: (v) => setState(() => difficulty = v ?? 'any'),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: _addRandom,
                      icon: const Icon(Icons.shuffle, size: 17),
                      label: const Text('Add random'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _blueprint,
                      icon: const Icon(Icons.table_chart_outlined, size: 16),
                      label: const Text('Blueprint'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _fillFromBlueprint,
                      icon: const Icon(Icons.playlist_add_check, size: 16),
                      label: const Text('Fill from blueprint'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _addMix,
                      icon: const Icon(Icons.tune, size: 16),
                      label: const Text('Pick a mix'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final ok = await generateExamFromBlueprint(context, examId: savedId);
                        if (!ok || !mounted) return;
                        final list = await Dao.examQuestions(savedId!);
                        setState(() {
                          chosen
                            ..clear()
                            ..addAll(list);
                          marks.clear();
                          for (final q in list) {
                            marks[q.id] = q.marks;
                          }
                        });
                      },
                      icon: const Icon(Icons.auto_awesome, size: 16),
                      label: const Text('Generate from blueprint'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                LayoutBuilder(builder: (context, c) => SizedBox(
                      width: c.maxWidth < 520 ? c.maxWidth : 520,
                      child: SearchField(
                          controller: searchCtrl,
                          hint: 'Search the bank to add one question',
                          width: c.maxWidth < 520 ? c.maxWidth : 520,
                          onChanged: _searchQuestions),
                    )),
                if (results.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 10),
                    decoration: BoxDecoration(border: Border.all(color: T.border), borderRadius: BorderRadius.circular(10)),
                    child: Column(
                      children: [
                        for (final q in results)
                          InkWell(
                            onTap: () => setState(() {
                              if (!chosen.any((c) => c.id == q.id)) chosen.add(q);
                              results = [];
                            }),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(q.text, style: TextStyle(fontSize: 12.5, color: T.ink, height: 1.35)),
                                  ),
                                  Pill.type(q.type),
                                  const SizedBox(width: 8),
                                  Icon(Icons.add, size: 16, color: T.indigo),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            title: 'Questions in this paper',
            subtitle: '${chosen.length == 1 ? '1 question' : '${chosen.length} questions'} · ${totalMarks.toStringAsFixed(0)} marks',
            child: chosen.isEmpty
                ? const EmptyState(
                    icon: Icons.playlist_add,
                    title: 'No questions yet',
                    message: 'Add random questions from the modules above, or search for a specific one.',
                  )
                : Column(
                    children: [
                      for (var i = 0; i < chosen.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              SizedBox(width: 26, child: Text('${i + 1}', style: TextStyle(fontSize: 11.5, color: T.faint))),
                              Expanded(
                                child: Text(chosen[i].text,
                                    style: TextStyle(fontSize: 12.5, color: T.ink, height: 1.4)),
                              ),
                              const SizedBox(width: 8),
                              Pill.type(chosen[i].type),
                              const SizedBox(width: 10),
                              SizedBox(
                                width: 62,
                                child: TextFormField(
                                  initialValue: marksOf(chosen[i]).toStringAsFixed(0),
                                  keyboardType: TextInputType.number,
                                  style: const TextStyle(fontSize: 12),
                                  decoration: const InputDecoration(labelText: 'Marks', isDense: true, contentPadding: EdgeInsets.symmetric(vertical: 6, horizontal: 6)),
                                  onChanged: (v) => setState(() => marks[chosen[i].id] = double.tryParse(v.trim()) ?? 1),
                                ),
                              ),
                              const SizedBox(width: 6),
                              IconButton(
                                tooltip: 'Move up',
                                onPressed: i == 0
                                    ? null
                                    : () => setState(() {
                                          final q = chosen.removeAt(i);
                                          chosen.insert(i - 1, q);
                                        }),
                                icon: const Icon(Icons.arrow_upward, size: 16),
                              ),
                              IconButton(
                                tooltip: 'Move down',
                                onPressed: i == chosen.length - 1
                                    ? null
                                    : () => setState(() {
                                          final q = chosen.removeAt(i);
                                          chosen.insert(i + 1, q);
                                        }),
                                icon: const Icon(Icons.arrow_downward, size: 16),
                              ),
                              IconButton(
                                tooltip: 'Remove',
                                onPressed: () => setState(() => chosen.removeAt(i)),
                                icon: Icon(Icons.close, size: 16, color: T.muted),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 16),
          if (savedId != null)
            AppCard(
              title: 'Paper',
              subtitle: 'A4 preview with the university header, then Word or Excel',
              child: Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: () => AppState.I.openPaper(savedId!),
                  icon: const Icon(Icons.description_outlined, size: 17),
                  label: const Text('Open the paper'),
                ),
              ),
            ),
        ],
      ),
      ),
    ),
        EditorSaveBar(
          saveLabel: 'Save exam',
          onSave: () => _save(),
          onCancel: () => AppState.I.closeEditor(),
          busy: saving,
        ),
      ],
    );
  }
}
