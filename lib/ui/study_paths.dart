import 'dart:async';

import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'widgets.dart';

/// Three ways to work through the bank, kept deliberately separate:
///   Browse / Try  - read a question, answer it, see the answer and explanation.
///   Simulation    - timed, marked mock exam with a result review, no hints while running.
///   Practice      - its own page: untimed, correction after every question.

const _autoTypes = {'mcq', 'tf', 'mr'};

String fmtClock(int seconds) {
  final m = (seconds ~/ 60).toString().padLeft(2, '0');
  final s = (seconds % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

// ---------------------------------------------------------------- try / browse

class TryPage extends StatefulWidget {
  final bool onlyDue;
  const TryPage({super.key, this.onlyDue = false});
  @override
  State<TryPage> createState() => _TryPageState();
}

class _TryPageState extends State<TryPage> {
  bool loading = true;
  List<Question> list = [];
  int? openIndex;
  int? chosen;
  bool revealed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String? error;

  Future<void> _load() async {
    try {
      final q = widget.onlyDue
          ? await Dao.dueQuestions()
          : await Dao.randomQuestions(moduleIds: const [], count: 200);
      if (mounted) {
        setState(() {
          list = q;
          loading = false;
          error = null;
        });
      }
    } catch (e) {
      // A failed query must say so, never leave a spinner turning forever.
      if (mounted) {
        setState(() {
          loading = false;
          error = '$e';
        });
      }
    }
  }

  void _open(int i) => setState(() {
        openIndex = i;
        chosen = null;
        revealed = false;
      });

  void _answer(int i) {
    if (revealed) return;
    final q = list[openIndex!];
    final correct = i < q.options.length && q.options[i].isCorrect;
    Dao.recordReview(q.id, correct);
    setState(() {
      chosen = i;
      revealed = true;
    });
  }

  void _next() {
    if (openIndex == null || list.isEmpty) return;
    final next = openIndex! + 1;
    if (next >= list.length) {
      setState(() {
        openIndex = null;
        chosen = null;
        revealed = false;
      });
      return;
    }
    _open(next);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: T.canvas,
      appBar: AppBar(
        backgroundColor: T.canvas,
        foregroundColor: T.ink,
        elevation: 0,
        title: Text(widget.onlyDue ? 'Due for review' : 'Browse & try questions',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Text('Could not load the questions: $error',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13, color: const Color(0xFFB3261E), height: 1.5)),
                  ),
                )
              : openIndex == null
                  ? _listView()
                  : _questionView(list[openIndex!]),
    );
  }

  Widget _listView() {
    if (list.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.onlyDue ? Icons.event_available_outlined : Icons.help_outline_rounded,
                  size: 30, color: T.faint),
              const SizedBox(height: 10),
              Text(
                widget.onlyDue ? 'Nothing is due today' : 'No questions yet.',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: T.ink),
              ),
              const SizedBox(height: 6),
              Text(
                widget.onlyDue
                    ? 'A question comes back for review after you answer it in practice or in a simulated exam. '
                        'Answer a few, and they will appear here on the day they are due.'
                    : 'Add a question to the bank and it appears here.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.5),
              ),
            ],
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      itemCount: list.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final q = list[i];
        return InkWell(
          onTap: () => _open(i),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: T.card,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: T.border),
            ),
            child: Row(
              children: [
                Pill.type(q.type),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(q.text, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: T.ink, height: 1.35)),
                ),
                Icon(Icons.chevron_right, size: 18, color: T.faint),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _questionView(Question q) {
    final hasOptions = q.options.isNotEmpty;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      children: [
        Row(
          children: [
            Pill.type(q.type),
            const SizedBox(width: 8),
            Text('${openIndex! + 1} / ${list.length}', style: TextStyle(fontSize: 12, color: T.muted)),
            const Spacer(),
            TextButton(onPressed: () => setState(() => openIndex = null), child: const Text('Back to list')),
          ],
        ),
        const SizedBox(height: 12),
        AppCard(
          title: 'Question',
          child: Text(q.text, style: TextStyle(fontSize: 14.5, color: T.ink, height: 1.5)),
        ),
        if (hasOptions) ...[
          const SizedBox(height: 12),
          AppCard(
            title: 'Answer',
            subtitle: revealed ? 'The correct answer is marked' : 'Pick an answer to see the correct one',
            child: Column(
              children: [
                for (var i = 0; i < q.options.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      onTap: () => _answer(i),
                      borderRadius: BorderRadius.circular(9),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: revealed && q.options[i].isCorrect
                              ? T.greenSoft
                              : revealed && chosen == i
                                  ? T.redSoft
                                  : const Color(0xFFFBF9F5),
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: revealed && q.options[i].isCorrect
                                ? T.green
                                : revealed && chosen == i
                                    ? T.red
                                    : T.border,
                          ),
                        ),
                        child: Row(
                          children: [
                            Text(q.options[i].label,
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: T.muted)),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(q.options[i].text,
                                  style: TextStyle(fontSize: 13, color: T.ink, height: 1.35)),
                            ),
                            if (revealed && q.options[i].isCorrect)
                              Icon(Icons.check_circle, size: 16, color: T.green),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (revealed) ...[
          const SizedBox(height: 12),
          AppCard(
            title: 'Explanation',
            child: Text(q.hasExplanation ? q.explanation! : 'No explanation saved for this question yet.',
                style: TextStyle(fontSize: 13, color: q.hasExplanation ? T.inkSoft : T.muted, height: 1.5)),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              FilledButton.icon(
                onPressed: _next,
                icon: const Icon(Icons.arrow_forward, size: 16),
                label: const Text('Next question'),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: () => setState(() {
                  chosen = null;
                  revealed = false;
                }),
                child: const Text('Try again'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

// ----------------------------------------------------------------- simulation

class SimulationPage extends StatefulWidget {
  const SimulationPage({super.key});
  @override
  State<SimulationPage> createState() => _SimulationPageState();
}

class _SimulationPageState extends State<SimulationPage> {
  bool loading = true;
  int count = 10;
  int minutes = 20;
  String difficulty = 'all';
  String typeFilter = 'auto';
  int available = 0;
  List<Module> modules = [];
  final Set<int> pickedModules = {};

  List<Question> questions = [];
  final Map<int, int> answers = {};
  int index = 0;
  bool running = false;
  bool finished = false;
  int secondsLeft = 0;
  Timer? timer;
  int? attemptId;

  @override
  void initState() {
    super.initState();
    _loadAvailable();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> _loadAvailable() async {
    modules = await Dao.modules_();
    final n = await Dao.countQuestions(
      moduleIds: pickedModules.toList(),
      difficulty: difficulty == 'all' ? null : difficulty,
    );
    if (mounted) {
      setState(() {
        available = n;
        loading = false;
      });
    }
  }

  Future<void> _start() async {
    setState(() => loading = true);
    final pool = await Dao.randomQuestions(
      moduleIds: pickedModules.toList(),
      count: count * 4,
      difficulty: difficulty == 'all' ? null : difficulty,
    );
    final picked = pool
        .where((q) => _autoTypes.contains(q.type) && q.options.isNotEmpty)
        .where((q) => typeFilter == 'auto' || q.type == typeFilter)
        .take(count)
        .toList();
    if (picked.isEmpty) {
      if (mounted) {
        setState(() => loading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No auto-marked questions match this choice (MCQ, MR, True/False).')),
        );
      }
      return;
    }
    attemptId = await Dao.startAttempt(
        mode: 'simulation',
        questionIds: picked.map((q) => q.id).toList(),
        userId: AppState.I.user?.id);
    timer?.cancel();
    setState(() {
      questions = picked;
      answers.clear();
      index = 0;
      secondsLeft = minutes * 60;
      running = true;
      finished = false;
      loading = false;
    });
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => secondsLeft--);
      if (secondsLeft <= 0) _finish();
    });
  }

  bool _isCorrect(Question q, int? chosen) {
    if (chosen == null || chosen < 0 || chosen >= q.options.length) return false;
    return q.options[chosen].isCorrect;
  }

  int get _score => questions.where((q) => _isCorrect(q, answers[q.id])).length;

  Future<void> _finish() async {
    timer?.cancel();
    for (final q in questions) {
      final chosen = answers[q.id];
      if (chosen == null) continue;
      if (attemptId != null) {
        await Dao.recordAnswer(attemptId!, q.id,
            answer: q.options[chosen].label, correct: _isCorrect(q, chosen), marks: _isCorrect(q, chosen) ? q.marks : 0);
      }
    }
    if (attemptId != null) {
      await Dao.finishAttempt(attemptId!, score: _score.toDouble(), total: questions.length.toDouble());
    }
    if (mounted) {
      setState(() {
        running = false;
        finished = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: T.canvas,
      appBar: AppBar(
        backgroundColor: T.canvas,
        foregroundColor: T.ink,
        elevation: 0,
        title: const Text('Exam simulation', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : finished
              ? _results()
              : running
                  ? _runner()
                  : _setup(),
    );
  }

  Widget _setup() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      children: [
        AppCard(
          title: 'Set up the mock exam',
          subtitle: 'Timed and marked. No explanations until you finish.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Questions', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: T.inkSoft)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final n in [5, 10, 20, 30])
                    ChoiceChip(
                      label: Text('$n'),
                      selected: count == n,
                      onSelected: (_) => setState(() => count = n),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Time', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: T.inkSoft)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final m in [5, 10, 20, 30, 45])
                    ChoiceChip(
                      label: Text('$m min'),
                      selected: minutes == m,
                      onSelected: (_) => setState(() => minutes = m),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Modules', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: T.inkSoft)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final m in modules)
                    FilterChip(
                      label: Text(m.name, style: const TextStyle(fontSize: 11.5)),
                      selected: pickedModules.contains(m.id),
                      onSelected: (v) {
                        setState(() {
                          if (v) {
                            pickedModules.add(m.id);
                          } else {
                            pickedModules.remove(m.id);
                          }
                        });
                        _loadAvailable();
                      },
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Question type', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: T.inkSoft)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final t in const [('auto', 'Any auto-marked'), ('mcq', 'MCQ'), ('mr', 'MR'), ('tf', 'True/False')])
                    ChoiceChip(
                      label: Text(t.$2),
                      selected: typeFilter == t.$1,
                      onSelected: (_) => setState(() => typeFilter = t.$1),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Difficulty', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: T.inkSoft)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final d in ['all', 'easy', 'medium', 'hard'])
                    ChoiceChip(
                      label: Text(d == 'all' ? 'Any' : d[0].toUpperCase() + d.substring(1)),
                      selected: difficulty == d,
                      onSelected: (_) {
                        setState(() => difficulty = d);
                        _loadAvailable();
                      },
                    ),
                ],
              ),
              const SizedBox(height: 18),
              Text('$available questions in the bank match this filter. Auto-marked types only: MCQ, MR, True/False.',
                  style: TextStyle(fontSize: 11.5, color: T.muted)),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _start,
                icon: const Icon(Icons.play_arrow, size: 18),
                label: Text('Start $count-question exam'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _runner() {
    final q = questions[index];
    final answered = answers[q.id];
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(8)),
              child: Row(
                children: [
                  Icon(Icons.timer_outlined, size: 15, color: T.indigoDeep),
                  const SizedBox(width: 6),
                  Text(fmtClock(secondsLeft),
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: T.indigoDeep)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text('Question ${index + 1} of ${questions.length}',
                style: TextStyle(fontSize: 12.5, color: T.muted, fontWeight: FontWeight.w600)),
            const Spacer(),
            TextButton(
              onPressed: _finish,
              child: Text('Finish now', style: TextStyle(color: T.red)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        AppCard(
          title: 'Question',
          child: Text(q.text, style: TextStyle(fontSize: 14.5, color: T.ink, height: 1.5)),
        ),
        const SizedBox(height: 12),
        AppCard(
          title: 'Your answer',
          subtitle: 'You can change it until you move on',
          child: Column(
            children: [
              for (var i = 0; i < q.options.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    onTap: () => setState(() => answers[q.id] = i),
                    borderRadius: BorderRadius.circular(9),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: answered == i ? T.indigoSoft : const Color(0xFFFBF9F5),
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: answered == i ? T.indigo : T.border),
                      ),
                      child: Row(
                        children: [
                          Text(q.options[i].label,
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: T.muted)),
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
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            OutlinedButton(
              onPressed: index == 0 ? null : () => setState(() => index--),
              child: const Text('Previous'),
            ),
            const SizedBox(width: 10),
            FilledButton(
              onPressed: () {
                if (index + 1 >= questions.length) {
                  _finish();
                } else {
                  setState(() => index++);
                }
              },
              child: Text(index + 1 >= questions.length ? 'Finish' : 'Next'),
            ),
            const Spacer(),
            Text('${answers.length} answered', style: TextStyle(fontSize: 12, color: T.muted)),
          ],
        ),
      ],
    );
  }

  Widget _results() {
    final pct = questions.isEmpty ? 0 : (_score * 100 / questions.length).round();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      children: [
        AppCard(
          title: 'Result',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$_score / ${questions.length}',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: T.ink)),
              const SizedBox(height: 4),
              Text('$pct% correct · ${minutes - (secondsLeft ~/ 60)} min used',
                  style: TextStyle(fontSize: 12.5, color: T.muted)),
              const SizedBox(height: 12),
              Row(
                children: [
                  FilledButton.icon(
                    onPressed: () => setState(() {
                      finished = false;
                      questions = [];
                      answers.clear();
                    }),
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text('New simulation'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < questions.length; i++) ...[
          _reviewRow(i),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _reviewRow(int i) {
    final q = questions[i];
    final chosen = answers[q.id];
    final ok = _isCorrect(q, chosen);
    final correctText = q.options.where((o) => o.isCorrect).map((o) => o.text).join(', ');
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: T.card,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: ok ? T.green : T.red),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(ok ? Icons.check_circle : Icons.cancel, size: 16, color: ok ? T.green : T.red),
              const SizedBox(width: 8),
              Text('Q${i + 1}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: T.muted)),
              const Spacer(),
              Pill.type(q.type),
            ],
          ),
          const SizedBox(height: 8),
          Text(q.text, style: TextStyle(fontSize: 13, color: T.ink, height: 1.4)),
          const SizedBox(height: 8),
          Text('Correct: $correctText', style: TextStyle(fontSize: 12, color: T.green, height: 1.4)),
          if (chosen != null && !ok)
            Text('You chose: ${q.options[chosen].text}', style: TextStyle(fontSize: 12, color: T.red, height: 1.4)),
          if (q.hasExplanation) ...[
            const SizedBox(height: 6),
            Text(q.explanation!, style: TextStyle(fontSize: 12, color: T.inkSoft, height: 1.4)),
          ],
        ],
      ),
    );
  }
}
