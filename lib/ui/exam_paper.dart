import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../docx.dart';
import '../google_form.dart';
import '../models.dart';
import '../state.dart';
import '../pdf.dart';
import '../theme.dart';
import '../xlsx.dart';
import '../slides_export.dart';
import 'exam_run_page.dart';
import 'item_analysis.dart';
import 'save_file.dart';
import 'medq_dialog.dart';
import 'widgets.dart';
import 'export_actions.dart';

/// The paper header is editable and kept in the settings table, so every exam
/// prints with the user's own university, faculty, department and doctors.
const _defaultUniversity = 'Mansoura University';
const _defaultFaculty = 'Faculty of Medicine';
const _defaultDepartment = 'Department of Obstetrics and Gynaecology';
const _keyUniversity = 'paper_university';
const _keyFaculty = 'paper_faculty';
const _keyDepartment = 'paper_department';
const _keyDoctors = 'paper_doctors';

/// The printable paper: an A4 page with the university header, the questions
/// in order, and the answer key, plus Word and Excel export.
class ExamPaperPage extends StatefulWidget {
  const ExamPaperPage({super.key, required this.examId});

  final int examId;

  @override
  State<ExamPaperPage> createState() => _ExamPaperPageState();
}

class _ExamPaperPageState extends State<ExamPaperPage> {
  ExamRow? exam;
  List<Question> questions = [];
  List<Map<String, Object?>> forms = [];
  int? formId;
  String university = _defaultUniversity;
  String faculty = _defaultFaculty;
  String department = _defaultDepartment;
  String doctors = '';
  String termYear = '';
  String termCode = '';
  bool loading = true;
  String? message;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _loadHeader() async {
    // The active term's own header wins; settings hold the defaults a new term
    // starts from.
    final termId = AppState.I.currentTermId;
    final th = termId == null ? const <String, String>{} : await Dao.termHeader(termId);
    final u = await Dao.setting(_keyUniversity);
    final f = await Dao.setting(_keyFaculty);
    final d = await Dao.setting(_keyDepartment);
    final doc = await Dao.setting(_keyDoctors);
    if (!mounted) return;
    setState(() {
      university = (th['university'] ?? '').trim().isNotEmpty
          ? th['university']!
          : ((u ?? '').trim().isEmpty ? _defaultUniversity : u!);
      faculty = (th['faculty'] ?? '').trim().isNotEmpty
          ? th['faculty']!
          : ((f ?? '').trim().isEmpty ? _defaultFaculty : f!);
      department = (th['department'] ?? '').trim().isNotEmpty
          ? th['department']!
          : ((d ?? '').trim().isEmpty ? _defaultDepartment : d!);
      doctors = doc ?? '';
      termYear = th['year'] ?? '';
      termCode = th['code'] ?? '';
    });
  }

  Future<void> _editHeader() async {
    final u = TextEditingController(text: university);
    final f = TextEditingController(text: faculty);
    final d = TextEditingController(text: department);
    final docs = TextEditingController(text: doctors);
    final yr = TextEditingController(text: termYear);
    final cd = TextEditingController(text: termCode);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqDialog(
        title: 'Paper header',
        subtitle: 'What prints at the top of every paper in this semester.',
        saveLabel: 'Save',
        onCancel: () => Navigator.pop(ctx, false),
        onSave: () => Navigator.pop(ctx, true),
        child: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () {
                      u.text = _defaultUniversity;
                      f.text = _defaultFaculty;
                      d.text = _defaultDepartment;
                    },
                    child: const Text('Use the defaults', style: TextStyle(fontSize: 12)),
                  ),
                ),
                TextField(controller: u, decoration: const InputDecoration(labelText: 'University')),
                const SizedBox(height: 12),
                TextField(controller: f, decoration: const InputDecoration(labelText: 'Faculty')),
                const SizedBox(height: 12),
                TextField(controller: d, decoration: const InputDecoration(labelText: 'Department')),
                const SizedBox(height: 12),
                TextField(controller: yr, decoration: const InputDecoration(labelText: 'Year')),
                const SizedBox(height: 12),
                TextField(controller: cd, decoration: const InputDecoration(labelText: 'Semester code')),
                const SizedBox(height: 12),
                TextField(
                  controller: docs,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Doctors (printed at the end, one per line)',
                    hintText: 'Prof. Dr. ...\nDr. ...',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (ok != true) return;
    final termId = AppState.I.currentTermId;
    if (termId != null) {
      await Dao.setTermHeader(termId,
          university: u.text.trim(), faculty: f.text.trim(), department: d.text.trim(), year: yr.text.trim(), code: cd.text.trim());
    }
    await Dao.setSetting(_keyUniversity, u.text.trim());
    await Dao.setSetting(_keyFaculty, f.text.trim());
    await Dao.setSetting(_keyDepartment, d.text.trim());
    await Dao.setSetting(_keyDoctors, docs.text.trim());
    await _loadHeader();
  }

