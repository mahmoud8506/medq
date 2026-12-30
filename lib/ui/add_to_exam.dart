import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'system.dart';

/// Puts questions into a paper: an exam or a mock exam, either one that
/// already exists or a new one made for them. The topic page's Mock exam and
/// Exam blocks are built from what this writes, so a question flagged here
/// shows up there and on the question itself.
///
/// Returns true when at least one question went in, so the page that called it
/// can reload and show the mark.
Future<bool> addQuestionsToExamSheet(BuildContext context, List<Question> qs,
    {bool initialMock = false}) async {
  if (qs.isEmpty) return false;
  final added = await showModalBottomSheet<bool>(
    context: context,
    backgroundColor: T.canvas,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
    builder: (ctx) => _AddToExamSheet(questions: qs, initialMock: initialMock),
  );
  return added ?? false;
}

/// One question at a time: the same sheet, with one in it.
Future<bool> addQuestionToExamSheet(BuildContext context, Question q,
    {bool initialMock = false}) =>
    addQuestionsToExamSheet(context, [q], initialMock: initialMock);

/// The "add to an exam" control that sits beside a question wherever a
/// question is shown: the same sheet, the same "added / already there"
/// confirmation, and the page reloads so the mark appears at once.
class AddToExamButton extends StatelessWidget {
  final Question question;
  final Future<void> Function()? onAdded;
  final double size;

  const AddToExamButton({
    super.key,
    required this.question,
    this.onAdded,
    this.size = 17,
  });

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Add to an exam',
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      padding: EdgeInsets.zero,
      onPressed: () async {
        final added = await addQuestionToExamSheet(context, question);
        if (added) await onAdded?.call();
      },
      icon: Icon(Icons.playlist_add, size: size, color: T.muted),
    );
  }
}

class _AddToExamSheet extends StatefulWidget {
  final List<Question> questions;
  final bool initialMock;
  const _AddToExamSheet({required this.questions, this.initialMock = false});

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
    var added = 0;
    for (final q in widget.questions) {
      if (await Dao.addQuestionToExam(paper.id, q.id)) added++;
    }
    if (!mounted) return;
    final skipped = widget.questions.length - added;
    Navigator.pop(context, added > 0);
    AppState.I.refresh();
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(SnackBar(
      content: Text(added == 0
          ? (widget.questions.length == 1
              ? 'This question is already in ${paper.title}'
              : 'All of them are already in ${paper.title}')
          : '${count(added, 'question')} added to ${paper.title}'
              '${skipped == 0 ? '' : ' · $skipped already there'}'),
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
    for (final q in widget.questions) {
      await Dao.addQuestionToExam(id, q.id);
    }
    if (!mounted) return;
    Navigator.pop(context, true);
    AppState.I.refresh();
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(SnackBar(
      content: Text(widget.questions.length == 1
          ? '$title made, with this question in it'
          : '$title made, with ${count(widget.questions.length, 'question')} in it'),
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
    final name = widget.questions.length == 1
        ? (widget.questions.first.code ?? 'this question')
        : count(widget.questions.length, 'question');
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
