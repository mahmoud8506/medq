import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../pdf.dart';
import '../state.dart';
import '../theme.dart';
import 'import_export.dart';
import 'material_actions.dart';
import 'save_file.dart';
import '../slides_export.dart';
import 'widgets.dart';
import 'system.dart';
import '../bank_export.dart';
import 'export_actions.dart';
import 'medq_dialog.dart';

/// One topic on its own page: the material for it first, then its questions.
/// Opened by tapping a topic in the module page.
class TopicPage extends StatefulWidget {
  final int topicId;
  const TopicPage({super.key, required this.topicId});

  @override
  State<TopicPage> createState() => _TopicPageState();
}

class _TopicPageState extends State<TopicPage> {
  Topic? topic;
  Module? module;
  int topicIndex = 0;
  int topicCount = 0;
  List<Question> questions = [];
  List<MaterialItem> materials = [];
  Map<int, List<int>> stats = const {};
  String? typeFilter;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final t = await Dao.topic(widget.topicId);
    if (t == null) {
      if (mounted) setState(() => loading = false);
      return;
    }
    final mods = await Dao.modules_();
    final m = mods.where((e) => e.id == t.moduleId).firstOrNull;
    final topics = await Dao.topics(t.moduleId);
    final qs = await Dao.questions(QuestionFilter(topicId: t.id, limit: 5000));
    final qStats = await Dao.questionStats(qs.map((q) => q.id).toList());
    final mats = m == null
        ? <MaterialItem>[]
        : (await Dao.materials(moduleId: m.id))
            .where((e) => e.topicId == t.id)
            .toList();
    if (!mounted) return;
    setState(() {
      topic = t;
      module = m;
      topicCount = topics.length;
      topicIndex = topics.indexWhere((e) => e.id == t.id);
      questions = qs;
      stats = qStats;
      materials = mats;
      loading = false;
    });
  }

  String get _folderName {
    final m = module;
    if (m == null) return 'MedQ Files';
    return (m.folderName ?? m.name);
  }

  int get _fileCount => materials.where((m) => !materialIsLink(m)).length;
  int get _linkCount => materials.where(materialIsLink).length;

  List<Question> get _shown {
    if (typeFilter == null) return questions;
    return questions.where((q) => q.type == typeFilter).toList();
  }

  int _countOf(String type) => questions.where((q) => q.type == type).length;

  int get _explained => questions.where((q) => q.hasExplanation).length;

  /// One place for the page's messages, so a button can never fail silently:
  /// every action ends with a visible line, green for done, red for the error.
  void _say(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: error ? const Color(0xFFB3261E) : null,
      duration: Duration(seconds: error ? 8 : 4),
    ));
  }

  Future<void> _addFiles() async {
    final m = module;
    if (m == null) {
      _say('This topic is not loaded yet. Try again in a moment.', error: true);
      return;
    }
    try {
      final added = await addMaterialFiles(
        context,
        moduleId: m.id,
        topicId: widget.topicId,
        folderName: _folderName,
        topicName: topic?.name,
      );
      if (!added) {
        _say('No file was added.');
        return;
      }
      await _load();
      AppState.I.refresh();
      _say('File added to ${topic?.name ?? 'this topic'}.');
    } catch (e) {
      _say('Could not add the file: $e', error: true);
    }
  }

  Future<void> _addLink() async {
    final m = module;
    if (m == null) {
      _say('This topic is not loaded yet. Try again in a moment.', error: true);
      return;
    }
    try {
      final added = await addMaterialLink(
        context,
        moduleId: m.id,
        topicId: widget.topicId,
        folderName: _folderName,
        topicName: topic?.name,
      );
      if (!added) {
        _say('No link was added.');
        return;
      }
      await _load();
      AppState.I.refresh();
      _say('Link added to ${topic?.name ?? 'this topic'}.');
    } catch (e) {
      _say('Could not add the link: $e', error: true);
    }
  }

  /// The topic list is loaded without options, so an export reloads each
  /// question with its options and answer.
  Future<List<Question>> _fullQuestions() async {
    final out = <Question>[];
    for (final q in questions) {
      final full = await Dao.question(q.id);
      out.add(full ?? q);
    }
    return out;
  }

  Future<void> _export() async {
    if (questions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('This topic has no questions to export yet.')));
      return;
    }
    final name = '${module?.code ?? 'MedQ'} ${topic?.name ?? 'topic'}.xlsx';
    try {
      final saved = await saveQuestionsXlsx(await _fullQuestions(),
          filename: name, folders: _exportFolders('Topics'));
      _say('Exported ${questions.length} questions to $saved');
    } catch (e) {
      _say('Could not export the Excel file: $e', error: true);
    }
  }

  /// This topic as a deck: one question a slide, the answer next and in the notes.
  /// Where this term's own files go on the phone: MedQ / <term> / <kind>.
  List<String> _exportFolders(String kind) => [
        AppState.I.currentTerm?.name ?? 'Semester',
        kind,
      ];

  Future<void> _exportSlides() async {
    if (questions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This topic has no questions yet.')));
      return;
    }
    try {
      final where = await exportQuestionsToSlides(
        questions,
        fileName:
            '${module?.code ?? 'MedQ'} ${topic?.name ?? 'topic'} slides.pptx',
        folders: _exportFolders('Topics'),
        header: [
          '${topic?.name ?? 'Topic'}',
          if ((module?.name ?? '').isNotEmpty) module!.name,
          '${questions.length} questions',
        ],
      );
      _say('Slides saved to $where');
    } catch (e) {
      _say('Could not build the slides: $e', error: true);
    }
  }

  Future<void> _template() async {
    try {
      final saved = await saveQuestionTemplate();
      _say('Template saved to $saved');
    } catch (e) {
      _say('Could not save the template: $e', error: true);
    }
  }

  /// The topic as a printable PDF: every question with its options, the right
  /// answer marked, and the explanation underneath.
  Future<void> _exportWord() async {
    final t = topic;
    final m = module;
    if (t == null || m == null) return;
    final where = await exportBankWord(
      await _fullQuestions(),
      fileName: 'MedQ ${t.name} questions.docx',
      subtitle: '${m.code} · ${m.name} · ${t.name}',
      objectives: await objectiveTexts(),
    );
    _say('Word saved to $where');
  }

  Future<void> _exportPdf() async {
    if (questions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('This topic has no questions to print yet.')));
      return;
    }
    final doc =
        PdfDoc(title: '${module?.code ?? ''} ${topic?.name ?? ''}'.trim());
    doc.heading(topic?.name ?? 'Topic', size: 16);
    doc.text(
        '${module?.code ?? ''} · ${module?.name ?? ''} · ${questions.length} questions',
        size: 9);
    doc.space(10);
    for (var i = 0; i < questions.length; i++) {
      final q = questions[i];
      doc.heading('${i + 1}. ${q.text}', size: 11);
      if ((q.caseText ?? '').isNotEmpty) doc.text(q.caseText!, size: 9);
      for (final o in q.options) {
        doc.text('${o.label}. ${o.text}${o.isCorrect ? '   ✓' : ''}', size: 10);
      }
      for (final sp in q.subparts) {
        doc.text('• ${sp.prompt}', size: 10);
        if ((sp.modelAnswer ?? '').isNotEmpty)
          doc.text('   Answer: ${sp.modelAnswer}', size: 9);
      }
      if ((q.modelAnswer ?? '').isNotEmpty)
        doc.text('Answer: ${q.modelAnswer}', size: 9);
      if ((q.explanation ?? '').isNotEmpty)
        doc.text('Explanation: ${q.explanation}', size: 9);
      doc.space(8);
    }
    try {
      final bytes = await doc.build();
      final saved = await saveBytes(
          '${module?.code ?? 'MedQ'} ${topic?.name ?? 'topic'}.pdf', bytes);
      _say('PDF saved to $saved');
    } catch (e) {
      _say('Could not build the PDF: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    final t = topic;
    final m = module;
    if (t == null || m == null) {
      return Center(
        child: EmptyState(
          icon: Icons.account_tree_outlined,
          title: 'Topic not found',
          message:
              'It may have been deleted. Open the module to see its topics.',
          action: OutlinedButton(
              onPressed: () => AppState.I.closeTopic(),
              child: const Text('Back to modules')),
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => AppState.I.openModule(m.id),
                    icon: const Icon(Icons.arrow_back, size: 16),
                    label: Text('${m.code} · ${m.name}'),
                  ),
                ),
                PageHeader(
                  title: t.name,
                  subtitle: [
                    'Topic ${topicIndex + 1} of $topicCount',
                    '${questions.length} questions',
                    '$_fileCount files',
                    '$_linkCount links',
                  ].join(' · '),
                  actions: [
                    ActionTile(
                      Icons.track_changes_outlined,
                      tooltip: 'Practice this topic',
                      onTap: questions.isEmpty
                          ? null
                          : () => AppState.I.practiceTopic(t.id, t.name),
                    ),
                    ExcelActions(
                      onTemplate: _template,
                      onImport: () => AppState.I.openImport(
                          moduleId: m.id, topicId: t.id, topicName: t.name),
                      onExport: _export,
                    ),
                    PdfAction(onPressed: questions.isEmpty ? null : _exportPdf),
                  ],
                  menu: [
                    PageMenuItem('Word document', Icons.description_outlined,
                        questions.isEmpty ? () {} : _exportWord),
                    PageMenuItem('PowerPoint slides', Icons.slideshow_outlined,
                        questions.isEmpty ? () {} : _exportSlides),
                  ],
                ),
                AppCard(
                  title: 'Material',
                  subtitle: 'Slides, files and links for this topic',
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton.icon(
                        onPressed: _addFiles,
                        icon: const Icon(Icons.upload_file, size: 15),
                        label: const Text('Add file'),
                      ),
                      const SizedBox(width: 4),
                      TextButton.icon(
                        onPressed: _addLink,
                        icon: const Icon(Icons.link, size: 15),
                        label: const Text('Add link'),
                      ),
                    ],
                  ),
                  child: materials.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Text(
                            'No files or links in this topic yet. Add the lecture slides, a PDF or a reference link.',
                            style: TextStyle(
                                fontSize: 12.5, color: T.muted, height: 1.5),
                          ),
                        )
                      : LayoutBuilder(builder: (context, c) {
                          final wide = c.maxWidth >= 600;
                          final rows = [
                            for (final mat in materials) _materialRow(mat)
                          ];
                          if (!wide) {
                            return Column(children: rows);
                          }
                          final half = (rows.length / 2).ceil();
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                  child: Column(
                                      children: rows.take(half).toList())),
                              const SizedBox(width: 26),
                              Expanded(
                                  child: Column(
                                      children: rows.skip(half).toList())),
                            ],
                          );
                        }),
                ),
                const SizedBox(height: 16),
                LayoutBuilder(builder: (context, c) {
                  final wide = c.maxWidth >= 600;
                  final questionsCard = _questionsCard();
                  final glance = _glanceCard();
                  if (!wide) {
                    return Column(children: [
                      questionsCard,
                      const SizedBox(height: 16),
                      glance
                    ]);
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: questionsCard),
                      const SizedBox(width: 16),
                      Expanded(flex: 2, child: glance),
                    ],
                  );
                }),
              ],
            ),
          ),
        ),
        if (AppState.I.canEdit)
          PrimaryBar(
            child: PrimaryAction(
              label: 'New question',
              icon: Icons.add,
              onTap: () =>
                  AppState.I.newQuestion(moduleId: m.id, topicId: t.id),
            ),
          ),
      ],
    );
  }

  /// Removing a file or a link from this topic, with a clear confirmation.
  Future<void> _removeMaterial(MaterialItem mat) async {
    final name = mat.filename ?? mat.title;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: const Text('Remove this file?',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: Text(
            '"$name" is removed from this topic. This cannot be undone.',
            style: const TextStyle(fontSize: 13, height: 1.5)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFB3261E)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Dao.deleteMaterial(mat.id);
      await _load();
      AppState.I.refresh();
      _say('Removed $name.');
    } catch (e) {
      _say('Could not remove it: $e', error: true);
    }
  }

  /// Changes the name shown for a file or link, and the address of a link.
  Future<void> _editMaterial(MaterialItem mat) async {
    final isLink = materialIsLink(mat);
    final nameCtrl = TextEditingController(text: mat.title);
    final linkCtrl =
        TextEditingController(text: isLink ? (mat.link ?? '') : '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: Text(isLink ? 'Edit link' : 'Edit file'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(hintText: 'Name')),
            if (isLink) ...[
              const SizedBox(height: 12),
              TextField(
                  controller: linkCtrl,
                  decoration: const InputDecoration(hintText: 'Address')),
            ],
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save')),
        ],
      ),
    );
    final name = nameCtrl.text.trim();
    final link = linkCtrl.text.trim();
    nameCtrl.dispose();
    linkCtrl.dispose();
    if (ok != true) return;
    if (name.isEmpty) {
      _say('Give it a name.', error: true);
      return;
    }
    try {
      await Dao.updateMaterial(mat.id, title: name, link: isLink ? link : null);
      await _load();
      _say('Saved $name.');
    } catch (e) {
      _say('Could not save it: $e', error: true);
    }
  }

  Widget _materialRow(MaterialItem mat) {
    final isLink = materialIsLink(mat);
    return InkWell(
      onTap: () => openMaterialItem(context, mat),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            Icon(isLink ? Icons.link : Icons.insert_drive_file_outlined,
                size: 16, color: T.indigo),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                mat.filename ?? mat.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: T.ink),
              ),
            ),
            const SizedBox(width: 8),
            Text(materialSizeLabel(mat),
                style: TextStyle(fontSize: 11, color: T.muted)),
            IconButton(
              tooltip: 'Edit name or link',
              visualDensity: VisualDensity.compact,
              onPressed: () => _editMaterial(mat),
              icon: Icon(Icons.edit_outlined, size: 16, color: T.faint),
            ),
            IconButton(
              tooltip: 'Remove',
              visualDensity: VisualDensity.compact,
              onPressed: () => _removeMaterial(mat),
              icon: Icon(Icons.delete_outline, size: 16, color: T.faint),
            ),
          ],
        ),
      ),
    );
  }

  Widget _questionsCard() {
    final shown = _shown;
    return AppCard(
      title: 'Questions',
      subtitle: 'Every question filed under this topic',
      trailing: Text('${questions.length}',
          style: TextStyle(
              fontSize: 12.5, fontWeight: FontWeight.w700, color: T.muted)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              _typeChip('All ${questions.length}', null, questions.length),
              for (final type in const ['mcq', 'tf', 'essay', 'case', 'osce'])
                _typeChip('${Pill.type(type).text} ${_countOf(type)}', type,
                    _countOf(type)),
            ],
          ),
          const SizedBox(height: 6),
          if (shown.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Text('No questions in this topic yet.',
                  style: TextStyle(fontSize: 12.5, color: T.muted)),
            )
          else
            for (final q in shown) _questionRow(q),
          const SizedBox(height: 10),
          InkWell(
            onTap: () => AppState.I
                .newQuestion(moduleId: module!.id, topicId: topic!.id),
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFCF7EF),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFDCCDB4)),
              ),
              child: Row(
                children: [
                  Icon(Icons.add, size: 15, color: T.indigo),
                  SizedBox(width: 7),
                  Text('Add a question to this topic',
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: T.indigo)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _typeChip(String label, String? type, int count) {
    final on = typeFilter == type;
    final enabled = type == null || count > 0;
    return InkWell(
      onTap: !enabled
          ? null
          : () => setState(() {
                typeFilter = type;
              }),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: on ? T.indigo : const Color(0xFFF4EFE6),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: on ? FontWeight.w700 : FontWeight.w500,
            color: on ? Colors.white : T.muted,
          ),
        ),
      ),
    );
  }

  Widget _questionRow(Question q) {
    final marks = q.marks.toStringAsFixed(q.marks % 1 == 0 ? 0 : 1);
    return InkWell(
      onTap: () => AppState.I.openQuestion(q.id),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: T.borderSoft))),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Pill.type(q.type)),
            const SizedBox(width: 11),
            if (q.image != null)
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(q.image!,
                      width: 44, height: 44, fit: BoxFit.cover),
                ),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(questionSnippet(q),
                      style:
                          TextStyle(fontSize: 12.8, color: T.ink, height: 1.4)),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      if (!q.hasExplanation)
                        Padding(
                          padding: EdgeInsets.only(right: 6),
                          child: Pill('No explanation',
                              color: T.amber, bg: T.amberSoft, small: true),
                        ),
                      Text(
                        [
                          '$marks ${q.marks == 1 ? 'mark' : 'marks'}',
                          if (q.options.isNotEmpty)
                            '${q.options.length} options',
                          q.usedCount == 0 ? 'new' : 'used ${q.usedCount}x',
                          if ((stats[q.id]?.first ?? 0) > 0)
                            'answered ${stats[q.id]!.first} · ${((stats[q.id]!.last / stats[q.id]!.first) * 100).round()}% correct',
                        ].join(' · '),
                        style: TextStyle(fontSize: 10.5, color: T.faint),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            CardAction(Icons.edit_outlined,
                tooltip: 'Edit question', onTap: () => AppState.I.openQuestion(q.id)),
            if (AppState.I.canEdit)
              CardAction(Icons.delete_outline,
                  tooltip: 'Delete question', danger: true, onTap: () => _deleteQuestion(q)),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteQuestion(Question q) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: const Text('Delete this question?'),
        content: const Text('It goes to the trash and can be brought back from there.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (yes != true) return;
    await Dao.deleteQuestions([q.id]);
    AppState.I.refresh();
    if (mounted) setState(() => questions = questions.where((x) => x.id != q.id).toList());
  }

  Widget _glanceCard() {
    final used = questions.fold<int>(0, (sum, q) => sum + q.usedCount);
    final coverage = questions.isEmpty ? 0.0 : _explained / questions.length;
    return AppCard(
      title: 'At a glance',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _glanceRow('Questions', '${questions.length}'),
          _glanceRow('With explanation', '$_explained of ${questions.length}'),
          const SizedBox(height: 10),
          CoverageBar(coverage),
          const SizedBox(height: 10),
          _glanceRow('Used in exams', '$used ${used == 1 ? 'time' : 'times'}'),
          _glanceRow('Material', '$_fileCount files · $_linkCount links'),
          _glanceRow('Module', '${module?.code ?? ''} · ${module?.name ?? ''}'),
        ],
      ),
    );
  }

  Widget _glanceRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Expanded(
              child: Text(label,
                  style: TextStyle(fontSize: 12.5, color: T.muted))),
          Text(value,
              style: TextStyle(
                  fontSize: 12.5, fontWeight: FontWeight.w700, color: T.ink)),
        ],
      ),
    );
  }
}