  Future<void> _load() async {
    await _loadHeader();
    final e = await Dao.exam(widget.examId);
    final f = await Dao.examForms(widget.examId);
    formId ??= f.isEmpty ? null : f.first['id'] as int;
    final q = await Dao.examQuestions(widget.examId, formId: formId);
    if (mounted) {
      setState(() {
        exam = e;
        forms = f;
        questions = _arranged(q);
        loading = false;
      });
    }
  }

  Map<String, Object?>? get _form {
    for (final f in forms) {
      if (f['id'] == formId) return f;
    }
    return forms.isEmpty ? null : forms.first;
  }

  String get _formName => '${_form?['name'] ?? (exam == null ? 'Form A' : 'Form ${exam!.form}')}';

  /// Shuffle the questions and the options when the form asks for it. The same
  /// form always produces the same paper, so the answer key always matches it.
  List<Question> _arranged(List<Question> input) {
    final shuffleQuestions = (_form?['shuffle_questions'] ?? 0) == 1;
    final shuffleOptions = (_form?['shuffle_options'] ?? 0) == 1;
    if (!shuffleQuestions && !shuffleOptions) return input;
    final seed = formId ?? 1;
    final list = [...input];
    if (shuffleQuestions) list.shuffle(Random(seed));
    if (!shuffleOptions) return list;
    return [
      for (final q in list)
        Question(
          id: q.id,
          moduleId: q.moduleId,
          topicId: q.topicId,
          type: q.type,
          code: q.code,
          text: q.text,
          textAr: q.textAr,
          explanation: q.explanation,
          difficulty: q.difficulty,
          bloom: q.bloom,
          marks: q.marks,
          usedCount: q.usedCount,
          status: q.status,
          moduleName: q.moduleName,
          moduleCode: q.moduleCode,
          topicName: q.topicName,
          options: _shuffledOptions(q, seed),
          subparts: q.subparts,
          caseText: q.caseText,
          modelAnswer: q.modelAnswer,
          rubric: q.rubric,
          tags: q.tags,
        ),
    ];
  }

  List<QOption> _shuffledOptions(Question q, int seed) {
    final list = [...q.options];
    list.shuffle(Random(seed + q.id));
    const letters = ['A', 'B', 'C', 'D', 'E', 'F', 'G'];
    return [
      for (var i = 0; i < list.length; i++)
        QOption(id: list[i].id, label: i < letters.length ? letters[i] : '${i + 1}', text: list[i].text, isCorrect: list[i].isCorrect),
    ];
  }

  double get totalMarks => questions.fold(0, (s, q) => s + q.marks);

  /// Splits the questions into pages that roughly fill an A4 sheet.
  List<List<Question>> _pages() {
    final pages = <List<Question>>[];
    var current = <Question>[];
    var used = 260.0; // header block
    for (final q in questions) {
      final lines = (q.text.length / 78).ceil().clamp(1, 8);
      final h = 26.0 + lines * 20 + q.options.length * 22 + q.subparts.length * 26;
      if (used + h > 980 && current.isNotEmpty) {
        pages.add(current);
        current = [];
        used = 90;
      }
      current.add(q);
      used += h;
    }
    if (current.isNotEmpty) pages.add(current);
    return pages;
  }

