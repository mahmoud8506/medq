import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'add_to_exam.dart';
import 'system.dart';
import 'widgets.dart';

/// The third step of Modules > Topics > Questions: every question of one
/// topic, in the order it was written, each one a tap from its editor.
class TopicQuestionsPage extends StatefulWidget {
  final int topicId;
  const TopicQuestionsPage({super.key, required this.topicId});

  @override
  State<TopicQuestionsPage> createState() => _TopicQuestionsPageState();
}

class _TopicQuestionsPageState extends State<TopicQuestionsPage> {
  Topic? topic;
  String moduleName = '';
  List<Question>? questions;
  Map<int, List<(int, String, String)>> papersByQuestion = const {};
  int _tick = 0;

  @override
  void initState() {
    super.initState();
    _tick = AppState.I.tick;
    AppState.I.addListener(_onState);
    _load();
  }

  @override
  void dispose() {
    AppState.I.removeListener(_onState);
    super.dispose();
  }

  void _onState() {
    if (AppState.I.tick != _tick) {
      _tick = AppState.I.tick;
      _load();
    }
  }

  Future<void> _load() async {
    final t = await Dao.topic(widget.topicId);
    final list = await Dao.questions(
        QuestionFilter(topicId: widget.topicId, limit: 500));
    final papers = await Dao.examPapersFor([for (final q in list) q.id]);
    var name = '';
    if (t != null) {
      final mods = await Dao.modules_();
      final i = mods.indexWhere((m) => m.id == t.moduleId);
      if (i >= 0) name = mods[i].name;
    }
    if (!mounted) return;
    AppState.I.topicQuestionsName = t?.name;
    setState(() {
      topic = t;
      moduleName = name;
      questions = list;
      papersByQuestion = papers;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = topic;
    final list = questions;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            key: const PageStorageKey('topic-questions-scroll'),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: t?.name ?? 'Topic',
                  subtitle: t == null
                      ? null
                      : '${moduleName.isEmpty ? 'Module' : moduleName} · ${count(list?.length ?? 0, 'question')}',
                  actions: [
                    if (t != null)
                      ActionTile(Icons.menu_book_outlined,
                          tooltip: 'Read this topic',
                          onTap: () => AppState.I.openTopic(t.id)),
                  ],
                ),
                if (list == null)
                  const Padding(
                      padding: EdgeInsets.only(top: 60),
                      child: Center(child: CircularProgressIndicator()))
                else if (list.isEmpty)
                  AppCard(
                    child: EmptyState(
                      icon: Icons.help_outline_rounded,
                      title: 'No questions in this topic yet',
                      message:
                          'Questions written in this topic show up here, and they are '
                          'also part of the Questions bank.',
                      action: OutlinedButton.icon(
                        onPressed: () => AppState.I.newQuestion(
                            moduleId: t?.moduleId, topicId: widget.topicId),
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Write the first one'),
                      ),
                    ),
                  )
                else ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(2, 4, 2, 8),
                    child: Text('QUESTIONS IN THIS TOPIC',
                        style: TextStyle(
                            fontSize: 10.5,
                            letterSpacing: 1.2,
                            fontWeight: FontWeight.w700,
                            color: T.muted)),
                  ),
                  for (var i = 0; i < list.length; i++)
                    _questionCard(list[i], i),
                ],
              ],
            ),
          ),
        ),
        if (list != null && list.isNotEmpty)
          PrimaryBar(
            child: PrimaryAction(
              label: 'Practice these questions',
              icon: Icons.play_arrow_rounded,
              onTap: () => AppState.I.practiceTopic(
                  widget.topicId, t?.name ?? 'Topic'),
            ),
          ),
      ],
    );
  }

  Widget _questionCard(Question q, int index) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        borderColor: questionFrame(
                inPaper: (papersByQuestion[q.id] ?? const []).isNotEmpty,
                selected: false)
            .border,
        borderWidth: questionFrame(
                inPaper: (papersByQuestion[q.id] ?? const []).isNotEmpty,
                selected: false)
            .width,
        child: InkWell(
          onTap: () => AppState.I.openQuestion(q.id),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${index + 1}',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: T.faint)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(questionSnippet(q),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: 13.5,
                            height: 1.45,
                            fontWeight: FontWeight.w600,
                            color: T.ink)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Pill.type(q.type),
                        const SizedBox(width: 8),
                        DiffDot(q.difficulty),
                        const Spacer(),
                        if (!q.hasExplanation)
                          Pill('No explanation',
                              color: T.amber, bg: T.amberSoft, small: true),
                      ],
                    ),
                  ],
                ),
              ),
              AddToExamButton(question: q, onAdded: _load),
              Icon(Icons.chevron_right, size: 18, color: T.faint),
            ],
          ),
        ),
      ),
    );
  }
}
