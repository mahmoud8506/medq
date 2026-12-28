import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'medq_dialog.dart';

const _bloomOrder = ['Remember', 'Understand', 'Apply', 'Analyze', 'Evaluate', 'Create'];

/// One topic's share of the generated exam.
class _Plan {
  final Topic topic;
  final Module module;
  final int target;
  final List<Question> pool;
  final List<Question> picked = [];
  int get short => target - picked.length;
  _Plan(this.topic, this.module, this.target, this.pool);
}

/// Builds an exam from the semester's blueprint: each topic gives the number of
/// questions the blueprint asks for, spread across Bloom levels, and the shortfall
/// is named before anything is saved.
///
/// When [examId] is given the questions are appended to that exam; otherwise a
/// new exam is created and opened.
Future<bool> generateExamFromBlueprint(BuildContext context, {int? examId}) async {
  final termId = AppState.I.currentTermId;
  final term = AppState.I.currentTerm;
  if (termId == null) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pick a semester first.')));
    return false;
  }
  final targets = await Dao.blueprintTargets(termId);
  if (targets.isEmpty) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('No blueprint saved for this semester yet.')));
    return false;
  }
  final modules = await Dao.modules_();
  final plans = <_Plan>[];
  for (final m in modules) {
    final topics = await Dao.topics(m.id);
    for (final t in topics) {
      final target = targets[t.id] ?? 0;
      if (target <= 0) continue;
      final pool = await Dao.questions(QuestionFilter(topicId: t.id, limit: 400));
      plans.add(_Plan(t, m, target, pool));
    }
  }
  if (plans.isEmpty) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('The blueprint points at topics this semester no longer has.')));
    return false;
  }

  // Spread each topic across its Bloom levels: take the least used level first,
  // walking the canonical order, so a topic with five questions is not five
  // Remember items.
  for (final p in plans) {
    final byLevel = <String, List<Question>>{};
    for (final q in p.pool) {
      final level = (q.bloom ?? '').isEmpty ? 'Remember' : q.bloom!;
      byLevel.putIfAbsent(level, () => []).add(q);
    }
    final order = [
      ..._bloomOrder.where(byLevel.containsKey),
      ...byLevel.keys.where((k) => !_bloomOrder.contains(k)),
    ];
    var i = 0;
    while (p.picked.length < p.target && i < p.target * 12) {
      final level = order[i % order.length];
      final list = byLevel[level]!;
      if (list.isNotEmpty) p.picked.add(list.removeAt(0));
      i++;
      if (order.every((l) => byLevel[l]!.isEmpty)) break;
    }
  }

  final totalTarget = plans.fold<int>(0, (a, p) => a + p.target);
  final totalPicked = plans.fold<int>(0, (a, p) => a + p.picked.length);
  final marks = plans.fold<double>(0, (a, p) => a + p.picked.fold<double>(0, (b, q) => b + q.marks));
  final short = plans.where((p) => p.short > 0).toList();

  if (!context.mounted) return false;
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => MedqAlertDialog(
      title: const Text('Generate from the blueprint', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$totalPicked of $totalTarget questions · ${marks.toStringAsFixed(0)} marks · spread across Bloom levels',
                style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.5),
              ),
              if (short.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: T.amberSoft, borderRadius: BorderRadius.circular(8)),
                  child: Text(
                    '${short.length} topic(s) cannot fill their share - the bank is short there. '
                    'Those questions stay unfilled so nothing is invented.',
                    style: TextStyle(fontSize: 11.5, color: const Color(0xFFA9701F), height: 1.45),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              for (final p in plans)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('${p.module.code} · ${p.topic.name}',
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                      ),
                      Text(
                        '${p.picked.length} of ${p.target}',
                        style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: p.short > 0 ? T.red : T.green),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                'Questions are taken at random from each topic. Open the exam afterwards to swap or lock any of them.',
                style: TextStyle(fontSize: 11, color: T.faint, height: 1.45),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          onPressed: totalPicked == 0 ? null : () => Navigator.pop(ctx, true),
          child: Text(examId == null ? 'Create the exam' : 'Add to the exam'),
        ),
      ],
    ),
  );
  if (go != true) return false;

  final ids = [for (final p in plans) for (final q in p.picked) q.id];
  final qmarks = [for (final p in plans) for (final q in p.picked) q.marks];
  int id;
  String title;
  if (examId != null) {
    id = examId;
    final rows = await Dao.examForms(id);
    final formId = rows.isEmpty ? null : rows.first['id'] as int;
    final existing = await Dao.examQuestions(id);
    final existingIds = existing.map((q) => q.id).toList();
    final addIds = ids.where((q) => !existingIds.contains(q)).toList();
    final addMarks = <double>[
      for (var i = 0; i < ids.length; i++)
        if (addIds.contains(ids[i])) qmarks[i],
    ];
    await Dao.setExamQuestions(id, [...existingIds, ...addIds],
        marks: [
          for (final q in existing) q.marks,
          ...addMarks,
        ],
        formId: formId);
    title = 'the exam';
  } else {
    title = 'Generated exam · ${term?.name ?? 'semester'}';
    id = await Dao.saveExam(
      title: title,
      durationMin: 120,
      status: 'draft',
      totalMarks: marks,
      kind: 'exam',
    );
    final rows = await Dao.examForms(id);
    final formId = rows.isEmpty ? null : rows.first['id'] as int;
    await Dao.setExamQuestions(id, ids, marks: qmarks, formId: formId);
  }
  AppState.I.refresh();
  if (!context.mounted) return true;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(examId == null
        ? 'Created "$title" with $totalPicked questions.${short.isEmpty ? '' : ' ${short.length} topic(s) short.'}'
        : 'Added $totalPicked questions to the exam.'),
  ));
  if (examId == null) AppState.I.openPaper(id);
  return true;
}