  Future<void> _exportPdf() async {
    final doc = PdfDoc(title: exam?.title ?? 'Exam paper');
    doc.text(university, size: 11);
    doc.text(faculty, size: 11);
    doc.text(department, size: 10);
    final termLine = [if (termYear.trim().isNotEmpty) 'Year $termYear', if (termCode.trim().isNotEmpty) 'Semester $termCode'].join('  ·  ');
    if (termLine.isNotEmpty) doc.text(termLine, size: 10);
    doc.space(6);
    doc.heading(exam?.title ?? 'Exam', size: 16);
    doc.text('Subject: ${exam?.title ?? 'Exam'}');
    doc.text('Code: ${exam?.code ?? '-'}   ·   Questions: ${questions.length}   ·   '
        'Time: ${exam?.durationMin ?? 0} minutes   ·   '
        'Total: ${questions.fold<double>(0, (s, q) => s + q.marks).toStringAsFixed(0)} marks');
    doc.space(10);
    for (var i = 0; i < questions.length; i++) {
      final q = questions[i];
      final suggested = q.suggestedMin > 0 ? ' · ${q.suggestedMin.toStringAsFixed(0)} min' : '';
      doc.entry('Q${i + 1}  (${q.marks.toStringAsFixed(0)} mark${q.marks == 1 ? '' : 's'}$suggested)',
          q.typeLabel);
      doc.text(q.text, size: 11);
      if ((q.caseText ?? '').trim().isNotEmpty) doc.text(q.caseText!, size: 10);
      for (final o in q.options) {
        doc.text('   ${o.label}. ${o.text}', size: 10);
      }
      doc.space(6);
    }
    if (doctors.trim().isNotEmpty) {
      doc.space(14);
      doc.text('Examiners and reviewers', size: 10);
      for (final line in doctors.split('\n')) {
        if (line.trim().isNotEmpty) doc.text(line.trim(), size: 10);
      }
    }
    final saved = await saveBytes('MedQ paper ${exam?.code ?? widget.examId}.pdf', await doc.build());
    if (mounted) setState(() => message = 'Paper saved to $saved');
  }

  Future<void> _exportPdfAnswers() async {
    final doc = PdfDoc(title: '${exam?.title ?? 'Exam'} - answers');
    doc.text(university, size: 11);
    doc.text(faculty, size: 11);
    doc.space(4);
    doc.heading('${exam?.title ?? 'Exam'} - answer key', size: 15);
    doc.text('${exam?.code ?? ''} - ${questions.length} questions');
    doc.space(8);
    final rows = <List<String>>[];
    for (var i = 0; i < questions.length; i++) {
      final q = questions[i];
      final correct = q.options.where((o) => o.isCorrect).map((o) => '${o.label}. ${o.text}').join('  |  ');
      rows.add([
        'Q${i + 1}',
        correct.isEmpty ? (q.modelAnswer ?? 'See model answer') : correct,
        q.hasExplanation ? q.explanation! : '',
      ]);
    }
    doc.table(['#', 'Correct answer', 'Why'], rows, flex: const [1, 5, 6]);
    final saved = await saveBytes('MedQ answers ${exam?.code ?? widget.examId}.pdf', await doc.build());
    if (mounted) setState(() => message = 'Answers saved to $saved');
  }

