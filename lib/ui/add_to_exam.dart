import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'system.dart';

/// Puts one question into a paper: an exam or a mock exam, either one that
/// already exists or a new one made for it. The topic page's Mock exam and
/// Exam blocks are built from what this writes, so a question flagged here
/// shows up there and on the question itself.
Future<void> addQuestionToExamSheet(BuildContext context, Question q,
    {bool initialMock = false}) async {
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: T.canvas,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (ctx) => _AddToExamSheet(question: q, initialMock: initialMock),
  );
}

class _AddToExamSheet extends StatefulWidget {
  final Question question;
  final bool initialMock;
  const _AddToExamSheet({required this.question, this.initialMock = false});

  @override
  State<_AddToExamSheet> createState() => _AddToExamSheetState();
}

class _AddToExamSheetState extends State<_AddToExamSheet> {
  bool mock = false;
  bool loading = true;
  List<ExamRow> papers = const [];

  @override
  void initState() {
    super.initState();
    mock = widget.initialMock;
    _load();
  }

  Future<void> _load() async {
    final all = await Dao.exams();
    if (!mounted) return;
    setState(() {
      papers = [
        for (final e in all)
          if ((e.kind == 'mock') == mock) e
      ];
      loading = false;
    });
  }

  Future<void> _pick(bool asMock) async {
    if (asMock == mock) return;
    setState(() {
      mock = asMock;
      loading = true;
    });
    await _load();
  }

  Future<void> _addTo(ExamRow paper) async {
    final added = await Dao.addQuestionToExam(paper.id, widget.question.id);
    if (!mounted) return;
    Navigator.pop(context);
    AppState.I.refresh();
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(SnackBar(
      content: Text(added
          ? 'Added to ${paper.title}'
          : 'This question is already in ${paper.title}'),
      action: SnackBarAction(
          label: 'Open', onPressed: () => AppState.I.openPaper(paper.id)),
    ));
  }

  /// A new paper of the kind on screen, with this question as its first one.
  /// The paper is made empty first, so nothing is half-saved if the insert
  /// fails: the sheet reports it and the paper is still there to open.
  Future<void> _newPaper() async {
    final title = await _askTitle(mock ? 'New mock exam' : 'New exam');
    if (title == null) return;
    final id = await Dao.saveExam(
      title: title,
      kind: mock ? 'mock' : 'exam',
      status: 'draft',
    );
    await Dao.addQuestionToExam(id, widget.question.id);
    if (!mounted) return;
    Navigator.pop(context);
    AppState.I.refresh();
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(SnackBar(
      content: Text('$title made, with this question in it'),
      action:
          SnackBarAction(label: 'Open', onPressed: () => AppState.I.openPaper(id)),
    ));
  }

  Future<String?> _askTitle(String initial) async {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(mock ? 'New mock exam' : 'New exam',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Paper name'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, c.text.trim()),
              child: const Text('Make it')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.question.code ?? 'this question';
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Add $name to a paper',
                style: TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w700, color: T.ink)),
            const SizedBox(height: 4),
            Text('Pick the kind of paper, then the paper itself.',
                style: TextStyle(fontSize: 11.5, color: T.muted)),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final kind in [false, true])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(kind ? 'Mock exam' : 'Exam',
                          style: const TextStyle(fontSize: 11.5)),
                      selected: mock == kind,
                      onSelected: (_) => _pick(kind),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (loading)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              if (papers.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                      mock
                          ? 'No mock exam yet. Make one below and this question goes in it.'
                          : 'No exam yet. Make one below and this question goes in it.',
                      style: TextStyle(fontSize: 11.5, color: T.muted)),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 260),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final p in papers)
                        InkWell(
                          onTap: () => _addTo(p),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            child: Row(
                              children: [
                                Icon(
                                    p.kind == 'mock'
                                        ? Icons.science_outlined
                                        : Icons.description_outlined,
                                    size: 16,
                                    color: p.kind == 'mock' ? T.amber : T.indigo),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(p.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                              color: T.ink)),
                                      Text(
                                          '${count(p.questionCount, 'question')} · ${p.durationMin} min · ${p.status}',
                                          style: TextStyle(
                                              fontSize: 10.5, color: T.muted)),
                                    ],
                                  ),
                                ),
                                Icon(Icons.add_circle_outline,
                                    size: 17, color: T.indigo),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 6),
              Divider(height: 1, color: T.borderSoft),
              const SizedBox(height: 6),
              TextButton.icon(
                onPressed: _newPaper,
                icon: const Icon(Icons.add, size: 16),
                label: Text(mock ? 'Make a new mock exam' : 'Make a new exam'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
