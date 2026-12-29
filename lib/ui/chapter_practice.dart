import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'system.dart';
import 'widgets.dart';

/// The practice block that closes every chapter: the questions of this
/// chapter's topic, one at a time, marked as soon as an answer is picked, with
/// the score at the end and the chance to go again.
class ChapterPracticeCard extends StatefulWidget {
  final Topic topic;

  /// Drawn straight on the book page: no card, no title row, just the
  /// questions that close the chapter.
  final bool flat;

  const ChapterPracticeCard({super.key, required this.topic, this.flat = false});

  @override
  State<ChapterPracticeCard> createState() => _ChapterPracticeCardState();
}

class _ChapterPracticeCardState extends State<ChapterPracticeCard> {
  bool loading = true;
  List<Question> pool = const [];
  List<Question> run = const [];
  int index = 0;
  /// Every question of the chapter, of any type: the number the footer shows.
  int total = 0;
  int? picked;
  bool answered = false;
  bool finished = false;
  int score = 0;
  int? attemptId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    // One query for the chapter's questions: every type counts towards the
    // number shown, and the ones that can be marked on the spot are the choice
    // questions, so the header and the footer never disagree.
    final all = await Dao.randomQuestions(
        topicId: widget.topic.id, count: 500, anyType: true);
    if (!mounted) return;
    setState(() {
      pool = all.where((q) => q.options.isNotEmpty).toList();
      total = all.length;
      loading = false;
    });
  }

  Future<void> _start() async {
    if (pool.isEmpty) {
      // A tap that can do nothing has to say so, or the button reads as dead.
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'No practice questions on this chapter yet. Add a choice question to this topic and it closes the chapter here.')));
      }
      return;
    }
    final list = List<Question>.from(pool)..shuffle();
    final take = list.take(10).toList();
    try {
      attemptId = await Dao.startAttempt(
          mode: 'practice', questionIds: take.map((q) => q.id).toList());
    } catch (_) {
      attemptId = null;
    }
    if (!mounted) return;
    setState(() {
      run = take;
      index = 0;
      picked = null;
      answered = false;
      finished = false;
      score = 0;
    });
  }

  Future<void> _answer(int optionIndex) async {
    if (answered) return;
    final q = run[index];
    final correct = optionIndex < q.options.length && q.options[optionIndex].isCorrect;
    if (attemptId != null) {
      try {
        await Dao.recordAnswer(attemptId!, q.id,
            answer: q.options[optionIndex].label,
            correct: correct,
            marks: correct ? q.marks : 0);
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      picked = optionIndex;
      answered = true;
      if (correct) score++;
    });
  }

  Future<void> _next() async {
    if (index + 1 >= run.length) {
      if (attemptId != null) {
        try {
          await Dao.finishAttempt(attemptId!,
              score: score.toDouble(), total: run.length.toDouble());
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() => finished = true);
      return;
    }
    setState(() {
      index++;
      picked = null;
      answered = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.flat) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Questions on this chapter',
                  style: TextStyle(
                      fontSize: 10,
                      letterSpacing: 1.4,
                      fontWeight: FontWeight.w700,
                      color: T.indigo)),
              const Spacer(),
              if (!loading && total > 0)
                Text('$total',
                    style: TextStyle(fontSize: 11, color: T.muted)),
            ],
          ),
          const SizedBox(height: 10),
          if (loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (pool.isEmpty)
            Text(
              'No practice questions on this chapter yet. Add choice questions to this topic and they close the chapter here.',
              style: TextStyle(fontSize: 12.5, height: 1.55, color: T.muted),
            )
          else if (finished)
            _result()
          else if (run.isEmpty)
            _intro()
          else
            _question(),
        ],
      );
    }
    return AppCard(
      title: 'Practice this chapter',
      subtitle: loading
          ? 'Loading the questions of this topic'
          : '${count(total == 0 ? pool.length : total, 'question')} on ${widget.topic.name}',
      stackTrailingWhenNarrow: true,
      trailing: loading || pool.isEmpty
          ? null
          : TextButton.icon(
              onPressed: () => AppState.I.practiceTopic(
                  widget.topic.id, widget.topic.name),
              icon: const Icon(Icons.open_in_new, size: 15),
              label: const Text('Full practice'),
            ),
      child: loading
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Center(child: CircularProgressIndicator()),
            )
          : pool.isEmpty
              ? EmptyState(
                  icon: Icons.help_outline_rounded,
                  title: 'No practice questions yet',
                  message:
                      'Add choice questions to this topic and they will be here, at the end of the chapter.',
                  action: TextButton.icon(
                    onPressed: () => AppState.I.newQuestion(
                        moduleId: widget.topic.moduleId,
                        topicId: widget.topic.id),
                    icon: const Icon(Icons.add, size: 15),
                    label: const Text('Add a question'),
                  ),
                )
              : finished
                  ? _result()
                  : run.isEmpty
                      ? _intro()
                      : _question(),
    );
  }

  Widget _intro() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Answer the questions of this chapter one by one. Each answer is marked at once, '
          'and the score comes at the end.',
          style: TextStyle(fontSize: 12.5, height: 1.55, color: T.muted),
        ),
        const SizedBox(height: 12),
        // The same filled button as every other page - same height, same
        // radius, same text - but it sits in the reading column instead of
        // running the full width of it, so it no longer dwarfs the prose.
        Align(
          alignment: Alignment.centerLeft,
          child: SizedBox(
            width: 210,
            child: PrimaryAction(
              label: 'Start practice',
              icon: Icons.play_arrow_rounded,
              onTap: _start,
            ),
          ),
        ),
      ],
    );
  }

  Widget _question() {
    final q = run[index];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text('Question ${index + 1} of ${run.length}',
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: T.muted)),
            const Spacer(),
            Pill.type(q.type),
          ],
        ),
        const SizedBox(height: 8),
        Text(q.text,
            style: TextStyle(fontSize: 13.5, height: 1.5, color: T.ink)),
        const SizedBox(height: 10),
        for (var i = 0; i < q.options.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: InkWell(
              onTap: answered ? null : () => _answer(i),
              borderRadius: BorderRadius.circular(9),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                decoration: BoxDecoration(
                  color: !answered
                      ? T.card
                      : q.options[i].isCorrect
                          ? T.greenSoft
                          : (picked == i ? T.redSoft : T.card),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: !answered
                        ? T.border
                        : q.options[i].isCorrect
                            ? T.green
                            : (picked == i ? T.red : T.border),
                  ),
                ),
                child: Row(
                  children: [
                    Text(q.options[i].label,
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: T.muted)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(q.options[i].text,
                          style: TextStyle(
                              fontSize: 13, height: 1.4, color: T.ink)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (answered) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                picked != null && picked! < q.options.length &&
                        q.options[picked!].isCorrect
                    ? Icons.check_circle_rounded
                    : Icons.cancel_rounded,
                size: 17,
                color: picked != null && picked! < q.options.length &&
                        q.options[picked!].isCorrect
                    ? T.green
                    : T.red,
              ),
              const SizedBox(width: 6),
              Text(
                picked != null && picked! < q.options.length &&
                        q.options[picked!].isCorrect
                    ? 'Correct'
                    : 'Not this one',
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: picked != null && picked! < q.options.length &&
                            q.options[picked!].isCorrect
                        ? T.green
                        : T.red),
              ),
            ],
          ),
          if ((q.explanation ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(q.explanation!.trim(),
                style: TextStyle(fontSize: 12, height: 1.5, color: T.muted)),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: PrimaryAction(
                  label: index + 1 >= run.length ? 'See the score' : 'Next question',
                  icon: Icons.arrow_forward_rounded,
                  onTap: _next,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _result() {
    final total = run.length;
    final percent = total == 0 ? 0 : ((score / total) * 100).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('$score / $total',
            style: TextStyle(
                fontSize: 26, fontWeight: FontWeight.w700, color: T.ink)),
        const SizedBox(height: 2),
        Text('$percent% of this chapter\'s questions',
            style: TextStyle(fontSize: 12, color: T.muted)),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: PrimaryAction(
                label: 'Try again',
                icon: Icons.refresh_rounded,
                onTap: _start,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The footer of a chapter: how many questions it already has, and the copper
/// button that adds another one. The question is saved once, under this book
/// and this chapter, so the same record shows here and in the question bank.
class ChapterQuestionsFooter extends StatefulWidget {
  final Topic topic;
  final int? moduleId;
  const ChapterQuestionsFooter({super.key, required this.topic, this.moduleId});

  @override
  State<ChapterQuestionsFooter> createState() => _ChapterQuestionsFooterState();
}

class _ChapterQuestionsFooterState extends State<ChapterQuestionsFooter> {
  int count = 0;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
    AppState.I.addListener(_maybeReload);
  }

  @override
  void dispose() {
    AppState.I.removeListener(_maybeReload);
    super.dispose();
  }

  /// The editor is drawn above this page, so the count comes back when it
  /// closes and the new question is already in the bank.
  void _maybeReload() {
    if (AppState.I.questionEditorId != null) return;
    _load();
  }

  Future<void> _load() async {
    List<Question> all = const [];
    try {
      all = await Dao.randomQuestions(
          topicId: widget.topic.id, count: 500, anyType: true);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      count = all.length;
      loading = false;
    });
  }

  void _add() => AppState.I.newQuestion(
      moduleId: widget.moduleId, topicId: widget.topic.id);

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Expanded(
            child: Text('QUESTIONS ON THIS CHAPTER',
                style: TextStyle(
                    fontSize: 10,
                    letterSpacing: 1.4,
                    fontWeight: FontWeight.w700,
                    color: T.indigo)),
          ),
          Text(loading ? '' : '$count',
              style: TextStyle(fontSize: 11, color: T.muted)),
        ]),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _add,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(count == 0 ? 'Add a question' : 'Add more questions'),
            style: OutlinedButton.styleFrom(
              foregroundColor: T.indigo,
              side: BorderSide(color: T.indigo.withValues(alpha: .45)),
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
              textStyle: const TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }
}
