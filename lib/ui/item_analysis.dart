import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../answer_sheet.dart';
import '../db/dao.dart';
import '../models.dart';
import '../theme.dart';
import '../xlsx.dart';
import 'save_file.dart';
import 'widgets.dart';

/// Marks a group from a spreadsheet of student answers and shows what each
/// question did: how many got it right, and whether it separated the strong
/// students from the weak ones.
class ItemAnalysisPage extends StatefulWidget {
  final int examId;
  final int? formId;
  const ItemAnalysisPage({super.key, required this.examId, this.formId});

  @override
  State<ItemAnalysisPage> createState() => _ItemAnalysisPageState();
}

class _ItemAnalysisPageState extends State<ItemAnalysisPage> {
  bool loading = true;
  bool busy = false;
  String? message;
  String? fileName;
  List<Question> questions = const [];
  MarkingResult? result;
  List<StudentAnswers> rows = const [];
  Map<int, String> keysText = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await Dao.examQuestions(widget.examId, formId: widget.formId);
    if (mounted) {
      setState(() {
        questions = list;
        loading = false;
      });
    }
  }

  Map<int, Set<String>> get _keys {
    final out = <int, Set<String>>{};
    for (var i = 0; i < questions.length; i++) {
      out[i + 1] = questions[i].options.where((o) => o.isCorrect).map((o) => o.label.toUpperCase()).toSet();
    }
    return out;
  }

  Future<void> _pick() async {
    final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['xlsx']);
    final file = picked.firstOrNull;
    if (file == null) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final bytes = await file.xFile.readAsBytes();
      final rows0 = parseAnswerSheet(bytes);
      if (rows0.isEmpty) {
        setState(() {
          busy = false;
          message = 'No students found. The first row should name the columns: a name column, then one column per question number.';
        });
        return;
      }
      final marked = markGroup(
        rows: rows0,
        keys: _keys,
        marks: {for (var i = 0; i < questions.length; i++) i + 1: questions[i].marks},
        texts: {for (var i = 0; i < questions.length; i++) i + 1: questions[i].text},
      );
      if (!mounted) return;
      setState(() {
        result = marked;
        rows = rows0;
        fileName = file.name;
        busy = false;
        message = '${marked.students.length} students marked.';
        keysText = {
          for (final item in marked.items) item.number: item.key.isEmpty ? '-' : item.key.join(', '),
        };
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        message = 'Could not read that file: $e';
      });
    }
  }

  Future<void> _saveResults() async {
    final r = result;
    if (r == null) return;
    setState(() => busy = true);
    try {
      final saved = await Dao.saveGroupAttempts(widget.examId, questions, rows, _keys);
      if (!mounted) return;
      setState(() {
        busy = false;
        message = 'Saved $saved students to the results, so they show in the dashboard too.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        message = 'Could not save the results: $e';
      });
    }
  }

  Future<void> _export() async {
    final r = result;
    if (r == null) return;
    final students = <List<Object?>>[
      ['Student', 'ID', 'Score', 'Total', 'Percent', 'Correct', 'Answered'],
      for (final s in r.students)
        [s.name, s.studentId ?? '', s.score, s.total, (s.percent * 100).toStringAsFixed(1), s.correct, s.answered],
    ];
    final items = <List<Object?>>[
      ['Question', 'Text', 'Key', 'Answered', 'Correct', 'Facility %', 'Discrimination', 'Verdict'],
      for (final i in r.items)
        [
          i.number,
          i.text,
          i.key.join(', '),
          i.answered,
          i.correct,
          (i.facility * 100).toStringAsFixed(1),
          i.discrimination.toStringAsFixed(2),
          i.verdict,
        ],
    ];
    final bytes = buildXlsx([
      XlsxSheet('Students', students),
      XlsxSheet('Item analysis', items),
    ]);
    final where = await saveBytes('MedQ marking ${fileName ?? widget.examId}.xlsx', bytes);
    if (mounted) setState(() => message = 'Marks saved to $where');
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: 'Students and questions',
            subtitle: 'Mark a group from their answers, then look at each question',
            actions: [
              TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Back to the paper')),
            ],
          ),
          AppCard(
            title: 'Answers file',
            subtitle: fileName ?? 'An Excel sheet: name, then one column per question number',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'The sheet needs a name column and one column per question, headed 1, 2, 3 ... or Q1, Q2 ... '
                  'Each cell holds the letters the student chose: A, or A,C for a multiple-response question.',
                  style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.55),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: busy ? null : _pick,
                      icon: const Icon(Icons.upload_file, size: 17),
                      label: const Text('Choose the answers file'),
                    ),
                    if (result != null)
                      OutlinedButton.icon(
                        onPressed: busy ? null : _saveResults,
                        icon: const Icon(Icons.save_outlined, size: 17),
                        label: const Text('Save to results'),
                      ),
                    if (result != null)
                      OutlinedButton.icon(
                        onPressed: _export,
                        icon: const Icon(Icons.grid_on_outlined, size: 17),
                        label: const Text('Export the marks'),
                      ),
                  ],
                ),
                if (message != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(color: T.greenSoft, borderRadius: BorderRadius.circular(10)),
                      child: Text(message!, style: const TextStyle(fontSize: 12, color: T.green)),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (loading)
            const Padding(padding: EdgeInsets.symmetric(vertical: 40), child: Center(child: CircularProgressIndicator()))
          else if (result == null)
            const AppCard(
              title: 'Nothing marked yet',
              child: Text('Choose the answers file and the marks appear here, question by question.',
                  style: TextStyle(fontSize: 13, color: T.muted, height: 1.5)),
            )
          else ...[
            _summary(result!),
            const SizedBox(height: 14),
            _students(result!),
            const SizedBox(height: 14),
            _items(result!),
          ],
        ],
      ),
    );
  }

  Widget _summary(MarkingResult r) {
    final average = (r.average * 100).toStringAsFixed(1);
    final pass = r.students.isEmpty ? 0 : ((r.passed / r.students.length) * 100).round();
    final weakest = [...r.items]..sort((a, b) => a.facility.compareTo(b.facility));
    final hardest = weakest.isEmpty ? null : weakest.first;
    return AppCard(
      title: 'The group',
      child: LayoutBuilder(builder: (context, c) {
        final tiles = [
          ('Students', '${r.students.length}'),
          ('Average', '$average%'),
          ('Passed', '$pass%'),
          ('Hardest question', hardest == null ? '-' : 'Q${hardest.number} · ${(hardest.facility * 100).round()}%'),
        ];
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final t in tiles)
              Container(
                width: c.maxWidth >= 640 ? (c.maxWidth - 30) / 4 : (c.maxWidth - 10) / 2,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0xFFFBF7F0), borderRadius: BorderRadius.circular(12)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.$1, style: const TextStyle(fontSize: 11, color: T.muted)),
                    const SizedBox(height: 4),
                    Text(t.$2, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: T.ink)),
                  ],
                ),
              ),
          ],
        );
      }),
    );
  }

  Widget _students(MarkingResult r) {
    final sorted = [...r.students]..sort((a, b) => b.percent.compareTo(a.percent));
    return AppCard(
      title: 'Marks',
      subtitle: '${r.students.length} students, highest first',
      child: Column(
        children: [
          for (final s in sorted.take(40))
            Container(
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: T.borderSoft))),
              child: Row(
                children: [
                  Expanded(
                    child: Text(s.name, style: const TextStyle(fontSize: 12.8, color: T.ink)),
                  ),
                  Text('${s.score.toStringAsFixed(s.score % 1 == 0 ? 0 : 1)} / ${s.total.toStringAsFixed(0)}',
                      style: const TextStyle(fontSize: 12, color: T.inkSoft)),
                  const SizedBox(width: 10),
                  Container(
                    width: 54,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    decoration: BoxDecoration(
                      color: s.percent >= 0.5 ? T.greenSoft : T.redSoft,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text('${(s.percent * 100).round()}%',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: s.percent >= 0.5 ? T.green : T.red)),
                  ),
                ],
              ),
            ),
          if (r.students.length > 40)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Showing the first 40; the export has all ${r.students.length}.',
                  style: const TextStyle(fontSize: 11.5, color: T.muted)),
            ),
        ],
      ),
    );
  }

  Widget _items(MarkingResult r) {
    return AppCard(
      title: 'Question by question',
      subtitle: 'Facility is the share who got it right; discrimination compares the top third with the bottom third',
      child: Column(
        children: [
          for (final item in r.items)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: T.borderSoft))),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 30,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        decoration: BoxDecoration(color: const Color(0xFFF3E7D3), borderRadius: BorderRadius.circular(7)),
                        child: Text('${item.number}',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: T.indigo)),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          item.text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, color: T.ink, height: 1.4),
                        ),
                      ),
                      Text('${(item.facility * 100).round()}%',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: T.inkSoft)),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text('Key: ${item.key.isEmpty ? '-' : item.key.join(', ')}',
                          style: const TextStyle(fontSize: 11, color: T.muted)),
                      Text('correct ${item.correct} of ${item.answered}',
                          style: const TextStyle(fontSize: 11, color: T.muted)),
                      Text('discrimination ${item.discrimination.toStringAsFixed(2)}',
                          style: TextStyle(
                              fontSize: 11,
                              color: item.discrimination < 0.1 ? T.red : T.muted)),
                      Text(item.verdict,
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: item.verdict == 'Good' ? T.green : T.amber)),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
