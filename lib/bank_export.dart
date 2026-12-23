/// The whole question bank out of the app: one formatted table for Excel and
/// PDF, and a running question-and-answer sheet for Word. Every export honours
/// the filters the bank is showing.
library;

import 'dart:typed_data';

import 'db/dao.dart';
import 'models.dart';
import 'pdf.dart';
import 'xlsx.dart';
import 'docx.dart';
import 'ui/save_file.dart';

const bankHeaders = [
  '#',
  'Question',
  'Type',
  'Module',
  'Topic',
  'Option A',
  'Option B',
  'Option C',
  'Option D',
  'Option E',
  'Correct answer',
  'Marks',
  'Objective',
];

/// The table's rows, one per question, in the column order of [bankHeaders].
List<List<String>> bankRows(List<Question> questions, {Map<int, String> objectives = const {}}) {
  final rows = <List<String>>[];
  for (var i = 0; i < questions.length; i++) {
    final q = questions[i];
    final opts = [for (final o in q.options) '${o.label}. ${o.text}'];
    final correct = q.options.where((o) => o.isCorrect).map((o) => o.label).join(', ');
    rows.add([
      '${i + 1}',
      [if ((q.caseText ?? '').trim().isNotEmpty) q.caseText!.trim(), q.text.trim()].join(' — '),
      q.typeLabel,
      q.moduleCode == null ? (q.moduleName ?? '') : '${q.moduleCode} · ${q.moduleName}',
      q.topicName ?? '',
      for (var c = 0; c < 5; c++) c < opts.length ? opts[c] : '',
      correct.isNotEmpty ? correct : ((q.modelAnswer ?? '').trim().isNotEmpty ? q.modelAnswer!.trim() : 'See the rubric'),
      q.marks == q.marks.roundToDouble() ? '${q.marks.toInt()}' : q.marks.toStringAsFixed(1),
      q.loId == null ? '' : (objectives[q.loId] ?? ''),
    ]);
  }
  return rows;
}

/// The objective texts for the questions being exported.
Future<Map<int, String>> objectiveTexts() async {
  final rows = await Dao.learningObjectives();
  return {
    for (final r in rows)
      if (r['id'] is int) r['id'] as int: ((r['text'] ?? '') as String).trim(),
  };
}

/// The Excel export keeps the import sheet's columns so a bank export can be
/// imported back, with the marks and the objective appended at the end.
List<List<Object?>> bankExcelGrid(List<Question> questions, {Map<int, String> objectives = const {}}) {
  final grid = <List<Object?>>[
    const [
      'Question',
      'Correct answer number',
      'Option A',
      'Option B',
      'Option C',
      'Option D',
      'Option E',
      'Module code',
      'Topic',
      'Explanation',
      'Type',
      'Marks',
      'Objective',
    ],
  ];
  for (final q in questions) {
    final opts = <String>['', '', '', '', ''];
    for (var i = 0; i < q.options.length && i < 5; i++) {
      opts[i] = q.options[i].text;
    }
    var correct = '';
    for (var i = 0; i < q.options.length; i++) {
      if (q.options[i].isCorrect) correct = '${i + 1}';
    }
    if (correct.isEmpty && (q.modelAnswer ?? '').trim().isNotEmpty) correct = q.modelAnswer!.trim();
    grid.add([
      [if ((q.caseText ?? '').trim().isNotEmpty) q.caseText!.trim(), q.text.trim()].join(' — '),
      correct,
      ...opts,
      q.moduleCode ?? '',
      q.topicName ?? '',
      q.explanation ?? '',
      q.type,
      q.marks,
      q.loId == null ? '' : (objectives[q.loId] ?? ''),
    ]);
  }
  return grid;
}

Future<String> exportBankExcel(
  List<Question> questions, {
  required String fileName,
  Map<int, String> objectives = const {},
}) async {
  final bytes = buildXlsx([
    XlsxSheet('Questions', bankExcelGrid(questions, objectives: objectives),
        headerRows: {0}, zebra: true, freezeHeader: true, autoFilter: true),
  ]);
  return saveBytes(fileName, bytes);
}

Future<String> exportBankPdf(
  List<Question> questions, {
  required String fileName,
  required String subtitle,
  Map<int, String> objectives = const {},
}) async {
  final doc = PdfDoc(title: 'Question bank', landscape: true);
  doc.heading('Question bank');
  doc.text('$subtitle · ${questions.length} questions');
  doc.space(6);
  doc.table(
    bankHeaders,
    bankRows(questions, objectives: objectives),
    flex: const [1, 12, 4, 6, 5, 6, 6, 6, 6, 6, 4, 2, 8],
  );
  final bytes = await doc.build();
  return saveBytes(fileName, bytes);
}

/// Word: the questions run one after another - heading, options, then the
/// answer with its marks and module, and a rule before the next question.
Future<String> exportBankWord(
  List<Question> questions, {
  required String fileName,
  required String subtitle,
  Map<int, String> objectives = const {},
}) async {
  final blocks = <DocBlock>[
    DocBlock('Question bank', bold: true, size: 34, spaceAfter: 60),
    DocBlock(subtitle, size: 20, spaceAfter: 40),
    DocBlock('${questions.length} questions', size: 18, spaceAfter: 200),
  ];
  for (var i = 0; i < questions.length; i++) {
    final q = questions[i];
    blocks.add(DocBlock('${i + 1}. ${q.text.trim().isEmpty ? q.typeLabel : q.text.trim()}',
        bold: true, size: 26, spaceAfter: 80));
    if ((q.caseText ?? '').trim().isNotEmpty) {
      blocks.add(DocBlock(q.caseText!.trim(), italic: true, size: 21, spaceAfter: 80));
    }
    for (final o in q.options) {
      blocks.add(DocBlock('${o.label}. ${o.text}', size: 22, spaceAfter: 40));
    }
    final correct = q.options.where((o) => o.isCorrect).map((o) => '${o.label}. ${o.text}').join(', ');
    final answer = correct.isNotEmpty
        ? correct
        : ((q.modelAnswer ?? '').trim().isNotEmpty ? q.modelAnswer!.trim() : 'See the rubric');
    blocks.add(DocBlock('Answer: $answer', bold: true, size: 22, spaceAfter: 40));
    final where = [
      if (q.moduleCode != null || q.moduleName != null) '${q.moduleCode ?? ''} ${q.moduleName ?? ''}'.trim(),
      if ((q.topicName ?? '').isNotEmpty) q.topicName!,
      '${q.marks == q.marks.roundToDouble() ? q.marks.toInt() : q.marks} marks',
      q.typeLabel,
      if (q.loId != null && (objectives[q.loId] ?? '').isNotEmpty) 'Objective: ${objectives[q.loId]}',
    ].join(' · ');
    blocks.add(DocBlock(where, size: 18, spaceAfter: 120));
    blocks.add(const DocBlock('', rule: true, spaceAfter: 160));
  }
  final bytes = buildDocx(blocks);
  return saveBytes(fileName, Uint8List.fromList(bytes));
}