  Future<void> _exportWord() async {
    final e = exam;
    if (e == null) return;
    final blocks = <DocBlock>[
      DocBlock(university, bold: true, size: 28, align: DocAlign.center, spaceAfter: 20),
      DocBlock(faculty, bold: true, size: 26, align: DocAlign.center, spaceAfter: 20),
      DocBlock(department, size: 22, align: DocAlign.center, spaceAfter: 40),
      if (termYear.trim().isNotEmpty || termCode.trim().isNotEmpty)
        DocBlock(
          [if (termYear.trim().isNotEmpty) 'Year $termYear', if (termCode.trim().isNotEmpty) 'Semester $termCode'].join('   ·   '),
          size: 20,
          align: DocAlign.center,
          spaceAfter: 120,
        ),
      DocBlock(e.title, bold: true, size: 28, align: DocAlign.center, spaceAfter: 60),
      DocBlock(
        'Subject: ${e.title}   ·   Code: ${e.code ?? '-'}   ·   Form ${e.form}',
        size: 20,
        align: DocAlign.center,
        spaceAfter: 60,
      ),
      DocBlock(
        'Time: ${e.durationMin} minutes   ·   Total: ${totalMarks.toStringAsFixed(0)} marks',
        size: 20,
        align: DocAlign.center,
        spaceAfter: 200,
      ),
      const DocBlock('Student name: ____________________________     ID: ____________', size: 20, spaceAfter: 200),
      const DocBlock('Answer all questions. Choose one answer unless the question says otherwise.', italic: true, size: 20, spaceAfter: 240),
    ];
    var n = 0;
    for (final q in questions) {
      n++;
      blocks.add(DocBlock('$n. ${q.text}  (${q.marks.toStringAsFixed(0)})', bold: true, size: 22, spaceAfter: 40));
      if (q.caseText != null && q.caseText!.isNotEmpty) {
        blocks.add(DocBlock(q.caseText!, italic: true, size: 20, spaceAfter: 40));
      }
      for (final o in q.options) {
        blocks.add(DocBlock('${o.label}. ${o.text}', size: 21, spaceAfter: 20));
      }
      for (var i = 0; i < q.subparts.length; i++) {
        blocks.add(DocBlock('${i + 1}) ${q.subparts[i].prompt}  (${q.subparts[i].marks.toStringAsFixed(0)})', size: 21, spaceAfter: 20));
      }
      if (q.options.isEmpty) {
        blocks.add(const DocBlock('Answer: ______________________________________________', size: 20, spaceAfter: 120));
      }
      blocks.add(const DocBlock('', size: 12, spaceAfter: 60));
    }
    blocks.add(const DocBlock('Answer key', bold: true, size: 26, align: DocAlign.center, spaceAfter: 120, pageBreakBefore: true));
    n = 0;
    for (final q in questions) {
      n++;
      final correct = q.options.where((o) => o.isCorrect).map((o) => o.label).join(', ');
      blocks.add(DocBlock(
        '$n. ${correct.isEmpty ? (q.type == 'essay' || q.type == 'case' ? 'Model answer in the rubric' : '-') : correct}',
        size: 21,
        spaceAfter: 30,
      ));
    }
    final bytes = buildDocx(blocks);
    final where = await saveBytes('${_fileBase(e)}.docx', bytes);
    if (mounted) setState(() => message = 'Word file saved to $where');
  }

