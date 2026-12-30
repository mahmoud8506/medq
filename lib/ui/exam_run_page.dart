import 'dart:async';

import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'add_to_exam.dart';
import 'widgets.dart';

/// Exam mode on a real exam: the exam's own duration counts down, the answers
/// are marked as they are given, and the result is written as an attempt so
/// the performance pages see it like any other sitting. Only the types that
/// can be marked on the spot are marked; an essay or a case is left for him to
/// mark, and the page says so rather than scoring it wrong.
class ExamRunPage extends StatefulWidget {
  final int examId;
  final int? formId;
  const ExamRunPage({super.key, required this.examId, this.formId});

  @override
  State<ExamRunPage> createState() => _ExamRunPageState();
}

class _ExamRunPageState extends State<ExamRunPage> {
  bool loading = true;
  String? error;
  ExamRow? exam;
  List<Question> questions = const [];
  final Map<int, int> answers = {}; // questionId -> chosen option index
  int index = 0;
  int secondsLeft = 0;
  Timer? timer;
  bool running = false;
  bool finished = false;
  int? attemptId;
  double score = 0;
  double marked = 0;
  double paperMarks = 0;

  static const _autoTypes = {'mcq', 'tf'};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final e = await Dao.exam(widget.examId);
      final list = await Dao.examQuestions(widget.examId, formId: widget.formId);
      if (!mounted) return;
      setState(() {
        exam = e;
        questions = list;
        paperMarks = list.fold(0.0, (s, q) => s + q.marks);
        loading = false;
        error = list.isEmpty ? 'This exam has no questions yet.' : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = '$e';
      });
    }
  }

  void _start() {
    final minutes = exam?.durationMin ?? 0;
    setState(() {
      running = true;
      finished = false;
      index = 0;
      answers.clear();
      secondsLeft = minutes > 0 ? minutes * 60 : 0;
    });
    timer?.cancel();
    if (secondsLeft <= 0) return;
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => secondsLeft--);
      if (secondsLeft <= 0) {
        t.cancel();
        _finish(auto: true);
      }
    });
  }

  bool _canAutoMark(Question q) => _autoTypes.contains(q.type) && q.options.isNotEmpty;

  bool _isRight(Question q) {
    final chosen = answers[q.id];
    if (chosen == null) return false;
    if (chosen < 0 || chosen >= q.options.length) return false;
    return q.options[chosen].isCorrect;
  }

  Future<void> _finish({bool auto = false}) async {
    timer?.cancel();
    var right = 0.0;
    var possible = 0.0;
    final rows = <Map<String, Object?>>[];
    for (final q in questions) {
      if (_canAutoMark(q)) {
        possible += q.marks;
        final ok = _isRight(q);
        if (ok) right += q.marks;
        rows.add({'q': q, 'ok': ok, 'marked': true});
      } else {
        rows.add({'q': q, 'ok': null, 'marked': false});
      }
    }
    try {
      final id = await Dao.startAttempt(
        examId: widget.examId,
        mode: 'exam',
        questionIds: [for (final q in questions) q.id],
        userId: AppState.I.user?.id,
      );
      for (final r in rows) {
        final q = r['q'] as Question;
        final chosen = answers[q.id];
        final markedRow = r['marked'] as bool;
        await Dao.recordAnswer(
          id,
          q.id,
          answer: chosen == null ? null : q.options[chosen].label,
          correct: markedRow ? (r['ok'] as bool) : null,
          marks: markedRow ? ((r['ok'] as bool) ? q.marks : 0) : null,
        );
      }
      await Dao.finishAttempt(id, score: right, total: possible);
      if (!mounted) return;
      setState(() {
        attemptId = id;
        score = right;
        marked = possible;
        finished = true;
        running = false;
        error = null;
      });
      if (auto && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Time is up. The exam was handed in.')));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => error = 'Could not save the attempt: $e');
    }
  }

  String get _clock {
    final m = (secondsLeft ~/ 60).toString().padLeft(2, '0');
    final s = (secondsLeft % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final e = exam;
    return Scaffold(
      backgroundColor: T.canvas,
      appBar: AppBar(
        backgroundColor: T.canvas,
        foregroundColor: T.ink,
        elevation: 0,
        title: Text(e == null ? 'Exam' : '${e.title} · ${e.code ?? ''}',
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
        actions: [
          if (running)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: secondsLeft <= 60 ? const Color(0xFFFCE8E6) : const Color(0xFFF3EDE2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(_clock,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: secondsLeft <= 60 ? const Color(0xFFB3261E) : T.ink)),
                ),
              ),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null && questions.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Text(error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13)),
                  ),
                )
              : finished
                  ? _result()
                  : running
                      ? _question()
                      : _intro(),
    );
  }

  Widget _intro() {
    final e = exam;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        AppCard(
          title: e?.title ?? 'Exam',
          subtitle: '${questions.length} questions · ${(e?.durationMin ?? 0)} minutes · '
              '${paperMarks.toStringAsFixed(0)} marks',
          child: Text(
            'The clock starts when you press Start and runs for ${e?.durationMin ?? 0} minutes. '
            'Multiple choice and true/false are marked as soon as you hand in; an essay or a case stays for you to mark. '
            'Answers can be changed until the time is up.',
            style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.55),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            FilledButton.icon(
              onPressed: questions.isEmpty ? null : _start,
              icon: const Icon(Icons.play_arrow_rounded, size: 18),
              label: const Text('Start the exam'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _question() {
    final q = questions[index];
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            children: [
              Row(
                children: [
                  Text('Question ${index + 1} of ${questions.length}',
                      style: TextStyle(fontSize: 12, color: T.muted)),
                  const Spacer(),
                  Text('${q.marks.toStringAsFixed(0)} mark${q.marks == 1 ? '' : 's'}',
                      style: TextStyle(fontSize: 12, color: T.muted)),
                ],
              ),
              const SizedBox(height: 10),
              Text(q.text, style: TextStyle(fontSize: 14.5, color: T.ink, height: 1.5)),
              const SizedBox(height: 14),
              for (var i = 0; i < q.options.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    onTap: () => setState(() => answers[q.id] = i),
                    borderRadius: BorderRadius.circular(9),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: answers[q.id] == i ? const Color(0xFFF3E6CF) : Colors.white,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(
                            color: answers[q.id] == i ? T.indigo : T.border),
                      ),
                      child: Row(
                        children: [
                          Text(q.options[i].label,
                              style: TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w700, color: T.muted)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(q.options[i].text,
                                style: TextStyle(fontSize: 13, color: T.ink, height: 1.35)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (!_canAutoMark(q))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('This type is marked by hand after the exam.',
                      style: TextStyle(fontSize: 11.5, color: T.muted)),
                ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
          decoration: BoxDecoration(
              color: Colors.white, border: Border(top: BorderSide(color: T.border))),
          child: Row(
            children: [
              OutlinedButton(
                onPressed: index == 0 ? null : () => setState(() => index--),
                child: const Text('Previous'),
              ),
              const SizedBox(width: 10),
              if (index < questions.length - 1)
                FilledButton(
                  onPressed: () => setState(() => index++),
                  child: const Text('Next'),
                ),
              const Spacer(),
              TextButton(
                onPressed: _finish,
                child: const Text('Hand in'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _result() {
    final pct = marked == 0 ? 0 : (score * 100 / marked).round();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
      children: [
        AppCard(
          title: 'Result',
          subtitle: '${score.toStringAsFixed(0)} of ${marked.toStringAsFixed(0)} marked marks · $pct%',
          child: Text(
            'Saved as an attempt, so it counts in Performance and in the most-missed list. '
            '${questions.where((q) => !_canAutoMark(q)).length} question(s) of this paper are marked by hand.',
            style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.5),
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < questions.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  !_canAutoMark(questions[i])
                      ? Icons.edit_note
                      : (_isRight(questions[i]) ? Icons.check_circle : Icons.cancel),
                  size: 16,
                  color: !_canAutoMark(questions[i])
                      ? T.muted
                      : (_isRight(questions[i]) ? T.green : T.red),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('${i + 1}. ${questions[i].text}',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: T.ink, height: 1.4)),
                ),
                // After the paper is sat, not while it runs.
                AddToExamButton(question: questions[i]),
              ],
            ),
          ),
        const SizedBox(height: 10),
        Row(
          children: [
            OutlinedButton(
              onPressed: () {
                setState(() {
                  finished = false;
                  answers.clear();
                  index = 0;
                });
              },
              child: const Text('Sit it again'),
            ),
            const SizedBox(width: 10),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Back to the paper'),
            ),
          ],
        ),
      ],
    );
  }
}
