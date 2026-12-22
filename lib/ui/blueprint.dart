import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../pdf.dart';
import '../theme.dart';
import '../xlsx.dart';
import 'save_file.dart';
import 'widgets.dart';

/// Exam blueprint (table of specifications): how the questions of one exam are
/// spread over modules, topics, question types and difficulty, with counts,
/// marks and percentages, and an Excel export of the same tables.
class BlueprintPage extends StatefulWidget {
  final int examId;
  const BlueprintPage({super.key, required this.examId});

  @override
  State<BlueprintPage> createState() => _BlueprintPageState();
}

class _Dist {
  final String label;
  int count = 0;
  double marks = 0;
  _Dist(this.label);
}

class _BlueprintPageState extends State<BlueprintPage> {
  bool loading = true;
  ExamRow? exam;
  List<Question> questions = [];
  String message = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final e = await Dao.exam(widget.examId);
    final qs = await Dao.examQuestions(widget.examId);
    if (mounted) {
      setState(() {
        exam = e;
        questions = qs;
        loading = false;
      });
    }
  }

  Map<String, _Dist> _group(String Function(Question) key) {
    final map = <String, _Dist>{};
    for (final q in questions) {
      final k = key(q);
      final d = map.putIfAbsent(k, () => _Dist(k));
      d.count++;
      d.marks += q.marks;
    }
    final list = map.values.toList()..sort((a, b) => b.count.compareTo(a.count));
    return {for (final d in list) d.label: d};
  }

  Map<String, _Dist> get byModule =>
      _group((q) => q.moduleName?.isNotEmpty == true ? q.moduleName! : 'No module');
  Map<String, _Dist> get byTopic =>
      _group((q) => q.topicName?.isNotEmpty == true ? q.topicName! : 'No topic');
  Map<String, _Dist> get byType => _group((q) => q.typeLabel);
  Map<String, _Dist> get byDifficulty {
    String cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
    return _group((q) => cap(q.difficulty));
  }

  double get totalMarks => questions.fold(0.0, (s, q) => s + q.marks);

  Future<void> _export() async {
    final rows = <List<Object?>>[
      ['Exam', exam?.title ?? ''],
      ['Code', exam?.code ?? ''],
      ['Questions', questions.length],
      ['Total marks', totalMarks],
      ['Duration (min)', exam?.durationMin ?? 0],
      [],
    ];
    void section(String title, Map<String, _Dist> data) {
      rows.add([title]);
      rows.add(['Name', 'Questions', '% of questions', 'Marks', '% of marks']);
      for (final d in data.values) {
        rows.add([
          d.label,
          d.count,
          questions.isEmpty ? 0 : (d.count * 100 / questions.length).round(),
          d.marks,
          totalMarks == 0 ? 0 : (d.marks * 100 / totalMarks).round(),
        ]);
      }
      rows.add([]);
    }

    section('By module', byModule);
    section('By topic', byTopic);
    section('By question type', byType);
    section('By difficulty', byDifficulty);

    final bytes = buildXlsx([XlsxSheet('Blueprint', rows)]);
    final name = 'MedQ blueprint ${exam?.code ?? exam?.title ?? widget.examId}.xlsx';
    final saved = await saveBytes(name, bytes);
    if (mounted) setState(() => message = 'Blueprint saved to $saved');
  }

  Future<void> _exportPdf() async {
    final doc = PdfDoc(title: 'MedQ blueprint');
    doc.heading(exam?.title ?? 'Exam', size: 16);
    doc.text('${exam?.code ?? ''} - ${questions.length} questions - '
        '${totalMarks.toStringAsFixed(0)} marks - ${exam?.durationMin ?? 0} min');
    doc.space(10);
    void section(String title, Map<String, _Dist> data) {
      doc.heading(title, size: 12);
      for (final d in data.values) {
        final pct = questions.isEmpty ? 0 : (d.count * 100 / questions.length).round();
        final mpct = totalMarks == 0 ? 0 : (d.marks * 100 / totalMarks).round();
        doc.entry(d.label, '${d.count} questions - ${d.marks.toStringAsFixed(0)} marks - $pct% of questions - $mpct% of marks');
      }
      doc.space(8);
    }

    section('By module', byModule);
    section('By topic', byTopic);
    section('By question type', byType);
    section('By difficulty', byDifficulty);
    final saved = await saveBytes('MedQ blueprint ${exam?.code ?? widget.examId}.pdf', await doc.build());
    if (mounted) setState(() => message = 'Blueprint saved to $saved');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: T.canvas,
      appBar: AppBar(
        backgroundColor: T.canvas,
        foregroundColor: T.ink,
        elevation: 0,
        title: const Text('Exam blueprint', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        actions: [
          TextButton.icon(
            onPressed: loading ? null : _exportPdf,
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
            label: const Text('Export PDF'),
          ),
          TextButton.icon(
            onPressed: loading ? null : _export,
            icon: const Icon(Icons.grid_on_outlined, size: 16),
            label: const Text('Export Excel'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              children: [
                AppCard(
                  title: exam?.title ?? 'Exam',
                  subtitle:
                      '${exam?.code ?? ''} · ${questions.length} questions · ${totalMarks.toStringAsFixed(0)} marks · ${exam?.durationMin ?? 0} min',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (message.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(message, style: const TextStyle(fontSize: 11.5, color: T.green)),
                        ),
                      const Text('Table of specifications for this exam.',
                          style: TextStyle(fontSize: 12.5, color: T.muted)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _section('By module', byModule),
                const SizedBox(height: 12),
                _section('By topic', byTopic),
                const SizedBox(height: 12),
                _section('By question type', byType),
                const SizedBox(height: 12),
                _section('By difficulty', byDifficulty),
              ],
            ),
    );
  }

  Widget _section(String title, Map<String, _Dist> data) {
    return AppCard(
      title: title,
      subtitle: '${data.length} rows',
      child: Column(
        children: [
          for (final d in data.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(d.label,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: T.inkSoft)),
                      ),
                      Text('${d.count} q · ${d.marks.toStringAsFixed(0)} m',
                          style: const TextStyle(fontSize: 11.5, color: T.muted)),
                      const SizedBox(width: 8),
                      Text('${questions.isEmpty ? 0 : (d.count * 100 / questions.length).round()}%',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: T.indigoDeep)),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: questions.isEmpty ? 0 : d.count / questions.length,
                      minHeight: 6,
                      backgroundColor: const Color(0xFFF1EADE),
                      valueColor: const AlwaysStoppedAnimation(T.indigo),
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