  /// A Google Form version of this paper: a script the teacher pastes into a
  /// Sheet's script editor, which builds the quiz in their own account.
  Future<void> _exportGoogleForm() async {
    final e = exam;
    if (e == null) return;
    final script = buildFormScript(
      title: '${e.title} · $_formName',
      description: [
        if (university.trim().isNotEmpty) university.trim(),
        if (faculty.trim().isNotEmpty) faculty.trim(),
        if (department.trim().isNotEmpty) department.trim(),
        '${questions.length} questions · ${totalMarks.toStringAsFixed(0)} marks · ${e.durationMin} minutes',
      ].join('\n'),
      questions: questions,
    );
    final where = await saveBytes('${_fileBase(e)} google form.gs', Uint8List.fromList(utf8.encode(script)));
    if (!mounted) return;
    setState(() => message = 'Form script saved to $where');
    await showDialog<void>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: const Text('Make the Google Form', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: const SingleChildScrollView(
          child: Text(
            '1. Open sheets.new in your Google account.\n'
            '2. Extensions > Apps Script. Delete what is there and paste the file MedQ just saved.\n'
            '3. Press Run and allow the permission it asks for once.\n'
            '4. The form is created as a quiz with the answers and marks already in it, and its links are written in the sheet.\n\n'
            'Nothing is installed and no developer account is needed.',
            style: TextStyle(fontSize: 13, height: 1.6),
          ),
        ),
        actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Got it'))],
      ),
    );
  }

  /// The paper as a teaching deck: a question slide, then its answer slide.
  Future<void> _exportSlides() async {
    final e = exam;
    if (e == null) return;
    final header = <String>[
      '${e.title} · $_formName',
      if (university.trim().isNotEmpty) university.trim(),
      if (faculty.trim().isNotEmpty) faculty.trim(),
      if (department.trim().isNotEmpty) department.trim(),
      if (termYear.trim().isNotEmpty || termCode.trim().isNotEmpty)
        [if (termYear.trim().isNotEmpty) 'Year $termYear', if (termCode.trim().isNotEmpty) 'Semester $termCode'].join(' · '),
      '${questions.length} questions · ${totalMarks.toStringAsFixed(0)} marks',
    ];
    final where = await exportQuestionsToSlides(questions, fileName: '${_fileBase(e)} slides.pptx', header: header);
    if (mounted) setState(() => message = 'Slides saved to $where');
  }

  Future<void> _exportExcel() async {
    final e = exam;
    if (e == null) return;
    final paper = <List<Object?>>[
      ['No', 'Question', 'Type', 'Marks', 'A', 'B', 'C', 'D', 'E'],
    ];
    final key = <List<Object?>>[
      ['No', 'Correct answer', 'Explanation'],
    ];
    var n = 0;
    for (final q in questions) {
      n++;
      final opts = List<String>.filled(5, '');
      for (var i = 0; i < q.options.length && i < 5; i++) {
        opts[i] = q.options[i].text;
      }
      paper.add([n, q.text, q.type, q.marks, ...opts]);
      final correct = q.options.where((o) => o.isCorrect).map((o) => o.label).join(', ');
      key.add([n, correct, q.explanation ?? '']);
    }
    final bytes = buildXlsx([
      XlsxSheet('Paper', paper),
      XlsxSheet('Answer key', key),
    ]);
    final where = await saveBytes('${_fileBase(e)}.xlsx', bytes);
    if (mounted) setState(() => message = 'Excel file saved to $where');
  }

  String _fileBase(ExamRow e) {
    final clean = e.title.replaceAll(RegExp(r'[^A-Za-z0-9 ]'), '').trim().replaceAll(' ', '-');
    return clean.isEmpty ? 'MedQ-exam' : 'MedQ-$clean-Form${e.form}';
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    final e = exam;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (forms.length > 1)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final f in forms)
                    ChoiceChip(
                      label: Text('${f['name']}', style: const TextStyle(fontSize: 12)),
                      selected: formId == f['id'],
                      onSelected: (_) async {
                        formId = f['id'] as int;
                        await _load();
                      },
                    ),
                ],
              ),
            ),
          PageHeader(
            title: 'Paper',
            subtitle: e == null ? '' : '${e.title} · $_formName · ${questions.length} questions',
            actions: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  TextButton(onPressed: () => AppState.I.closePaper(), child: const Text('Back')),
                  OutlinedButton.icon(
                    onPressed: _editHeader,
                    icon: const Icon(Icons.edit_note, size: 17),
                    label: const Text('Edit header'),
                  ),
                  FilledButton.icon(
                    onPressed: questions.isEmpty
                        ? null
                        : () {
                            Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => ExamRunPage(examId: widget.examId, formId: formId),
                            ));
                          },
                    icon: const Icon(Icons.play_arrow_rounded, size: 17),
                    label: const Text('Take the exam'),
                  ),
                  PdfAction(items: [
                    (label: 'PDF paper', onSelected: _exportPdf),
                    (label: 'PDF answers', onSelected: _exportPdfAnswers),
                  ]),
                  IconButton(
                    tooltip: 'Word',
                    onPressed: _exportWord,
                    icon: const Icon(Icons.description_outlined, size: 19),
                    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => ItemAnalysisPage(examId: widget.examId, formId: formId),
                      ));
                    },
                    icon: const Icon(Icons.grading_outlined, size: 17),
                    label: const Text('Mark students'),
                  ),
                  PptAction(onPressed: _exportSlides),
                  IconButton(
                    tooltip: 'Google Form',
                    onPressed: _exportGoogleForm,
                    icon: const Icon(Icons.quiz_outlined, size: 19),
                    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                  ),
                  ExcelActions(onExport: _exportExcel),
                ],
              ),
            ],
          ),
          if (message != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(color: T.greenSoft, borderRadius: BorderRadius.circular(10)),
                child: Text(message!, style: TextStyle(fontSize: 12, color: T.green)),
              ),
            ),
          if (e != null)
            Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topCenter,
                child: SizedBox(
                width: 794,
                child: Column(
                  children: [
                    for (var p = 0; p < _pages().length; p++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 18),
                        child: _sheet(e, _pages()[p], p + 1, _pages().length),
                      ),
                  ],
                ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sheet(ExamRow e, List<Question> page, int pageNo, int pageCount) {
    var number = 0;
    for (var i = 0; i < _pages().length && i < pageNo - 1; i++) {
      number += _pages()[i].length;
    }
    return Container(
      width: 794,
      constraints: const BoxConstraints(minHeight: 1123),
      padding: const EdgeInsets.fromLTRB(64, 56, 64, 56),
      decoration: BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 14)]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (pageNo == 1) ...[
            Text(university, textAlign: TextAlign.center, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: T.ink)),
            Text(faculty, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: T.ink)),
            Text(department, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: T.muted)),
            if (termYear.trim().isNotEmpty || termCode.trim().isNotEmpty)
              Text(
                [if (termYear.trim().isNotEmpty) 'Year $termYear', if (termCode.trim().isNotEmpty) 'Semester $termCode'].join('  ·  '),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: T.muted),
              ),
            const SizedBox(height: 18),
            Text(e.title, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: T.ink)),
            const SizedBox(height: 4),
            Text(
              '${e.code ?? ''}   ·   Form ${e.form}   ·   ${e.durationMin} minutes   ·   ${totalMarks.toStringAsFixed(0)} marks',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: T.muted),
            ),
            const SizedBox(height: 16),
            Text('Student name: ______________________________     ID: ______________',
                style: TextStyle(fontSize: 11, color: T.inkSoft)),
            const SizedBox(height: 6),
            Text('Answer all questions.', style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: T.muted)),
            const Divider(height: 28),
          ],
          for (final q in page) ...[
            Builder(builder: (context) {
              number++;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$number. ${q.text}  (${q.marks.toStringAsFixed(0)})',
                      style: TextStyle(fontSize: 11.5, height: 1.5, fontWeight: FontWeight.w600, color: T.ink),
                    ),
                    if (q.caseText != null && q.caseText!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(q.caseText!, style: TextStyle(fontSize: 11, height: 1.5, fontStyle: FontStyle.italic, color: T.inkSoft)),
                      ),
                    if (q.image != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.memory(q.image!, fit: BoxFit.contain, height: 170),
                        ),
                      ),
                    for (final o in q.options) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 3, left: 10),
                        child: Text('${o.label}. ${o.text}', style: TextStyle(fontSize: 11, height: 1.45, color: T.inkSoft)),
                      ),
                      if (o.image != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 3, left: 26),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: Image.memory(o.image!, fit: BoxFit.contain, height: 90),
                          ),
                        ),
                    ],
                    for (var i = 0; i < q.subparts.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(top: 3, left: 10),
                        child: Text('${i + 1}) ${q.subparts[i].prompt}  (${q.subparts[i].marks.toStringAsFixed(0)})',
                            style: TextStyle(fontSize: 11, height: 1.45, color: T.inkSoft)),
                      ),
                    if (q.options.isEmpty)
                      Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text('Answer: ______________________________________________________',
                            style: TextStyle(fontSize: 11, color: T.faint)),
                      ),
                  ],
                ),
              );
            }),
          ],
          const Spacer(),
          Text('Page $pageNo of $pageCount', textAlign: TextAlign.center, style: TextStyle(fontSize: 10, color: T.faint)),
        ],
      ),
    );
  }
}
