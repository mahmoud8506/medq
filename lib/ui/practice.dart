import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'add_to_exam.dart';
import 'widgets.dart';
import 'system.dart';

/// Practice: pick modules, get random questions, see the correction and the
/// explanation straight away, and finish with a score and the wrong answers.
class PracticePage extends StatefulWidget {
  const PracticePage({super.key});

  @override
  State<PracticePage> createState() => _PracticePageState();
}

class _PracticePageState extends State<PracticePage> {
  List<Module> modules = [];
  final Set<int> picked = {};
  int count = 20;
  String type = 'all';
  String difficulty = 'all';
  bool correctNow = true;
  int available = 0;
  bool loading = true;

  // session
  List<Question> questions = [];
  int index = 0;
  final Map<int, int> answers = {}; // questionId -> chosen option index
  bool answered = false;
  bool finished = false;
  int? attemptId;

  @override
  void initState() {
    super.initState();
    _topicId = AppState.I.practiceTopicId;
    _scopeTopicId = _topicId;
    _scopeTopicName = AppState.I.practiceTopicName;
    AppState.I.addListener(_onAppState);
    _load();
  }

  @override
  void dispose() {
    AppState.I.removeListener(_onAppState);
    super.dispose();
  }

  /// Started from a topic page: practice that topic only.
  int? _topicId;
  int? _scopeTopicId;
  int? _weekNo;
  List<int> _weekTopicIds = const [];
  String? _scopeTopicName;

  void _onAppState() {
    final nextTopicId = AppState.I.practiceTopicId;
    if (nextTopicId != _topicId) {
      _topicId = nextTopicId;
      if (nextTopicId != null) {
        _scopeTopicId = nextTopicId;
        _scopeTopicName = AppState.I.practiceTopicName;
      }
      _reset();
      _load();
    }
  }

  void _practiceWholeBank() {
    if (_topicId != null) {
      _scopeTopicId = _topicId;
      _scopeTopicName = AppState.I.practiceTopicName;
      AppState.I.clearPracticeTopic();
    }
  }

  void _practiceSavedTopic() {
    final id = _scopeTopicId;
    if (id == null || _topicId == id) return;
    AppState.I.practiceTopic(id, _scopeTopicName ?? 'this topic');
  }

  Future<void> _load() async {
    _weekNo = AppState.I.practiceWeekNo;
    if (_weekNo != null) {
      final termId = AppState.I.currentTermId;
      final mods = termId == null
          ? <WeekModule>[]
          : await Dao.weekModules(termId, _weekNo!);
      _weekTopicIds = [
        for (final wm in mods)
          for (final t in wm.topics) t.id
      ];
    } else {
      _weekTopicIds = const [];
    }
    modules = await Dao.modules_();
    await _refreshAvailable();
    if (mounted) setState(() => loading = false);
  }

  Future<void> _refreshAvailable() async {
    available = await Dao.countQuestions(
      moduleIds: picked.toList(),
      topicId: _topicId,
      topicIds: _weekTopicIds.isEmpty ? null : _weekTopicIds,
      type: type == 'all' ? null : type,
      difficulty: difficulty == 'all' ? null : difficulty,
    );
    if (mounted) setState(() {});
  }

