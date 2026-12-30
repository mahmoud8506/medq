import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../flashcard.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'add_to_exam.dart';
import 'osce_editor.dart';
import 'medq_dialog.dart';
import 'question_preview.dart';
import 'widgets.dart';
import 'system.dart';

class QuestionEditorPage extends StatefulWidget {
  final int? questionId;
  const QuestionEditorPage({super.key, this.questionId});

  @override
  State<QuestionEditorPage> createState() => _QuestionEditorPageState();
}

class _QuestionEditorPageState extends State<QuestionEditorPage> {
  final _text = TextEditingController();
  final _textAr = TextEditingController();
  final _explanation = TextEditingController();
  final _tags = TextEditingController();
  final _caseText = TextEditingController();
  final _modelAnswer = TextEditingController();
  final _rubric = TextEditingController();
  final _code = TextEditingController();
  final _marks = TextEditingController(text: '1');
  final _minutes = TextEditingController(text: '');

  String type = 'mcq';
  final OsceDraft _osce = OsceDraft();
  List<StationType> stationTypes = const [];
  String difficulty = 'medium';
  String bloom = 'Understand';
  int? moduleId;
  int? loId;
  List<({int id, String text})> loOptions = [];
  int? topicId;
  List<Module> modules = [];
  List<Topic> topics = [];
  List<TextEditingController> optionTexts = [];
  List<bool> optionCorrect = [];
  List<Uint8List?> optionImages = [];
  Uint8List? stemImage;
  List<TextEditingController> subPrompts = [];
  List<TextEditingController> subMarks = [];
  List<TextEditingController> subAnswers = [];
  // One list per sub-question: the choices it offers when it is answered by
  // picking an option instead of writing an answer.
  List<List<TextEditingController>> subChoices = [];
  List<List<bool>> subChoiceCorrect = [];
  bool loading = true;
  bool saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_text, _textAr, _explanation, _tags, _caseText, _modelAnswer, _rubric, _code, _marks, _minutes]) {
      c.dispose();
    }
    for (final c in [...optionTexts, ...subPrompts, ...subMarks, ...subAnswers]) {
      c.dispose();
    }
    for (final list in subChoices) {
      for (final c in list) {
        c.dispose();
      }
    }
    super.dispose();
  }

  void _ensureOptions(int count) {
    while (optionTexts.length < count) {
      optionTexts.add(TextEditingController());
      optionCorrect.add(false);
      optionImages.add(null);
    }
    while (optionTexts.length > count) {
      optionTexts.removeLast().dispose();
      optionCorrect.removeLast();
      optionImages.removeLast();
    }
  }

  Future<void> _load() async {
    modules = await Dao.modules_();
    stationTypes = await Dao.stationTypes();
    if (widget.questionId != null) {
      final q = await Dao.question(widget.questionId!);
      if (q != null) {
        type = q.type;
        _text.text = q.text;
        _textAr.text = q.textAr ?? '';
        _explanation.text = q.explanation ?? '';
        _tags.text = q.tags ?? '';
        _caseText.text = q.caseText ?? '';
        _modelAnswer.text = q.modelAnswer ?? '';
        _rubric.text = q.rubric ?? '';
        _code.text = q.code ?? '';
        _marks.text = q.marks.toStringAsFixed(q.marks % 1 == 0 ? 0 : 1);
        _minutes.text = q.suggestedMin == 0 ? '' : q.suggestedMin.toStringAsFixed(q.suggestedMin % 1 == 0 ? 0 : 1);
        stemImage = q.image;
        difficulty = q.difficulty;
        bloom = q.bloom ?? 'Understand';
        moduleId = q.moduleId;
        loId = q.loId;
        topicId = q.topicId;
        if (q.moduleId != null) topics = await Dao.topics(q.moduleId!);
        await _loadObjectives();
        if (q.type == 'osce') await _osce.load(q.id);
        if (q.type == 'mcq' || q.type == 'tf') {
          _ensureOptions(q.options.length < 2 ? 4 : q.options.length);
          for (var i = 0; i < q.options.length && i < optionTexts.length; i++) {
            optionTexts[i].text = q.options[i].text;
            optionCorrect[i] = q.options[i].isCorrect;
            optionImages[i] = q.options[i].image;
          }
        } else if (q.type == 'case') {
          for (final s in q.subparts) {
            subPrompts.add(TextEditingController(text: s.prompt));
            subMarks.add(TextEditingController(text: s.marks.toStringAsFixed(0)));
            subAnswers.add(TextEditingController(text: s.modelAnswer ?? ''));
            subChoices.add([for (final o in s.options) TextEditingController(text: o.text)]);
            subChoiceCorrect.add([for (final o in s.options) o.isCorrect]);
          }
        }
      }
    } else {
      moduleId = AppState.I.presetModuleId;
      topicId = AppState.I.presetTopicId;
      if (AppState.I.presetType != null) type = AppState.I.presetType!;
      final passage = AppState.I.presetQuestionText;
      if (passage != null && passage.trim().isNotEmpty) {
        _text.text = passage.trim();
        AppState.I.presetQuestionText = null;
      }
      if (moduleId != null) topics = await Dao.topics(moduleId!);
      await _loadObjectives();
      _ensureOptions(4);
    }
    if (mounted) setState(() => loading = false);
  }

  void _setType(String t) {
    setState(() {
      type = t;
      if (t == 'mcq') {
        _ensureOptions(optionTexts.length >= 4 ? optionTexts.length : 4);
        if (_marks.text == '1' || _marks.text.isEmpty) _marks.text = '1';
      } else if (t == 'tf') {
        _ensureOptions(2);
        optionTexts[0].text = 'True';
        optionTexts[1].text = 'False';
        if (!optionCorrect[0] && !optionCorrect[1]) optionCorrect[0] = true;
      } else if (t == 'essay') {
        if (_marks.text == '1') _marks.text = '5';
      } else if (t == 'case') {
        if (_marks.text == '1') _marks.text = '10';
        if (subPrompts.isEmpty) _addSubpart();
      } else if (t == 'mr') {
        _ensureOptions(optionTexts.length >= 4 ? optionTexts.length : 4);
        if (_marks.text == '1' || _marks.text.isEmpty) _marks.text = '2';
      } else if (t == 'fill' || t == 'short') {
        if (_marks.text == '1' || _marks.text.isEmpty) _marks.text = '2';
      } else if (t == 'ordering' || t == 'matching') {
        _ensureOptions(optionTexts.length >= 3 ? optionTexts.length : 3);
        if (_marks.text == '1' || _marks.text.isEmpty) _marks.text = '3';
      }
    });
  }

  void _addSubpart() {
    setState(() {
      subPrompts.add(TextEditingController());
      subMarks.add(TextEditingController(text: '2'));
      subAnswers.add(TextEditingController());
      subChoices.add(<TextEditingController>[]);
      subChoiceCorrect.add(<bool>[]);
    });
  }

  /// Picks a picture for the question or one of its options. Kept in the
  /// database with the question, so it travels with the backup.
  Future<Uint8List?> _pickImage() async {
    try {
      final picked = await FilePicker.pickFiles(type: FileType.image);
      final file = picked.firstOrNull;
      if (file == null) return null;
      final bytes = await file.xFile.readAsBytes();
      if (bytes.length > 6 * 1024 * 1024) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('That picture is larger than 6 MB. Use a smaller one.')),
          );
        }
        return null;
      }
      return bytes;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not read that picture: $e')));
      }
      return null;
    }
  }

  /// A small preview of the picture with the two buttons that go with it.
  Widget _imageSlot(Uint8List? bytes, {required VoidCallback onPick, required VoidCallback onClear, String label = 'Add picture'}) {
    if (bytes == null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: onPick,
          icon: const Icon(Icons.image_outlined, size: 16),
          label: Text(label),
        ),
      );
    }
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.memory(bytes, width: 96, height: 96, fit: BoxFit.cover),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text('${(bytes.length / 1024).round()} KB',
              style: TextStyle(fontSize: 11.5, color: T.muted)),
        ),
        TextButton(onPressed: onPick, child: const Text('Replace')),
        TextButton(onPressed: onClear, child: const Text('Remove')),
      ],
    );
  }

  /// The question as a post image: square for the feed or tall for a story,
  /// with the answer image and a caption to paste.
  Future<void> _postCard() async {
    final q = widget.questionId == null ? null : await Dao.question(widget.questionId!);
    if (q == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Save the question first, then the post image can be made from it.')),
        );
      }
      return;
    }
    var story = false;
    var withFooter = false;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => MedqDialog(
          title: 'Post image',
          subtitle: 'A question image and an answer image, plus a caption with the answer as text.',
          saveLabel: 'Make the images',
          onCancel: () => Navigator.pop(ctx, false),
          onSave: () => Navigator.pop(ctx, true),
          choices: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Square 1080')),
                ButtonSegment(value: true, label: Text('Story 1080x1920')),
              ],
              selected: {story},
              onSelectionChanged: (v) => setLocal(() => story = v.first),
            ),
          ],
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Add the doctor line at the bottom', style: TextStyle(fontSize: 13)),
            value: withFooter,
            onChanged: (v) => setLocal(() => withFooter = v),
          ),
        ),
      ),
    );
    if (go != true) return;
    final saved = await exportFlashcards(q, story: story, footer: withFooter ? doctorFooter : null);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Saved: ${saved.map((s) => s.split('/').last).join(', ')}')));
  }

  /// Deletes the question being edited, after asking. It goes to the trash,
  /// so it can be brought back.
  Future<void> _deleteQuestion() async {
    final id = widget.questionId;
    if (id == null) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: const Text('Delete this question?'),
        content: const Text('The question goes to the trash with its choices and sub-questions.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (yes != true) return;
    await Dao.deleteQuestions([id]);
    AppState.I.refresh();
    AppState.I.closeQuestion();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Question deleted. It is in the trash.')));
    }
  }

  Future<void> _save() async {
    if (type != 'osce' && _text.text.trim().isEmpty && _caseText.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Write the question text first.')));
      return;
    }
    setState(() => saving = true);
    final draft = QuestionDraft(
      id: widget.questionId,
      moduleId: moduleId,
      loId: loId,
      topicId: topicId,
      type: type,
      code: _code.text.trim().isEmpty ? null : _code.text.trim(),
      text: type == 'osce'
          ? (_osce.scenario.text.trim().isEmpty
              ? (_osce.objective.text.trim().isEmpty ? 'OSCE station' : _osce.objective.text.trim())
              : _osce.scenario.text.trim())
          : type == 'case' && _text.text.trim().isEmpty
              ? 'Case scenario'
              : _text.text.trim(),
      textAr: _textAr.text.trim().isEmpty ? null : _textAr.text.trim(),
      explanation: _explanation.text.trim().isEmpty ? null : _explanation.text.trim(),
      tags: _normaliseTags(_tags.text),
      difficulty: difficulty,
      bloom: bloom,
      marks: double.tryParse(_marks.text.trim()) ?? 1,
      suggestedMin: double.tryParse(_minutes.text.trim()) ?? 0,
      caseText: type == 'case' ? _caseText.text.trim() : null,
      modelAnswer: const {'essay', 'short', 'fill'}.contains(type) ? _modelAnswer.text.trim() : null,
      rubric: type == 'essay' ? _rubric.text.trim() : null,
      options: const {'mcq', 'mr', 'tf', 'image', 'ordering', 'matching'}.contains(type)
          ? [
              for (var i = 0; i < optionTexts.length; i++)
                DraftOption(String.fromCharCode(65 + i),
                    text: optionTexts[i].text, correct: optionCorrect[i], image: optionImages[i]),
            ]
          : const [],
      imageBytes: stemImage,
      subparts: [
        for (var i = 0; i < subPrompts.length; i++)
          DraftSubpart(
            prompt: subPrompts[i].text,
            marks: double.tryParse(subMarks[i].text.trim()) ?? 1,
            modelAnswer: subAnswers[i].text.trim().isEmpty ? null : subAnswers[i].text.trim(),
            options: [
              for (var j = 0; j < (i < subChoices.length ? subChoices[i].length : 0); j++)
                if (subChoices[i][j].text.trim().isNotEmpty)
                  QOption(
                    id: 0,
                    label: String.fromCharCode(65 + j),
                    text: subChoices[i][j].text.trim(),
                    isCorrect: j < subChoiceCorrect[i].length && subChoiceCorrect[i][j],
                  ),
            ],
          ),
      ],
    );
    final savedId = await Dao.saveQuestion(draft);
    if (type == 'osce') {
      await Dao.saveOsceStation(_osce.stationFor(savedId == 0 ? (widget.questionId ?? 0) : savedId));
    }
    AppState.I.refresh();
    AppState.I.closeQuestion();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Question saved.')));
    }
  }

  /// The question exactly as the editor holds it now, built the same way the
  /// save builds it but without touching the database. The preview reads this,
  /// so an unsaved question can be seen the way a student will meet it.
  Question _previewQuestion() {
    final marks = double.tryParse(_marks.text.trim()) ?? 1;
    final text = type == 'osce'
        ? (_osce.scenario.text.trim().isEmpty
            ? (_osce.objective.text.trim().isEmpty ? 'OSCE station' : _osce.objective.text.trim())
            : _osce.scenario.text.trim())
        : type == 'case' && _text.text.trim().isEmpty
            ? 'Case scenario'
            : _text.text.trim();
    return Question(
      id: widget.questionId ?? 0,
      moduleId: moduleId,
      topicId: topicId,
      type: type,
      code: _code.text.trim().isEmpty ? null : _code.text.trim(),
      text: text,
      textAr: _textAr.text.trim().isEmpty ? null : _textAr.text.trim(),
      explanation: _explanation.text.trim().isEmpty ? null : _explanation.text.trim(),
      difficulty: difficulty,
      bloom: bloom,
      marks: marks,
      caseText: type == 'case' ? _caseText.text.trim() : null,
      modelAnswer: const {'essay', 'short', 'fill'}.contains(type) ? _modelAnswer.text.trim() : null,
      rubric: type == 'essay' ? _rubric.text.trim() : null,
      options: const {'mcq', 'mr', 'tf', 'image', 'ordering', 'matching'}.contains(type)
          ? [
              for (var i = 0; i < optionTexts.length; i++)
                QOption(
                  id: i,
                  label: String.fromCharCode(65 + i),
                  text: optionTexts[i].text,
                  isCorrect: i < optionCorrect.length && optionCorrect[i],
                  image: i < optionImages.length ? optionImages[i] : null,
                ),
            ]
          : const [],
      image: stemImage,
      subparts: [
        for (var i = 0; i < subPrompts.length; i++)
          QSubpart(
            id: i,
            prompt: subPrompts[i].text,
            marks: double.tryParse(subMarks[i].text.trim()) ?? 1,
            modelAnswer: subAnswers[i].text.trim().isEmpty ? null : subAnswers[i].text.trim(),
            options: [
              for (var j = 0; j < (i < subChoices.length ? subChoices[i].length : 0); j++)
                if (subChoices[i][j].text.trim().isNotEmpty)
                  QOption(
                    id: j,
                    label: String.fromCharCode(65 + j),
                    text: subChoices[i][j].text.trim(),
                    isCorrect: j < subChoiceCorrect[i].length && subChoiceCorrect[i][j],
                  ),
            ],
          ),
      ],
    );
  }

  /// Puts the question being edited into an exam or a mock exam.
  Future<void> _addToExam() async {
    final added = await addQuestionToExamSheet(context, _previewQuestion());
    if (added && mounted) await _load();
  }

  /// Opens the question the way a student receives it. It reads the fields as
  /// they stand, so nothing has to be saved first, and closing it changes
  /// nothing in the editor.
  Future<void> _openPreview() async {
    final station = type == 'osce' ? _osce.stationFor(widget.questionId ?? 0) : null;
    await QuestionPreviewDialog.show(context, _previewQuestion(), station: station);
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    final isNew = widget.questionId == null;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: isNew ? 'New question' : 'Edit question',
            subtitle: '${Pill.type(type).text} · ${_marks.text} mark(s)',
            actions: [
              // Only a saved question has an id a paper can hold, so the
              // action is hidden until the new one is saved.
              if (!isNew)
                ActionTile(Icons.playlist_add,
                    tooltip: 'Add to an exam',
                    onTap: saving ? null : _addToExam),
              ActionTile(Icons.photo_size_select_actual_outlined,
                  tooltip: 'Post card', onTap: saving ? null : _postCard),
              if (!isNew)
                ActionTile(Icons.delete_outline,
                    tooltip: 'Delete question', onTap: saving ? null : _deleteQuestion),
            ],
          ),
          LayoutBuilder(builder: (context, c) {
            final wide = c.maxWidth >= 600;
            final main = Column(children: [
              if (type == 'osce')
                OsceEditorBlock(draft: _osce, types: stationTypes, onChanged: () => setState(() {}))
              else
                _questionCard(),
              if (type != 'osce') ...[
                const SizedBox(height: 16),
                _answerCard(),
                const SizedBox(height: 16),
                _explanationCard(),
              ] else ...[
                const SizedBox(height: 16),
                _explanationCard(),
              ],
            ]);
            final side = _detailsCard();
            if (!wide) return Column(children: [side, const SizedBox(height: 16), main]);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 6, child: main),
                const SizedBox(width: 16),
                Expanded(flex: 4, child: side),
              ],
            );
          }),
        ],
      ),
      ),
    ),
        EditorSaveBar(
          saveLabel: 'Save question',
          onSave: _save,
          onCancel: () => AppState.I.closeQuestion(),
          busy: saving,
          extraActions: [
            SizedBox(
              width: 44,
              height: kPrimaryHeight,
              child: IconButton(
                tooltip: 'Preview as a student',
                onPressed: saving ? null : _openPreview,
                icon: Icon(Icons.visibility_outlined, size: 20, color: T.indigo),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _typeSelector() {
    final types = [
      ('mcq', 'Multiple choice', Icons.radio_button_checked),
      ('mr', 'Multiple response', Icons.check_box_outlined),
      ('tf', 'True / False', Icons.toggle_on_outlined),
      ('essay', 'Essay', Icons.subject),
      ('short', 'Short answer', Icons.short_text),
      ('fill', 'Fill in the blank', Icons.text_fields),
      ('ordering', 'Ordering', Icons.swap_vert),
      ('matching', 'Matching', Icons.compare_arrows),
      ('case', 'Case scenario', Icons.account_tree_outlined),
      ('osce', 'OSCE station', Icons.medical_services_outlined),
    ];
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final t in types)
          InkWell(
            onTap: () => _setType(t.$1),
            borderRadius: BorderRadius.circular(9),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: type == t.$1 ? T.indigoSoft : Colors.white,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: type == t.$1 ? const Color(0xFFC7CBF8) : T.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(t.$3, size: 15, color: type == t.$1 ? T.indigo : T.muted),
                  const SizedBox(width: 6),
                  Text(t.$2,
                      style: TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w600, color: type == t.$1 ? T.indigo : T.inkSoft)),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _questionCard() {
    return AppCard(
      title: 'Question',
      subtitle: 'English text is what students see; the Arabic version is optional',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _typeSelector(),
          const SizedBox(height: 16),
          if (type == 'osce') ...[
            Text(
              'An OSCE station is saved as a question of type OSCE, so it counts in the bank and can go into an exam.',
              style: TextStyle(fontSize: 12, color: T.muted, height: 1.4),
            ),
          ] else if (type == 'case') ...[
            _label('Case scenario'),
            TextField(
              controller: _caseText,
              maxLines: null,
              decoration: const InputDecoration(hintText: 'A 29-year-old G2P1 at 33 weeks presents with...'),
            ),
            const SizedBox(height: 14),
            _label('Question stem'),
            TextField(
              controller: _text,
              maxLines: null,
              decoration: const InputDecoration(hintText: 'Overall question for the case'),
            ),
          ] else ...[
            _label('Question text'),
            TextField(
              controller: _text,
              maxLines: null,
              decoration: const InputDecoration(hintText: 'Write the question stem here'),
            ),
          ],
          const SizedBox(height: 14),
          _label('Picture with the question (optional)'),
          _imageSlot(
            stemImage,
            label: 'Add a picture',
            onPick: () async {
              final bytes = await _pickImage();
              if (bytes != null && mounted) setState(() => stemImage = bytes);
            },
            onClear: () => setState(() => stemImage = null),
          ),
          const SizedBox(height: 14),
          _label('Arabic text (optional)'),
          Directionality(
            textDirection: TextDirection.rtl,
            child: TextField(
              controller: _textAr,
              maxLines: null,
              textAlign: TextAlign.right,
              decoration: const InputDecoration(hintText: 'النص العربي للسؤال (اختياري)'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _answerCard() {
    if (type == 'mcq') {
      return AppCard(
        title: 'Answer options',
        subtitle: 'Tick the correct answer',
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (optionTexts.length < 5)
              TextButton.icon(
                onPressed: () => setState(() => _ensureOptions(optionTexts.length + 1)),
                icon: const Icon(Icons.add, size: 15),
                label: const Text('Add option'),
              ),
            if (optionTexts.length > 4)
              TextButton(
                onPressed: () => setState(() => _ensureOptions(optionTexts.length - 1)),
                child: const Text('Remove'),
              ),
          ],
        ),
        child: Column(
          children: [
            for (var i = 0; i < optionTexts.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Radio<int>(
                      value: i,
                      groupValue: optionCorrect.indexOf(true),
                      onChanged: (v) => setState(() {
                        for (var j = 0; j < optionCorrect.length; j++) {
                          optionCorrect[j] = j == v;
                        }
                      }),
                      activeColor: T.indigo,
                    ),
                    Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: optionCorrect[i] ? T.greenSoft : const Color(0xFFF1F2F6),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(String.fromCharCode(65 + i),
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w700, color: optionCorrect[i] ? T.green : T.muted)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TextField(
                            controller: optionTexts[i],
                            maxLines: null,
                            decoration: InputDecoration(hintText: 'Option ${String.fromCharCode(65 + i)}'),
                          ),
                          if (optionImages[i] != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Row(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: Image.memory(optionImages[i]!, width: 64, height: 64, fit: BoxFit.cover),
                                  ),
                                  const SizedBox(width: 8),
                                  TextButton(
                                    onPressed: () => setState(() => optionImages[i] = null),
                                    child: const Text('Remove picture'),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Picture in this option',
                      onPressed: () async {
                        final bytes = await _pickImage();
                        if (bytes != null && mounted) setState(() => optionImages[i] = bytes);
                      },
                      icon: Icon(Icons.add_photo_alternate_outlined,
                          size: 19, color: optionImages[i] == null ? T.faint : T.indigo),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    }
    if (type == 'tf') {
      return AppCard(
        title: 'Answer',
        child: Row(
          children: [
            for (var i = 0; i < 2; i++)
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Row(
                  children: [
                    Radio<int>(
                      value: i,
                      groupValue: optionCorrect.indexOf(true),
                      onChanged: (v) => setState(() {
                        optionCorrect[0] = v == 0;
                        optionCorrect[1] = v == 1;
                      }),
                      activeColor: T.indigo,
                    ),
                    Text(i == 0 ? 'True' : 'False', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: T.inkSoft)),
                  ],
                ),
              ),
          ],
        ),
      );
    }
    if (type == 'mr') {
      return AppCard(
        title: 'Answer options',
        subtitle: 'Tick every correct answer',
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (optionTexts.length < 6)
              TextButton.icon(
                onPressed: () => setState(() => _ensureOptions(optionTexts.length + 1)),
                icon: const Icon(Icons.add, size: 15),
                label: const Text('Add option'),
              ),
            if (optionTexts.length > 3)
              TextButton(
                onPressed: () => setState(() => _ensureOptions(optionTexts.length - 1)),
                child: const Text('Remove'),
              ),
          ],
        ),
        child: Column(
          children: [
            for (var i = 0; i < optionTexts.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Checkbox(
                      value: optionCorrect[i],
                      activeColor: T.green,
                      onChanged: (v) => setState(() => optionCorrect[i] = v ?? false),
                    ),
                    Container(
                      width: 24,
                      height: 24,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: optionCorrect[i] ? T.greenSoft : const Color(0xFFF1F2F6),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(String.fromCharCode(65 + i),
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w700, color: optionCorrect[i] ? T.green : T.muted)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: optionTexts[i],
                        maxLines: null,
                        decoration: InputDecoration(hintText: 'Option ${String.fromCharCode(65 + i)}'),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    }
    if (type == 'ordering') {
      return AppCard(
        title: 'Correct order',
        subtitle: 'Write the items in the correct order, top to bottom',
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (optionTexts.length < 8)
              TextButton.icon(
                onPressed: () => setState(() => _ensureOptions(optionTexts.length + 1)),
                icon: const Icon(Icons.add, size: 15),
                label: const Text('Add item'),
              ),
            if (optionTexts.length > 2)
              TextButton(
                onPressed: () => setState(() => _ensureOptions(optionTexts.length - 1)),
                child: const Text('Remove'),
              ),
          ],
        ),
        child: Column(
          children: [
            for (var i = 0; i < optionTexts.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(7)),
                      child: Text('${i + 1}',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: T.indigoDeep)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: optionTexts[i],
                        maxLines: null,
                        decoration: InputDecoration(hintText: 'Step ${i + 1}'),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    }
    if (type == 'matching') {
      return AppCard(
        title: 'Matching pairs',
        subtitle: 'Each line is one pair, written as: left side = right side',
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (optionTexts.length < 8)
              TextButton.icon(
                onPressed: () => setState(() => _ensureOptions(optionTexts.length + 1)),
                icon: const Icon(Icons.add, size: 15),
                label: const Text('Add pair'),
              ),
            if (optionTexts.length > 2)
              TextButton(
                onPressed: () => setState(() => _ensureOptions(optionTexts.length - 1)),
                child: const Text('Remove'),
              ),
          ],
        ),
        child: Column(
          children: [
            for (var i = 0; i < optionTexts.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(7)),
                      child: Text('${i + 1}',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: T.indigoDeep)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: optionTexts[i],
                        maxLines: null,
                        decoration: const InputDecoration(hintText: 'e.g. Pre-eclampsia = Hypertension after 20 weeks'),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      );
    }
    if (type == 'fill' || type == 'short') {
      return AppCard(
        title: type == 'fill' ? 'Accepted answers' : 'Model answer',
        subtitle: type == 'fill'
            ? 'Separate alternative accepted answers with a semicolon ;'
            : 'Shown to the student when they reveal the answer',
        child: TextField(
          controller: _modelAnswer,
          maxLines: type == 'fill' ? 3 : 6,
          decoration: InputDecoration(
              hintText: type == 'fill' ? 'e.g. magnesium sulphate; MgSO4' : 'Write the model answer'),
        ),
      );
    }
    if (type == 'essay') {
      return AppCard(
        title: 'Model answer',
        subtitle: 'Used when you correct the essay',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _modelAnswer,
              maxLines: null,
              decoration: const InputDecoration(hintText: 'Write the model answer'),
            ),
            const SizedBox(height: 14),
            _label('Marking rubric'),
            TextField(
              controller: _rubric,
              maxLines: null,
              decoration: const InputDecoration(hintText: 'e.g. Definition 2 marks, management 4 marks'),
            ),
          ],
        ),
      );
    }
    return AppCard(
      title: 'Case sub-questions',
      subtitle: 'Each sub-question carries its own marks',
      trailing: TextButton.icon(
        onPressed: _addSubpart,
        icon: const Icon(Icons.add, size: 15),
        label: const Text('Add sub-question'),
      ),
      child: Column(
        children: [
          for (var i = 0; i < subPrompts.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFCFCFE),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: T.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('${i + 1}.', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: T.indigo)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: subPrompts[i],
                          maxLines: null,
                          decoration: const InputDecoration(hintText: 'What is the diagnosis?'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 74,
                        child: TextField(
                          controller: subMarks[i],
                          decoration: const InputDecoration(hintText: 'Marks'),
                        ),
                      ),
                      IconButton(
                        onPressed: () => setState(() {
                          subPrompts.removeAt(i).dispose();
                          subMarks.removeAt(i).dispose();
                          subAnswers.removeAt(i).dispose();
                          if (i < subChoices.length) {
                            for (final c in subChoices.removeAt(i)) {
                              c.dispose();
                            }
                            subChoiceCorrect.removeAt(i);
                          }
                        }),
                        icon: Icon(Icons.delete_outline, size: 16, color: T.muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: subAnswers[i],
                    maxLines: null,
                    decoration: const InputDecoration(hintText: 'Model answer for this sub-question'),
                  ),
                  const SizedBox(height: 6),
                  _subChoicesBlock(i),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// The choices of one sub-question. Empty means the sub-question is answered
  /// in writing; with choices it is marked like a multiple choice question.
  Widget _subChoicesBlock(int i) {
    final choices = i < subChoices.length ? subChoices[i] : <TextEditingController>[];
    if (choices.isEmpty) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => setState(() {
            while (subChoices.length <= i) {
              subChoices.add(<TextEditingController>[]);
              subChoiceCorrect.add(<bool>[]);
            }
            for (var k = 0; k < 4; k++) {
              subChoices[i].add(TextEditingController());
              subChoiceCorrect[i].add(k == 0);
            }
          }),
          icon: const Icon(Icons.radio_button_checked, size: 15),
          label: const Text('Answer this sub-question with choices'),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 4),
        Text('Choices (tap the circle to mark the correct one)',
            style: TextStyle(fontSize: 11, color: T.muted)),
        for (var j = 0; j < choices.length; j++)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Correct answer',
                  onPressed: () => setState(() {
                    for (var k = 0; k < subChoiceCorrect[i].length; k++) {
                      subChoiceCorrect[i][k] = k == j;
                    }
                  }),
                  icon: Icon(
                    j < subChoiceCorrect[i].length && subChoiceCorrect[i][j]
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    size: 18,
                    color: j < subChoiceCorrect[i].length && subChoiceCorrect[i][j] ? T.green : T.muted,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
                SizedBox(
                  width: 18,
                  child: Text(String.fromCharCode(65 + j),
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: T.ink)),
                ),
                Expanded(
                  child: TextField(
                    controller: choices[j],
                    maxLines: null,
                    decoration: const InputDecoration(hintText: 'Choice'),
                  ),
                ),
                IconButton(
                  tooltip: 'Remove choice',
                  onPressed: () => setState(() {
                    subChoices[i].removeAt(j).dispose();
                    subChoiceCorrect[i].removeAt(j);
                  }),
                  icon: Icon(Icons.close, size: 15, color: T.muted),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
        Row(
          children: [
            TextButton.icon(
              onPressed: () => setState(() {
                subChoices[i].add(TextEditingController());
                subChoiceCorrect[i].add(false);
              }),
              icon: const Icon(Icons.add, size: 15),
              label: const Text('Add choice'),
            ),
            TextButton(
              onPressed: () => setState(() {
                for (final c in subChoices[i]) {
                  c.dispose();
                }
                subChoices[i].clear();
                subChoiceCorrect[i].clear();
              }),
              child: const Text('Back to a written answer'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _explanationCard() {
    return AppCard(
      title: 'Explanation',
      subtitle: 'Shown after answering in practice mode',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _explanation,
            maxLines: null,
            decoration: const InputDecoration(hintText: 'Why the correct answer is correct, and why the others are not'),
          ),
          const SizedBox(height: 14),
          _label('Tags'),
          TextField(
            controller: _tags,
            decoration: const InputDecoration(
              hintText: 'Comma separated, e.g. high-yield, exam 2024, difficult',
            ),
          ),
          const SizedBox(height: 6),
          const Text('Used to group questions and to filter the question bank.', style: TextStyle(fontSize: 12)),
        ],
      ),
    );
  }

  /// The objectives that belong to the chosen module, read from its course
  /// specification. A question may link to one of them, or to none at all.
  Future<void> _loadObjectives() async {
    final module = moduleId;
    loOptions = [];
    if (module == null) {
      setState(() {});
      return;
    }
    final termId = AppState.I.currentTermId;
    final spec = termId == null ? const <String, String>{} : await Dao.courseSpec(termId, module);
    final texts = <String>{
      ...(spec['objectives'] ?? '').split('\n'),
      ...(spec['ilos'] ?? '').split('\n'),
    }.map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
    final rows = await Dao.learningObjectives(termId: termId);
    final byText = <String, int>{
      for (final r in rows)
        if ((r['module_id'] as int?) == module) ((r['text'] ?? '') as String).trim(): r['id'] as int,
    };
    if (!mounted) return;
    setState(() {
      loOptions = [for (final t in texts) (id: byText[t] ?? -1, text: t)];
    });
  }

  Widget _detailsCard() {
    return AppCard(
      title: 'Question details',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label('Module'),
          DropdownButtonFormField<int>(
            // A question opened from a list may carry a module that is not in
            // this semester's list (or none at all). The dropdown asserts when
            // its value has no item, which left the editor blank, so the value
            // is only used when the list really has it.
            initialValue: modules.any((m) => m.id == moduleId) ? moduleId : null,
            decoration: const InputDecoration(hintText: 'Choose a module'),
            items: [for (final m in modules) DropdownMenuItem(value: m.id, child: Text(m.name, style: const TextStyle(fontSize: 13)))],
            onChanged: (v) async {
              moduleId = v;
              topicId = null;
              loId = null;
              topics = v == null ? [] : await Dao.topics(v);
              await _loadObjectives();
              setState(() {});
            },
          ),
          const SizedBox(height: 14),
          _label('Topic'),
          DropdownButtonFormField<int>(
            initialValue: topics.any((t) => t.id == topicId) ? topicId : null,
            decoration: const InputDecoration(hintText: 'Choose a topic'),
            items: [for (final t in topics) DropdownMenuItem(value: t.id, child: Text(t.name, style: const TextStyle(fontSize: 13)))],
            onChanged: (v) => setState(() => topicId = v),
          ),
          const SizedBox(height: 14),
          _label('Learning objective (optional)'),
          if (loOptions.isEmpty)
            Text(
              moduleId == null
                  ? 'Choose a module first; its objectives come from the course specification.'
                  : 'This module has no objectives written yet. Add them in the course specification, or leave this empty.',
              style: TextStyle(fontSize: 11.5, color: T.muted, height: 1.4),
            )
          else
            DropdownButtonFormField<int>(
              initialValue: loOptions.any((o) => o.id == loId) ? loId : null,
              isExpanded: true,
              decoration: const InputDecoration(hintText: 'No objective'),
              items: [
                const DropdownMenuItem<int>(value: null, child: Text('No objective', style: TextStyle(fontSize: 13))),
                for (final o in loOptions)
                  DropdownMenuItem<int>(
                    value: o.id,
                    child: Text(o.text, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                  ),
              ],
              onChanged: (v) async {
                if (v == null) {
                  setState(() => loId = null);
                  return;
                }
                if (v > 0) {
                  setState(() => loId = v);
                  return;
                }
                // The objective is written in the specification but has no row
                // yet: create it so the question can link to it.
                final text = loOptions.firstWhere((o) => o.id == v, orElse: () => (id: -1, text: '')).text;
                if (text.isEmpty) return;
                final newId = await Dao.saveLearningObjective(termId: AppState.I.currentTermId, moduleId: moduleId, text: text);
                if (!mounted) return;
                setState(() {
                  loOptions = [for (final o in loOptions) o.id == v ? (id: newId, text: o.text) : o];
                  loId = newId;
                });
              },
            ),
          const SizedBox(height: 14),
          _label('Difficulty'),
          Wrap(
            spacing: 6,
            children: [
              for (final d in ['easy', 'medium', 'hard'])
                ChoiceChip(
                  label: Text(d[0].toUpperCase() + d.substring(1)),
                  selected: difficulty == d,
                  onSelected: (_) => setState(() => difficulty = d),
                  selectedColor: T.indigoSoft,
                  backgroundColor: const Color(0xFFF7F8FC),
                  labelStyle: TextStyle(fontSize: 11.5, color: difficulty == d ? T.indigo : T.inkSoft, fontWeight: FontWeight.w600),
                  side: BorderSide(color: difficulty == d ? const Color(0xFFC7CBF8) : T.border),
                  showCheckmark: false,
                ),
            ],
          ),
          const SizedBox(height: 14),
          _label('Bloom level'),
          DropdownButtonFormField<String>(
            initialValue: bloom,
            items: [
              for (final b in ['Remember', 'Understand', 'Apply', 'Analyze', 'Evaluate', 'Create'])
                DropdownMenuItem(value: b, child: Text(b, style: const TextStyle(fontSize: 13))),
            ],
            onChanged: (v) => setState(() => bloom = v ?? bloom),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label('Marks'),
                    TextField(controller: _marks, keyboardType: TextInputType.number),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label('Minutes'),
                    TextField(
                        controller: _minutes,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(hintText: 'e.g. 2')),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label('Code (optional)'),
                    TextField(controller: _code, decoration: const InputDecoration(hintText: 'Q-ANC-001')),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: T.muted)),
      );
}

/// Trims tags, drops blanks and repeats, keeps one comma-separated string.
String? _normaliseTags(String raw) {
  final seen = <String>{};
  final out = <String>[];
  for (final part in raw.split(',')) {
    final t = part.trim();
    if (t.isEmpty) continue;
    if (seen.add(t.toLowerCase())) out.add(t);
  }
  return out.isEmpty ? null : out.join(', ');
}
