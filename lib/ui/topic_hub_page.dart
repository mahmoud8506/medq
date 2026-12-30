import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../last_read.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'add_to_exam.dart';
import 'book_questions_page.dart';
import 'material_viewer.dart';
import 'medq_dialog.dart';
import 'system.dart';
import 'widgets.dart';

/// Everything about one topic in one place: the chapter it holds, its files,
/// its own questions, the specification that covers it and the blueprint rows
/// that ask for it. Opened from a week, from a module or from the book.
class TopicHubPage extends StatefulWidget {
  final int topicId;
  const TopicHubPage({super.key, required this.topicId});

  @override
  State<TopicHubPage> createState() => _TopicHubPageState();
}

class _TopicHubPageState extends State<TopicHubPage> {
  bool loading = true;
  Topic? topic;
  Module? module;
  int chapterNumber = 0;
  bool read = false;
  List<Question> questions = const [];
  List<MaterialItem> materials = const [];
  Map<String, String> spec = const {};

  /// The topic's own specification row, before the module's values are mixed
  /// in. Empty fields fall back to the module.
  Map<String, String> ownSpec = const {};
  int blueprintCount = 0;
  int blueprintTotal = 0;

  /// The papers that carry this topic's questions, mock exams and formal
  /// exams apart, each with how many of the topic's questions it holds.
  List<(ExamRow, int)> mockPapers = const [];
  List<(ExamRow, int)> examPapers = const [];

