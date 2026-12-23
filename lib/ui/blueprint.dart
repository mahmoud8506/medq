import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../pdf.dart';
import '../state.dart';
import '../theme.dart';
import '../xlsx.dart';
import 'save_file.dart';
import 'objectives.dart';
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

const _university = 'Mansoura University';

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
    final rows = <List<Object?>>[];
    final headerRows = <int>{};

    void section(String title, Map<String, _Dist> data) {
      if (data.isEmpty) return;
      rows.add([title]);
      headerRows.add(rows.length - 1);
      rows.add(['Item', 'Questions', 'Marks', '% of questions', '% of marks']);
      headerRows.add(rows.length - 1);
      for (final d in data.values) {
        rows.add([
          d.label,
          d.count,
          d.marks,
          questions.isEmpty ? 0 : (d.count * 100 / questions.length).round(),
          totalMarks == 0 ? 0 : (d.marks * 100 / totalMarks).round(),
        ]);
      }
      rows.add([]);
    }

    rows.add(['Exam', exam?.title ?? '']);
    headerRows.add(0);
    rows.add(['Code', exam?.code ?? '']);
    rows.add(['Questions', questions.length]);
    rows.add(['Total marks', totalMarks]);
    rows.add(['Duration (min)', exam?.durationMin ?? 0]);
    rows.add([]);

    section('By module', byModule);
    section('By topic', byTopic);
    section('By question type', byType);
    section('By difficulty', byDifficulty);

    final bytes = buildXlsx([XlsxSheet('Blueprint', rows, headerRows: headerRows, zebra: true)]);
    final name = 'MedQ blueprint ${exam?.code ?? exam?.title ?? widget.examId}.xlsx';
    final saved = await saveBytes(name, bytes,
        folders: [AppState.I.currentTerm?.name ?? 'Semester', 'Blueprint']);
    if (mounted) setState(() => message = 'Blueprint saved to $saved');
  }

  Future<void> _exportPdf() async {
    final doc = PdfDoc(title: 'MedQ blueprint');
    doc.text(_university, size: 11);
    doc.text('Faculty of Medicine - Department of Obstetrics and Gynaecology', size: 9);
    doc.space(4);
    doc.heading(exam?.title ?? 'Exam', size: 16);
    doc.text('${exam?.code ?? ''} - ${questions.length} questions - '
        '${totalMarks.toStringAsFixed(0)} marks - ${exam?.durationMin ?? 0} min');
    doc.space(10);

    void section(String title, Map<String, _Dist> data) {
      if (data.isEmpty) return;
      final rows = <List<String>>[];
      final bars = <double>[];
      for (final d in data.values) {
        final pct = questions.isEmpty ? 0 : (d.count * 100 / questions.length).round();
        final mpct = totalMarks == 0 ? 0 : (d.marks * 100 / totalMarks).round();
        rows.add([d.label, '${d.count}', d.marks.toStringAsFixed(0), '$pct%', '$mpct%']);
        bars.add(questions.isEmpty ? 0 : d.count / questions.length);
      }
      doc.heading(title, size: 12);
      doc.table(['Item', 'Questions', 'Marks', '% of questions', '% of marks'], rows,
          flex: const [5, 2, 2, 2, 2], bars: bars);
    }

    section('By module', byModule);
    section('By topic', byTopic);
    section('By question type', byType);
    section('By difficulty', byDifficulty);

    final saved = await saveBytes('MedQ blueprint ${exam?.code ?? widget.examId}.pdf', await doc.build(),
        folders: [AppState.I.currentTerm?.name ?? 'Semester', 'Blueprint']);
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
        title: const Text('Blueprint',
            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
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
          TextButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ObjectivesPage()),
            ),
            icon: const Icon(Icons.flag_outlined, size: 16),
            label: const Text('Objectives'),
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
                          child: Text(message, style: TextStyle(fontSize: 11.5, color: T.green)),
                        ),
                      Text('Table of specifications for this exam.',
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
    final total = questions.length;
    Widget head(String text, int flex, {bool right = false}) => Expanded(
          flex: flex,
          child: Text(text,
              textAlign: right ? TextAlign.right : TextAlign.left,
              style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.white)),
        );

    Widget cellOf(String text, int flex, {bool right = false, bool bold = false}) => Expanded(
          flex: flex,
          child: Text(text,
              textAlign: right ? TextAlign.right : TextAlign.left,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                  color: bold ? T.ink : T.inkSoft)),
        );

    return AppCard(
      title: title,
      subtitle: '${data.length} rows',
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(color: T.indigo, borderRadius: const BorderRadius.vertical(top: Radius.circular(6))),
            child: Row(
              children: [
                head('Item', 5),
                head('Questions', 2, right: true),
                head('Marks', 2, right: true),
                head('%', 2, right: true),
                const SizedBox(width: 74),
              ],
            ),
          ),
          for (var i = 0; i < data.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: i.isEven ? const Color(0xFFFBF5EC) : Colors.white,
                border: Border(bottom: BorderSide(color: T.borderSoft)),
              ),
              child: Row(
                children: [
                  cellOf(data.values.elementAt(i).label, 5, bold: true),
                  cellOf('${data.values.elementAt(i).count}', 2, right: true),
                  cellOf(data.values.elementAt(i).marks.toStringAsFixed(0), 2, right: true),
                  cellOf('${total == 0 ? 0 : (data.values.elementAt(i).count * 100 / total).round()}%', 2, right: true),
                  SizedBox(
                    width: 74,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: total == 0 ? 0 : data.values.elementAt(i).count / total,
                        minHeight: 7,
                        backgroundColor: const Color(0xFFF1EADE),
                        valueColor: AlwaysStoppedAnimation(T.indigo),
                      ),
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
