import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'add_to_exam.dart';
import 'system.dart';
import 'widgets.dart';

/// Every question of one book, in chapter order, ready to open.
class BookQuestionsPage extends StatefulWidget {
  final int moduleId;

  /// Set to show one chapter's questions instead of the whole book's.
  final int? topicId;
  final String? title;

  const BookQuestionsPage({super.key, required this.moduleId, this.topicId, this.title});

  @override
  State<BookQuestionsPage> createState() => _BookQuestionsPageState();
}

class _BookQuestionsPageState extends State<BookQuestionsPage> {
  bool loading = true;
  List<Question> questions = const [];
  Map<int, String> chapterNames = const {};
  Map<int, List<(int, String, String)>> papersByQuestion = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final all = await Dao.questions(QuestionFilter(moduleId: widget.moduleId, limit: 500));
    final list = widget.topicId == null
        ? all
        : [for (final q in all) if (q.topicId == widget.topicId) q];
    final topics = await Dao.topics(widget.moduleId);
    final papers = await Dao.examPapersFor([for (final q in list) q.id]);
    if (!mounted) return;
    setState(() {
      questions = list;
      chapterNames = {for (final t in topics) t.id: t.name};
      papersByQuestion = papers;
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: T.canvas,
      appBar: AppBar(
        backgroundColor: T.canvas,
        surfaceTintColor: T.canvas,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: T.ink),
        title: Text(widget.title ?? 'Questions in this book',
            style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.w700, color: T.ink)),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : questions.isEmpty
              ? Center(
                  child: EmptyState(
                    icon: Icons.help_outline_rounded,
                    title: 'No questions yet',
                    message: widget.topicId == null
                        ? 'Questions added to this book\'s chapters show up here.'
                        : 'Questions added to this chapter show up here.',
                    action: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Back to the book')),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    Text(count(questions.length, 'question'),
                        style: TextStyle(
                            fontSize: 10.5,
                            letterSpacing: 1.2,
                            fontWeight: FontWeight.w700,
                            color: T.muted)),
                    const SizedBox(height: 8),
                    for (final q in questions)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AppCard(
                          borderColor: questionFrame(
                                  inPaper: (papersByQuestion[q.id] ?? const [])
                                      .isNotEmpty,
                                  selected: false)
                              .border,
                          borderWidth: questionFrame(
                                  inPaper: (papersByQuestion[q.id] ?? const [])
                                      .isNotEmpty,
                                  selected: false)
                              .width,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: InkWell(
                                  onTap: () => openQuestionFrom(context, q.id),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(q.text,
                                          maxLines: 3,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                              fontSize: 13.5,
                                              height: 1.5,
                                              fontWeight: FontWeight.w600,
                                              color: T.ink)),
                                      const SizedBox(height: 4),
                                      Text(
                                          chapterNames[q.topicId] ?? 'No chapter',
                                          style: TextStyle(
                                              fontSize: 11, color: T.muted)),
                                      if ((papersByQuestion[q.id] ?? const [])
                                          .isNotEmpty)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 3),
                                          child: Text(
                                              paperMark(papersByQuestion[q.id]!),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w600,
                                                  color: T.indigoDeep)),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              AddToExamButton(question: q, onAdded: _load),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}