  /// Which papers each of the topic's questions already sits in.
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
    if (t == null) {
      if (mounted) setState(() => loading = false);
      return;
    }
    final mods = await Dao.modules_();
    final i = mods.indexWhere((m) => m.id == t.moduleId);
    final m = i < 0 ? null : mods[i];
    final list = await Dao.topics(t.moduleId);
    final index = list.indexWhere((x) => x.id == t.id);
    final readSet = await ReadChapters.get(t.moduleId);
    final qs = await Dao.questions(QuestionFilter(topicId: t.id, limit: 500));
    final papers = await Dao.examsForTopic(t.id);
    final byQuestion =
        await Dao.examPapersFor([for (final q in qs) q.id]);
    final mats = await Dao.materials(moduleId: t.moduleId);
    final termId = AppState.I.currentTermId;
    var s = <String, String>{};
    var own = <String, String>{};
    var bp = 0;
    var bpTotal = 0;
    if (termId != null) {
      s = await Dao.specForTopic(termId, t.moduleId, t.id);
      own = await Dao.topicSpecRaw(termId, t.id);
      bp = await Dao.blueprintTargetFor(termId, t.id);
      final all = await Dao.blueprintTargets(termId);
      bpTotal = all.values.fold<int>(0, (a, b) => a + b);
    }
    if (!mounted) return;
    AppState.I.topicHubName = t.name;
    setState(() {
      topic = t;
      module = m;
      chapterNumber = index < 0 ? 0 : index + 1;
      read = readSet.contains(t.id);
      questions = qs;
      materials = [for (final x in mats) if (x.topicId == t.id) x];
      spec = s;
      ownSpec = own;
      blueprintCount = bp;
      blueprintTotal = bpTotal;
      mockPapers = [for (final x in papers) if (x.$1.kind == 'mock') x];
      examPapers = [for (final x in papers) if (x.$1.kind != 'mock') x];
      papersByQuestion = byQuestion;
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = topic;
    if (loading) {
      return const Center(
          child: Padding(
              padding: EdgeInsets.all(32), child: CircularProgressIndicator()));
    }
    if (t == null) {
      return const Center(child: Text('This topic is no longer here.'));
    }
    final m = module;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            key: PageStorageKey('topic-hub-${t.id}'),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: t.name,
                  subtitle:
                      '${m == null ? '' : '${m.code} ${m.name} · '}${count(questions.length, 'question')}',
                  actions: [
                    if (m != null)
                      ActionTile(Icons.layers_outlined,
                          tooltip: 'The module',
                          onTap: () => AppState.I.openModuleTopics(m.id)),
                  ],
                ),
                _section('THE CHAPTER'),
                _chapterCard(t),
                _section('MATERIAL${materials.isEmpty ? '' : ' · ${materials.length}'}'),
                _materialsCard(),
                _section('QUESTIONS · ${questions.length}'),
                _questionsBlock(),
                _section('COURSE SPECIFICATION'),
                _specBlock(),
                _section('BLUEPRINT'),
                _blueprintBlock(),
                // The papers this topic is actually examined in, mock exams
                // first: the blueprint says what should be asked, these say
                // where it was asked.
                _section(
                    'MOCK EXAM${mockPapers.isEmpty ? '' : ' · ${mockPapers.length}'}'),
                _papersBlock(mockPapers, mock: true),
                _section('EXAM${examPapers.isEmpty ? '' : ' · ${examPapers.length}'}'),
                _papersBlock(examPapers, mock: false),
              ],
            ),
          ),
        ),
        PrimaryBar(
          child: Row(
            children: [
              if (m != null)
                TextButton(
                  onPressed: () => AppState.I.openModuleTopics(m.id),
                  child: const Text('Open the module'),
                ),
              const SizedBox(width: 8),
              Expanded(
                child: PrimaryAction(
                  label: 'Practice these questions',
                  icon: Icons.play_arrow_rounded,
                  onTap: questions.isEmpty
                      ? null
                      : () => AppState.I.practiceTopic(t.id, t.name),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _section(String text) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(text,
            style: TextStyle(
                fontSize: 10.5,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w700,
                color: T.muted)),
      );

  Widget _chapterCard(Topic t) {
    final chars = (t.body ?? '').length;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      child: InkWell(
        onTap: () => AppState.I.openTopic(t.id),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                  color: T.indigoSoft, borderRadius: BorderRadius.circular(11)),
              child: Icon(Icons.menu_book_outlined, size: 17, color: T.indigo),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      chapterNumber == 0
                          ? 'The chapter'
                          : 'Chapter $chapterNumber · ${t.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: T.ink)),
                  const SizedBox(height: 2),
                  Text(
                      chars == 0
                          ? 'Nothing written in it yet'
                          : '${read ? 'Read' : 'Not read yet'} · ${chars > 1200 ? '${(chars / 1000).toStringAsFixed(1)}k characters' : '$chars characters'}',
                      style: TextStyle(fontSize: 10.5, color: T.muted)),
                ],
              ),
            ),
            Text(read ? 'Read again' : 'Read',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: T.indigoDeep)),
            Icon(Icons.chevron_right, size: 18, color: T.faint),
          ],
        ),
      ),
    );
  }

  Widget _materialsCard() {
    if (materials.isEmpty) {
      return AppCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Text('No files on this topic yet.',
            style: TextStyle(fontSize: 12, color: T.muted)),
      );
    }
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 2),
      child: Column(
        children: [
          for (final x in materials)
            InkWell(
              onTap: () => _openMaterial(x),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                          color: T.indigoSoft,
                          borderRadius: BorderRadius.circular(8)),
                      child: Icon(Icons.insert_drive_file_outlined,
                          size: 14, color: T.indigo),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(x.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: T.ink)),
                    ),
                    Icon(Icons.chevron_right, size: 16, color: T.faint),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openMaterial(MaterialItem x) async {
    final bytes = await Dao.materialBytes(x.id);
    if (!mounted) return;
    if (bytes == null || bytes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This file is not stored on the device.')));
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => MaterialViewerPage(
        title: x.title,
        filename: x.filename,
        mimeType: x.mimeType,
        bytes: bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
      ),
    ));
  }

  Widget _questionsBlock() {
    if (questions.isEmpty) {
      return AppCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Text('No questions in this topic yet.',
            style: TextStyle(fontSize: 12, color: T.muted)),
      );
    }
    final shown = questions.take(3).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < shown.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: AppCard(
              padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
              borderColor: questionFrame(
                      inPaper: (papersByQuestion[shown[i].id] ?? const [])
                          .isNotEmpty,
                      selected: false)
                  .border,
              borderWidth: questionFrame(
                      inPaper: (papersByQuestion[shown[i].id] ?? const [])
                          .isNotEmpty,
                      selected: false)
                  .width,
              child: InkWell(
                onTap: () => AppState.I.openQuestion(shown[i].id),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${i + 1}',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: T.faint)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(questionSnippet(shown[i]),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.4,
                                  fontWeight: FontWeight.w600,
                                  color: T.ink)),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Pill.type(shown[i].type),
                              const SizedBox(width: 8),
                              Text(
                                  '${shown[i].marks.toStringAsFixed(0)} mark${shown[i].marks == 1 ? '' : 's'}',
                                  style: TextStyle(
                                      fontSize: 10, color: T.faint)),
                            ],
                          ),
                          // Which papers this question already sits in, named
                          // on the question itself.
                          if ((papersByQuestion[shown[i].id] ?? const []).isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: Text(
                                paperMark(papersByQuestion[shown[i].id]!),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: T.indigoDeep),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Icon(Icons.chevron_right, size: 16, color: T.faint),
                  ],
                ),
              ),
            ),
          ),
        if (questions.length > shown.length)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => BookQuestionsPage(
                        moduleId: topic!.moduleId,
                        topicId: topic!.id,
                        title: topic!.name,
                      ))),
              child: Text('All ${questions.length} questions'),
            ),
          ),
      ],
    );
  }

  Widget _specBlock() {
    const fields = [
      ('Content', 'content'),
      ('Intended learning outcomes', 'ilos'),
      ('Teaching methods', 'methods'),
      ('Assessment weight', 'assessment'),
    ];
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 2),
      child: Column(
        children: [
          for (final f in fields)
            InkWell(
              onTap: AppState.I.canEdit ? () => _editSpecField(f.$1, f.$2) : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(f.$1,
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: T.ink)),
                          const SizedBox(height: 1),
                          Text(
                              (ownSpec[f.$2] ?? '').trim().isNotEmpty
                                  ? 'Written for this topic'
                                  : ((spec[f.$2] ?? '').trim().isNotEmpty
                                      ? 'From the module'
                                      : 'Not written'),
                              style: TextStyle(
                                  fontSize: 9.5,
                                  color: (spec[f.$2] ?? '').trim().isEmpty
                                      ? T.amber
                                      : T.faint)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                          (spec[f.$2] ?? '').trim().isEmpty
                              ? 'Empty'
                              : (spec[f.$2]!).trim().split('\n').first,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: TextStyle(
                              fontSize: 11,
                              color: (spec[f.$2] ?? '').trim().isEmpty
                                  ? T.amber
                                  : T.muted)),
                    ),
                    Icon(Icons.chevron_right, size: 16, color: T.faint),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Writes one specification field for this topic. Leaving it empty drops the
  /// topic's own row for that field and the module's value shows through
  /// again, so nothing is ever silently lost.
  Future<void> _editSpecField(String label, String field) async {
    final t = topic;
    final m = module;
    final termId = AppState.I.currentTermId;
    if (t == null || m == null || termId == null) return;
    final moduleValue = (spec[field] ?? '').trim();
    final controller = TextEditingController(text: ownSpec[field] ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqDialog(
        title: label,
        subtitle: 'Written for ${t.name}. Leave it empty to use the module\u2019s row instead.',
        saveLabel: 'Save',
        onCancel: () => Navigator.pop(ctx, false),
        onSave: () => Navigator.pop(ctx, true),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: controller,
              maxLines: 5,
              minLines: 3,
              autofocus: true,
              decoration: InputDecoration(
                hintText: moduleValue.isEmpty
                    ? 'Write it for this topic'
                    : 'Empty uses: $moduleValue',
              ),
            ),
          ],
        ),
      ),
    );
    if (saved != true) return;
    final next = Map<String, String>.from(ownSpec);
    next[field] = controller.text.trim();
    await Dao.saveTopicSpec(termId, m.id, t.id, next);
    AppState.I.refresh();
    await _load();
  }

  /// Picks one of this topic's questions, then opens the sheet that puts it
  /// into an exam or a mock exam. This is how an empty block gets filled.
  Future<void> _addOneToPaper(bool mock) async {
    final picked = await showModalBottomSheet<Question>(
      context: context,
      backgroundColor: T.canvas,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Which question goes in?',
                  style: TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700, color: T.ink)),
              const SizedBox(height: 4),
              Text('${count(questions.length, 'question')} in this topic.',
                  style: TextStyle(fontSize: 11.5, color: T.muted)),
              const SizedBox(height: 10),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (var i = 0; i < questions.length; i++)
                      InkWell(
                        onTap: () => Navigator.pop(ctx, questions[i]),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${i + 1}',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: T.faint)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(questionSnippet(questions[i]),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 12.5,
                                        height: 1.4,
                                        color: T.ink)),
                              ),
                              Icon(Icons.chevron_right,
                                  size: 16, color: T.faint),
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
      ),
    );
    if (picked == null || !mounted) return;
    await addQuestionToExamSheet(context, picked, initialMock: mock);
    if (mounted) await _load();
  }

  /// The papers of one kind that carry this topic's questions. Each row opens
  /// the paper, so the topic page is a way into the exam itself.
  Widget _papersBlock(List<(ExamRow, int)> papers, {required bool mock}) {
    if (papers.isEmpty) {
      // An empty block still has to lead somewhere: tapping it does nothing,
      // so the card carries the way to fill it.
      return AppCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                mock
                    ? 'No mock exam carries this topic\u2019s questions yet.'
                    : 'No exam carries this topic\u2019s questions yet.',
                style: TextStyle(fontSize: 11.5, color: T.muted, height: 1.4)),
            if (questions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: TextButton.icon(
                  onPressed: () => _addOneToPaper(mock),
                  icon: const Icon(Icons.add, size: 15),
                  label: Text(
                      mock
                          ? 'Put one of its questions in a mock exam'
                          : 'Put one of its questions in an exam',
                      style: const TextStyle(fontSize: 11.5)),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                  ),
                ),
              ),
          ],
        ),
      );
    }
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
      child: Column(
        children: [
          for (final (paper, inTopic) in papers)
            InkWell(
              onTap: () => AppState.I.openPaper(paper.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: mock ? T.amberSoft : T.indigoSoft,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(mock ? Icons.science_outlined : Icons.description_outlined,
                          size: 15, color: mock ? T.amber : T.indigo),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(paper.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: T.ink)),
                          const SizedBox(height: 1),
                          Text(
                              '$inTopic of ${count(paper.questionCount, 'question')} '
                              'from this topic · ${paper.durationMin} min',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10.5, color: T.muted)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(paper.status,
                        style: TextStyle(fontSize: 10, color: T.faint)),
                    Icon(Icons.chevron_right, size: 16, color: T.faint),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _blueprintBlock() {
    final share = blueprintTotal == 0
        ? 0
        : (blueprintCount * 100 / blueprintTotal).round();
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Questions in the blueprint',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: T.ink)),
              ),
              Text(
                  blueprintCount == 0
                      ? 'None asked'
                      : '${blueprintCount} · $share% of the paper',
                  style: TextStyle(
                      fontSize: 11,
                      color: blueprintCount == 0 ? T.amber : T.muted)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
              blueprintCount == 0
                  ? 'The blueprint does not ask for this topic yet. Set it in the semester blueprint.'
                  : 'Written against this topic in the semester blueprint.',
              style: TextStyle(fontSize: 10.5, color: T.muted, height: 1.4)),
        ],
      ),
    );
  }
}