  Future<void> _start() async {
    final only = AppState.I.practiceWrongIds;
    if (only.isNotEmpty) {
      final all = await Dao.questions(QuestionFilter(limit: 600));
      final picked = [
        for (final q in all)
          if (only.contains(q.id)) q
      ]..shuffle();
      final list = picked.take(count).toList();
      if (list.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text('Nothing to review: none of these are wrong yet.')));
        }
        return;
      }
      attemptId = await Dao.startAttempt(
          mode: 'practice',
          questionIds: list.map((q) => q.id).toList(),
          userId: AppState.I.user?.id);
      setState(() {
        questions = list;
        index = 0;
        answers.clear();
        caseAnswers.clear();
        answered = false;
        finished = false;
      });
      return;
    }
    final list = await Dao.randomQuestions(
      moduleIds: picked.toList(),
      topicId: _topicId,
      topicIds: _weekTopicIds.isEmpty ? null : _weekTopicIds,
      count: count,
      type: type == 'all' ? null : type,
      difficulty: difficulty == 'all' ? null : difficulty,
    );
    if (list.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No questions match this choice.')));
      }
      return;
    }
    attemptId = await Dao.startAttempt(
        mode: 'practice',
        questionIds: list.map((q) => q.id).toList(),
        userId: AppState.I.user?.id);
    setState(() {
      questions = list;
      index = 0;
      answers.clear();
      caseAnswers.clear();
      answered = false;
      finished = false;
    });
  }

  /// A case question answered by picking an option for each sub-question:
  /// question id -> the chosen option index of every sub-question.
  final Map<int, List<int>> caseAnswers = {};

  bool _hasChoices(Question q) => q.subparts.any((s) => s.isChoice);

  bool get _reveal => answered && correctNow;

  bool _caseCorrect(Question q) {
    final picks = caseAnswers[q.id];
    if (picks == null) return false;
    for (var i = 0; i < q.subparts.length; i++) {
      final sp = q.subparts[i];
      if (!sp.isChoice) continue;
      final pick = i < picks.length ? picks[i] : -1;
      if (pick < 0 || pick >= sp.options.length || !sp.options[pick].isCorrect) return false;
    }
    return true;
  }

  int get _score {
    var s = 0;
    for (final q in questions) {
      final chosen = answers[q.id];
      if (chosen == null) {
        if (q.options.isEmpty && _caseCorrect(q)) s++;
        continue;
      }
      if (_isCorrect(q, chosen)) s++;
    }
    return s;
  }

  Future<void> _answerCase(Question q, int subIndex, int optionIndex) async {
    final picks = List<int>.filled(q.subparts.length, -1);
    final prev = caseAnswers[q.id];
    if (prev != null) {
      for (var i = 0; i < picks.length && i < prev.length; i++) {
        picks[i] = prev[i];
      }
    }
    picks[subIndex] = optionIndex;
    caseAnswers[q.id] = picks;
    var done = true;
    for (var i = 0; i < q.subparts.length; i++) {
      if (q.subparts[i].isChoice && (i >= picks.length || picks[i] < 0)) done = false;
    }
    if (!done) {
      setState(() {});
      return;
    }
    final correct = _caseCorrect(q);
    if (attemptId != null) {
      await Dao.recordAnswer(attemptId!, q.id,
          answer: picks.map((e) => String.fromCharCode(65 + (e < 0 ? 0 : e))).join(','),
          correct: correct,
          marks: correct ? q.marks : 0);
    }
    setState(() => answered = true);
    if (!correctNow) _next();
  }

  Widget _caseChoices(Question q) {
    final picks = caseAnswers[q.id] ?? const <int>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var si = 0; si < q.subparts.length; si++)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${si + 1}. ${q.subparts[si].prompt}',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: T.ink, height: 1.5)),
                const SizedBox(height: 6),
                if (q.subparts[si].isChoice)
                  for (var oi = 0; oi < q.subparts[si].options.length; oi++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: InkWell(
                        onTap: _reveal ? null : () => _answerCase(q, si, oi),
                        borderRadius: BorderRadius.circular(9),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                          decoration: BoxDecoration(
                            color: _reveal && q.subparts[si].options[oi].isCorrect
                                ? T.greenSoft
                                : (_reveal && si < picks.length && picks[si] == oi ? T.redSoft : Colors.white),
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: _reveal && q.subparts[si].options[oi].isCorrect
                                  ? T.green
                                  : (_reveal && si < picks.length && picks[si] == oi
                                      ? T.red
                                      : (si < picks.length && picks[si] == oi ? T.indigo : T.border)),
                            ),
                          ),
                          child: Row(
                            children: [
                              Text(q.subparts[si].options[oi].label,
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: T.muted)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(q.subparts[si].options[oi].text,
                                    style: TextStyle(fontSize: 13, color: T.ink, height: 1.4)),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                else
                  Text('Written answer (not marked automatically)',
                      style: TextStyle(fontSize: 11.5, color: T.muted)),
              ],
            ),
          ),
      ],
    );
  }

  bool _isCorrect(Question q, int chosenIndex) {
    if (q.options.isEmpty) return false;
    return q.options[chosenIndex].isCorrect;
  }

  Future<void> _answer(int optionIndex) async {
    final q = questions[index];
    answers[q.id] = optionIndex;
    final correct = _isCorrect(q, optionIndex);
    if (attemptId != null) {
      await Dao.recordAnswer(attemptId!, q.id, answer: q.options[optionIndex].label, correct: correct, marks: correct ? q.marks : 0);
      // The answer is saved either way; only the review schedule can fail, and
      // when it does the session carries on with a line instead of closing.
      final reviewError = Dao.lastReviewError;
      if (reviewError != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'The answer is saved, but its review date was not. The next answer will set it.'),
        ));
      }
    }
    setState(() => answered = true);
    if (!correctNow) _next();
  }

  Future<void> _next() async {
    if (index + 1 >= questions.length) {
      if (attemptId != null) {
        await Dao.finishAttempt(attemptId!, score: _score.toDouble(), total: questions.length.toDouble());
      }
      setState(() => finished = true);
      return;
    }
    setState(() {
      index++;
      answered = answers.containsKey(questions[index].id);
    });
  }

  void _reset() {
    setState(() {
      questions = [];
      index = 0;
      answers.clear();
      answered = false;
      finished = false;
      attemptId = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (questions.isNotEmpty && !finished) return _session();
    if (finished) return _result();
    return _setup();
  }

  // ---------------------------------------------------------------- setup

  Widget _setup() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 104),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Test yourself on the bank with multiple choice and true/false questions.',
              style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.4),
            ),
          ),
          if (_scopeTopicId != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _scopeChoices(),
            ),
          LayoutBuilder(builder: (context, c) {
            final wide = c.maxWidth >= 600;
            final modulesCard = AppCard(
              title: 'Modules and topics',
              subtitle: 'Pick what you want to be tested on',
              trailing: TextButton(
                onPressed: () {
                  picked.clear();
                  _refreshAvailable();
                },
                child: const Text('Clear'),
              ),
              child: Column(
                children: [
                  for (final m in modules)
                    InkWell(
                      onTap: () {
                        if (picked.contains(m.id)) {
                          picked.remove(m.id);
                        } else {
                          picked.add(m.id);
                        }
                        _refreshAvailable();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Row(
                          children: [
                            Checkbox(
                              value: picked.contains(m.id),
                              onChanged: (_) {
                                if (picked.contains(m.id)) {
                                  picked.remove(m.id);
                                } else {
                                  picked.add(m.id);
                                }
                                _refreshAvailable();
                              },
                            ),
                            Expanded(
                              child: Text(m.name, style: TextStyle(fontSize: 13, color: T.ink, fontWeight: FontWeight.w500)),
                            ),
                            Text('${m.questionCount} q', style: TextStyle(fontSize: 11.5, color: T.muted)),
                          ],
                        ),
                      ),
                    ),
                  if (modules.isEmpty) Text('No modules yet.', style: TextStyle(fontSize: 12.5, color: T.muted)),
                ],
              ),
            );
            final sessionCard = AppCard(
              title: 'Your session',
              subtitle: '$available questions available in this choice',
              trailing: Pill('Practice', color: T.indigo, bg: T.indigoSoft),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _row('Modules', _topicId != null
                      ? (AppState.I.practiceTopicName ?? 'One topic')
                      : (picked.isEmpty ? 'All modules' : '${picked.length}')),
                  const Divider(height: 20),
                  Text('How many questions', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: T.ink)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final n in [10, 20, 30, 50])
                        ChoiceChip(
                          label: Text('$n'),
                          selected: count == n,
                          onSelected: (_) => setState(() => count = n),
                          selectedColor: T.indigo,
                          backgroundColor: const Color(0xFFF7F8FC),
                          labelStyle: TextStyle(fontSize: 12.5, color: count == n ? Colors.white : T.inkSoft, fontWeight: FontWeight.w600),
                          side: BorderSide(color: count == n ? T.indigo : T.border),
                          showCheckmark: false,
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text('Types', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: T.ink)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final t in ['all', 'mcq', 'tf'])
                        ChoiceChip(
                          label: Text(t == 'all' ? 'MCQ + T/F' : Pill.type(t).text),
                          selected: type == t,
                          onSelected: (_) {
                            setState(() => type = t);
                            _refreshAvailable();
                          },
                          selectedColor: T.indigoSoft,
                          backgroundColor: const Color(0xFFF7F8FC),
                          labelStyle: TextStyle(fontSize: 11.5, color: type == t ? T.indigo : T.inkSoft, fontWeight: FontWeight.w600),
                          side: BorderSide(color: type == t ? const Color(0xFFC7CBF8) : T.border),
                          showCheckmark: false,
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text('Difficulty', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: T.ink)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final d in ['all', 'easy', 'medium', 'hard'])
                        ChoiceChip(
                          label: Text(d == 'all' ? 'All' : d),
                          selected: difficulty == d,
                          onSelected: (_) {
                            setState(() => difficulty = d);
                            _refreshAvailable();
                          },
                          selectedColor: T.indigoSoft,
                          backgroundColor: const Color(0xFFF7F8FC),
                          labelStyle: TextStyle(fontSize: 11.5, color: difficulty == d ? T.indigo : T.inkSoft, fontWeight: FontWeight.w600),
                          side: BorderSide(color: difficulty == d ? const Color(0xFFC7CBF8) : T.border),
                          showCheckmark: false,
                        ),
                    ],
                  ),
                  const Divider(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Correct after each question', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: T.ink)),
                            Text('Otherwise you see everything at the end', style: TextStyle(fontSize: 10.5, color: T.muted)),
                          ],
                        ),
                      ),
                      Switch(
                        value: correctNow,
                        activeThumbColor: T.indigo,
                        onChanged: (v) => setState(() => correctNow = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _start,
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: Text(_weekNo == null
                          ? 'Start $count questions'
                          : 'Start the week\u2019s review'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text('Nothing is saved to the bank and no score is shared.',
                      style: TextStyle(fontSize: 11, color: T.faint)),
                ],
              ),
            );
            if (!wide) {
              return Column(children: [modulesCard, const SizedBox(height: 16), sessionCard]);
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: modulesCard),
                const SizedBox(width: 16),
                Expanded(flex: 4, child: sessionCard),
              ],
            );
          }),
        ],
      ),
    );
  }

  Widget _scopeChoices() {
    return LayoutBuilder(builder: (context, constraints) {
      final topicName = _scopeTopicName ?? 'this topic';
      final topicChoice = _scopeTile(
        icon: Icons.account_tree_outlined,
        label: 'Practising only: $topicName',
        selected: _topicId != null,
        onTap: _practiceSavedTopic,
      );
      final bankChoice = _scopeTile(
        icon: Icons.library_books_outlined,
        label: 'Practise the whole bank instead',
        selected: _topicId == null,
        onTap: _practiceWholeBank,
      );
      if (constraints.maxWidth < 560) {
        return Column(children: [topicChoice, const SizedBox(height: 8), bankChoice]);
      }
      return Row(
        children: [
          Expanded(child: topicChoice),
          const SizedBox(width: 12),
          Expanded(child: bankChoice),
        ],
      );
    });
  }

  Widget _scopeTile({
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? T.indigoSoft : T.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: selected ? T.indigo : T.border, width: selected ? 1.4 : 1),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: T.card, borderRadius: BorderRadius.circular(11)),
                child: Icon(icon, size: 20, color: T.indigo),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(label,
                    maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: T.ink, height: 1.25)),
              ),
              const SizedBox(width: 8),
              Icon(selected ? Icons.check_circle : Icons.circle_outlined,
                  size: 18, color: selected ? T.indigo : T.faint),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Expanded(child: Text(label, style: TextStyle(fontSize: 12.5, color: T.muted))),
            Text(value, style: TextStyle(fontSize: 12.5, color: T.ink, fontWeight: FontWeight.w600)),
          ],
        ),
      );

  // -------------------------------------------------------------- session

  Widget _session() {
    final q = questions[index];
    final chosen = answers[q.id];
    final reveal = answered && correctNow;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              // The count and the type wrap instead of squeezing the button.
              // Every child of a Row keeps its own width, so when the three of
              // them added up to more than the row the last one - End session -
              // was the one painted past the edge and cut off. The button now
              // keeps its width and the two labels wrap under each other.
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('Question ${index + 1} of ${questions.length}',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: T.ink)),
                    Pill.type(q.type),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: _reset,
                style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10)),
                child: const Text('End session'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          CoverageBar((index + 1) / questions.length),
          const SizedBox(height: 16),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (q.caseText != null && q.caseText!.isNotEmpty) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: const Color(0xFFF7F8FC), borderRadius: BorderRadius.circular(10)),
                    child: Text(q.caseText!, style: TextStyle(fontSize: 12.5, height: 1.6, color: T.inkSoft)),
                  ),
                  const SizedBox(height: 12),
                ],
                Text(q.text, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: T.ink, height: 1.5)),
                if (q.image != null) ...[
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(q.image!, fit: BoxFit.contain, height: 240),
                  ),
                ],
                if (q.textAr != null && q.textAr!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Directionality(
                    textDirection: TextDirection.rtl,
                    child: Text(q.textAr!, style: TextStyle(fontSize: 13.5, color: T.muted, height: 1.6)),
                  ),
                ],
                const SizedBox(height: 16),
                if (_hasChoices(q)) _caseChoices(q),
                if (!_hasChoices(q))
                  for (var i = 0; i < q.options.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: InkWell(
                      onTap: reveal ? null : () => _answer(i),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                        decoration: BoxDecoration(
                          color: reveal && q.options[i].isCorrect
                              ? T.greenSoft
                              : (reveal && chosen == i ? T.redSoft : Colors.white),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: reveal && q.options[i].isCorrect
                                ? T.green
                                : (reveal && chosen == i ? T.red : (chosen == i ? T.indigo : T.border)),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 22,
                              height: 22,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: reveal && q.options[i].isCorrect
                                    ? T.green
                                    : (reveal && chosen == i ? T.red : const Color(0xFFF1F2F6)),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                q.options[i].label,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  color: (reveal && (q.options[i].isCorrect || chosen == i)) ? Colors.white : T.muted,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(q.options[i].text, style: TextStyle(fontSize: 13, color: T.ink, height: 1.4)),
                                  if (q.options[i].image != null)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 8),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: Image.memory(q.options[i].image!, fit: BoxFit.contain, height: 130),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (reveal && q.hasExplanation) ...[
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(10)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Explanation', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: T.indigo)),
                        const SizedBox(height: 4),
                        Text(q.explanation!, style: TextStyle(fontSize: 12.5, color: T.inkSoft, height: 1.5)),
                      ],
                    ),
                  ),
                ],
                if (reveal) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _next,
                      child: Text(index + 1 >= questions.length ? 'See the result' : 'Next question'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------- result

  bool _markedDone = false;

  Widget _result() {
    // Reaching the result of a topic's practice is finishing that topic: the
    // week and the hub then say so without him ticking anything.
    if (_topicId != null && !_markedDone) {
      _markedDone = true;
      Dao.setTopicDone(_topicId!, true);
    }
    final wrong = questions.where((q) {
      final chosen = answers[q.id];
      return chosen == null || !_isCorrect(q, chosen);
    }).toList();
    final pct = questions.isEmpty ? 0 : (_score / questions.length * 100).round();
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: 'Practice result',
            subtitle: '${questions.length} questions',
            actions: [
              // Back to where the practice started: the topic it came from, or
              // the bank. The bottom tabs are always there for anything else.
              if (_topicId != null)
                ActionTile(
                  Icons.arrow_back_rounded,
                  tooltip: 'Back to topic',
                  onTap: () {
                    final id = _topicId!;
                    AppState.I.clearPracticeTopic();
                    AppState.I.openTopic(id);
                  },
                )
              else if (AppState.I.nav == 3)
                ActionTile(
                  Icons.arrow_back_rounded,
                  tooltip: 'Back to bank',
                  onTap: () => AppState.I.go(2),
                ),
            ],
          ),
          AppCard(
            child: Row(
              children: [
                Container(
                  width: 74,
                  height: 74,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: pct >= 70 ? T.greenSoft : (pct >= 50 ? T.amberSoft : T.redSoft),
                    shape: BoxShape.circle,
                  ),
                  child: Text('$pct%',
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: pct >= 70 ? T.green : (pct >= 50 ? T.amber : T.red))),
                ),
                const SizedBox(width: 18),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$_score / ${questions.length} correct',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: T.ink)),
                    const SizedBox(height: 2),
                    Text('${wrong.length} to review', style: TextStyle(fontSize: 12.5, color: T.muted)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            title: 'Questions to review',
            subtitle: wrong.isEmpty ? 'Nothing - you got them all' : 'Read the explanation, then try again',
            child: wrong.isEmpty
                ? const EmptyState(
                    icon: Icons.check_circle_outline_rounded,
                    title: 'All correct',
                    message: 'Nothing to review in this session.',
                  )
                : Column(
                    children: [
                      for (final q in wrong)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  // The same rule as the session header: the
                                  // labels give way, the button never does.
                                  Expanded(
                                    child: Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Pill.type(q.type),
                                        if (q.moduleCode != null)
                                          Text(q.moduleCode!,
                                              style: TextStyle(
                                                  fontSize: 10.5,
                                                  color: T.faint,
                                                  fontWeight: FontWeight.w600)),
                                      ],
                                    ),
                                  ),
                                  // Build the next revision paper from what this
                                  // session got wrong.
                                  AddToExamButton(question: q),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(q.text, style: TextStyle(fontSize: 12.5, color: T.ink, height: 1.45)),
                              const SizedBox(height: 6),
                              for (var i = 0; i < q.options.length; i++)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 3),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: 20,
                                        height: 20,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: q.options[i].isCorrect
                                              ? T.green
                                              : (answers[q.id] == i ? T.red : const Color(0xFFF1F2F6)),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          q.options[i].label,
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: (q.options[i].isCorrect || answers[q.id] == i) ? Colors.white : T.muted,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          q.options[i].text,
                                          style: TextStyle(
                                            fontSize: 12,
                                            height: 1.35,
                                            color: q.options[i].isCorrect
                                                ? T.green
                                                : (answers[q.id] == i ? T.red : T.inkSoft),
                                            fontWeight: (q.options[i].isCorrect || answers[q.id] == i)
                                                ? FontWeight.w600
                                                : FontWeight.w400,
                                          ),
                                        ),
                                      ),
                                      if (q.options[i].isCorrect)
                                        Icon(Icons.check_circle_rounded, size: 14, color: T.green)
                                      else if (answers[q.id] == i)
                                        Icon(Icons.cancel_rounded, size: 14, color: T.red),
                                    ],
                                  ),
                                ),
                              if (q.hasExplanation) ...[
                                const SizedBox(height: 6),
                                Text(q.explanation!, style: TextStyle(fontSize: 11.5, color: T.muted, height: 1.45)),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
