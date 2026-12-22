import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../docx_import.dart';
import '../pdf_import.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../xlsx.dart';
import 'save_file.dart';
import 'widgets.dart';

/// One parsed row of the import sheet, with what will happen to it.
class _Row {
  final int line;
  final String text;
  final String correctRaw;
  final List<String> options;
  final String moduleCode;
  final String topicName;
  final String explanation;
  final String typeName;
  String status; // ready | warning | error
  String note;

  _Row({
    required this.line,
    required this.text,
    required this.correctRaw,
    required this.options,
    required this.moduleCode,
    required this.topicName,
    required this.explanation,
    this.typeName = '',
    this.status = 'ready',
    this.note = '',
  });
}

/// The column layout of the question sheet, shared by the Import & Export page
/// and the topic page so a topic export opens in the same shape.
const questionSheetHeaders = <String>[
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
];

List<List<Object?>> questionsGrid(List<Question> qs) {
  final grid = <List<Object?>>[questionSheetHeaders];
  for (final q in qs) {
    final opts = <String>['', '', '', '', ''];
    for (var i = 0; i < q.options.length && i < 5; i++) {
      opts[i] = q.options[i].text;
    }
    var correct = '';
    for (var i = 0; i < q.options.length; i++) {
      if (q.options[i].isCorrect) correct = '${i + 1}';
    }
    grid.add([
      q.text,
      correct,
      opts[0],
      opts[1],
      opts[2],
      opts[3],
      opts[4],
      q.moduleCode ?? '',
      q.topicName ?? '',
      q.explanation ?? '',
      q.type,
    ]);
  }
  return grid;
}

/// Save a question list as the standard Excel sheet. Returns the saved path.
Future<String> saveQuestionsXlsx(List<Question> qs,
    {String filename = 'MedQ questions.xlsx', List<String> folders = const []}) async {
  final bytes = buildXlsx([XlsxSheet('Questions', questionsGrid(qs))]);
  return saveBytes(filename, bytes, folders: folders);
}

/// Save the empty import template (header row plus three sample rows).
Future<String> saveQuestionTemplate() async {
  final grid = <List<Object?>>[
    questionSheetHeaders,
    [
      'A 24 year old woman at 36 weeks presents with a blood pressure of 150/100 mmHg and 2+ proteinuria. What is the most likely diagnosis?',
      2,
      'Gestational hypertension',
      'Pre-eclampsia',
      'Chronic hypertension',
      'Eclampsia',
      '',
      '',
      '',
      '',
      'mcq',
    ],
    [
      'Magnesium sulphate is the drug of choice for preventing eclampsia.',
      1,
      'True',
      'False',
      '',
      '',
      '',
      '',
      '',
      '',
      'tf',
    ],
    [
      'Describe the management of postpartum haemorrhage.',
      '',
      '',
      '',
      '',
      '',
      '',
      'OBG 301',
      'Postpartum care',
      'Rubric: steps in order.',
      'essay',
    ],
  ];
  final bytes = buildXlsx([XlsxSheet('Questions', grid)]);
  return saveBytes('MedQ import template.xlsx', bytes);
}

class ImportExportPage extends StatefulWidget {
  const ImportExportPage({super.key});

  @override
  State<ImportExportPage> createState() => _ImportExportPageState();
}

class _ImportExportPageState extends State<ImportExportPage> {
  List<_Row>? rows;
  String? fileName;
  bool busy = false;
  String? message;
  int imported = 0;
  bool allowDuplicates = false;

  Future<void> _exportAll() async {
    setState(() => busy = true);
    final qs = await Dao.questions(QuestionFilter(limit: 5000));
    final saved = await saveQuestionsXlsx(qs);
    if (mounted) {
      setState(() {
        busy = false;
        message = 'Exported ${qs.length} questions to $saved';
      });
    }
  }

  Future<void> _exportTemplate() async {
    final saved = await saveQuestionTemplate();
    if (mounted) setState(() => message = 'Template saved to $saved');
  }

  Future<void> _pick() async {
    final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['xlsx']);
    final file = picked.firstOrNull;
    if (file == null) return;
    final Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (_) {
      setState(() => message = 'Could not read that file. Save it as .xlsx and try again.');
      return;
    }
    setState(() {
      busy = true;
      message = null;
    });
    final List<_Row> parsed;
    try {
      parsed = await _parse(bytes);
    } catch (e) {
      setState(() {
        busy = false;
        message = 'That file could not be read as an Excel workbook.';
      });
      return;
    }
    if (mounted) {
      setState(() {
        rows = parsed;
        fileName = file.name;
        busy = false;
      });
    }
  }

  /// Reads a Word file into the same review rows the Excel import uses, so a
  /// teacher checks the questions before anything reaches the bank.
  Future<void> _pickWord() async {
    final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['docx']);
    final file = picked.firstOrNull;
    if (file == null) return;
    final Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (_) {
      setState(() => message = 'Could not read that file. Save it as .docx and try again.');
      return;
    }
    final parsed = parseDocxQuestions(bytes);
    if (parsed.isEmpty) {
      setState(() => message = 'No numbered questions found. Number each question like "1." and its options like "A)".');
      return;
    }
    final existing = <String>{
      for (final q in await Dao.questions(QuestionFilter(limit: 5000))) q.text.trim().toLowerCase(),
    };
    final out = <_Row>[];
    for (final q in parsed) {
      final row = _Row(
        line: q.number,
        text: q.text,
        correctRaw: q.correct == null ? '' : '${q.correct! + 1}',
        options: List<String>.from(q.options),
        moduleCode: '',
        topicName: '',
        explanation: q.explanation ?? '',
      );
      if (q.text.trim().isEmpty) {
        row.status = 'error';
        row.note = 'No question text';
      } else if (q.options.length >= 2 && q.correct == null) {
        row.status = 'error';
        row.note = 'No correct answer marked - bold the right option or add "Answer: B" in Word';
      } else if (existing.contains(q.text.trim().toLowerCase())) {
        row.status = 'warning';
        row.note = 'Already in the bank, will be added again';
      } else if ((q.explanation ?? '').trim().isEmpty) {
        row.status = 'warning';
        row.note = 'No explanation';
      }
      out.add(row);
    }
    if (!mounted) return;
    setState(() {
      rows = out;
      fileName = file.name;
      message = null;
    });
  }

  /// Reads a PDF into the same review rows. A scanned paper has no text layer,
  /// and that is said plainly instead of pretending something was read.
  Future<void> _pickPdf() async {
    final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
    final file = picked.firstOrNull;
    if (file == null) return;
    setState(() {
      busy = true;
      message = null;
    });
    Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (_) {
      setState(() {
        busy = false;
        message = 'Could not read that file.';
      });
      return;
    }
    String text;
    try {
      text = await pdfText(bytes);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        busy = false;
        message = 'That PDF could not be opened: $e';
      });
      return;
    }
    if (text.trim().isEmpty) {
      if (!mounted) return;
      setState(() {
        busy = false;
        message = 'This PDF is a picture, not text, so nothing could be read from it. '
            'Scan it with text recognition, or export it as Word, and try again.';
      });
      return;
    }
    final parsed = parsePlainTextQuestions(text);
    if (!mounted) return;
    if (parsed.isEmpty) {
      setState(() {
        busy = false;
        message = 'No numbered questions found in that PDF. Number each question like "1." and its options like "A)".';
      });
      return;
    }
    final existing = <String>{
      for (final q in await Dao.questions(QuestionFilter(limit: 5000))) q.text.trim().toLowerCase(),
    };
    final out = <_Row>[];
    for (final q in parsed) {
      final row = _Row(
        line: q.number,
        text: q.text,
        correctRaw: q.correct == null ? '' : '${q.correct! + 1}',
        options: List<String>.from(q.options),
        moduleCode: '',
        topicName: '',
        explanation: q.explanation ?? '',
      );
      if (q.text.trim().isEmpty) {
        row.status = 'error';
        row.note = 'No question text';
      } else if (q.options.length >= 2 && q.correct == null) {
        row.status = 'error';
        row.note = 'No correct answer marked - add "Answer: B" after the options';
      } else if (existing.contains(q.text.trim().toLowerCase())) {
        row.status = 'warning';
        row.note = 'Already in the bank, will be added again';
      } else if ((q.explanation ?? '').trim().isEmpty) {
        row.status = 'warning';
        row.note = 'No explanation';
      }
      out.add(row);
    }
    setState(() {
      rows = out;
      fileName = file.name;
      busy = false;
      message = null;
    });
  }

  Future<List<_Row>> _parse(Uint8List bytes) async {
    final grid = readXlsx(bytes);
    final modules = await Dao.modules_();
    final byCode = <String, Module>{};
    for (final m in modules) {
      byCode[m.code.trim().toUpperCase()] = m;
    }
    final topicCache = <int, List<Topic>>{};
    final existing = <String>{};
    for (final q in await Dao.questions(QuestionFilter(limit: 5000))) {
      existing.add(q.text.trim().toLowerCase());
    }

    final out = <_Row>[];
    for (var i = 0; i < grid.length; i++) {
      final cells = grid[i];
      String at(int c) => c < cells.length ? cells[c].trim() : '';
      if (cells.every((c) => c.trim().isEmpty)) continue;
      final first = at(0).toLowerCase();
      if (i == 0 && (first.contains('question') || at(1).toLowerCase().contains('correct'))) continue;

      final opts = [at(2), at(3), at(4), at(5), at(6)];
      final row = _Row(
        line: i + 1,
        text: at(0),
        correctRaw: at(1),
        options: opts,
        moduleCode: at(7),
        topicName: at(8),
        explanation: at(9),
        typeName: at(10),
      );

      final filled = opts.where((o) => o.isNotEmpty).toList();
      if (row.text.isEmpty) {
        row.status = 'error';
        row.note = 'No question text in column A';
      } else if (filled.isEmpty) {
        // Essay or case: no options, model answer is optional.
        row.status = 'warning';
        row.note = 'Saved as an essay question (no options)';
      } else {
        final correct = int.tryParse(row.correctRaw.replaceAll(RegExp(r'[^0-9]'), ''));
        if (correct == null || correct < 1 || correct > filled.length) {
          row.status = 'error';
          row.note = row.correctRaw.isEmpty
              ? 'Column B needs the number of the correct answer'
              : 'Correct answer "${row.correctRaw}" is outside 1-${filled.length}';
        } else if (filled.length < 2) {
          row.status = 'error';
          row.note = 'Only one option - a question needs at least two';
        } else if (existing.contains(row.text.toLowerCase())) {
          row.status = 'duplicate';
          row.note = 'Already in this term - skipped unless you allow duplicates';
        } else if (row.explanation.isEmpty) {
          row.status = 'warning';
          row.note = 'No explanation (column J)';
        }
      }

      if (row.moduleCode.isNotEmpty && !byCode.containsKey(row.moduleCode.toUpperCase())) {
        row.status = row.status == 'error' ? 'error' : 'warning';
        row.note = row.note.isEmpty ? 'Module "${row.moduleCode}" not found, saved without a module' : '${row.note}; module "${row.moduleCode}" not found';
      } else if (row.moduleCode.isNotEmpty && row.topicName.isNotEmpty) {
        final m = byCode[row.moduleCode.toUpperCase()]!;
        final topics = topicCache[m.id] ??= await Dao.topics(m.id);
        if (!topics.any((t) => t.name.trim().toLowerCase() == row.topicName.toLowerCase())) {
          row.status = row.status == 'error' ? 'error' : 'warning';
          final note = 'Topic "${row.topicName}" not found, saved without a topic';
          row.note = row.note.isEmpty ? note : '${row.note}; $note';
        }
      }
      out.add(row);
    }
    return out;
  }

  Future<void> _import() async {
    final list = rows;
    if (list == null) return;
    final ready = list
        .where((r) => r.status != 'error' && (r.status != 'duplicate' || allowDuplicates))
        .toList();
    final modules = await Dao.modules_();
    final byCode = <String, Module>{for (final m in modules) m.code.trim().toUpperCase(): m};
    setState(() => busy = true);
    var saved = 0;
    for (final r in ready) {
      int? moduleId;
      int? topicId;
      final scopedModule = AppState.I.importModuleId;
      if (scopedModule != null && r.moduleCode.trim().isEmpty) {
        moduleId = scopedModule;
        topicId = AppState.I.importTopicId;
      }
      final m = byCode[r.moduleCode.toUpperCase()];
      if (m != null) {
        moduleId = m.id;
        final topics = await Dao.topics(m.id);
        for (final t in topics) {
          if (t.name.trim().toLowerCase() == r.topicName.toLowerCase()) topicId = t.id;
        }
      }
      final filled = r.options.where((o) => o.isNotEmpty).toList();
      final correct = int.tryParse(r.correctRaw.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
      final draft = QuestionDraft(
        moduleId: moduleId,
        topicId: topicId,
        text: r.text,
        explanation: r.explanation.isEmpty ? null : r.explanation,
        type: _typeFor(r, filled),
        caseText: _typeFor(r, filled) == 'case' ? r.text : null,
        options: [
          for (var i = 0; i < filled.length; i++)
            DraftOption(String.fromCharCode(65 + i), text: filled[i], correct: i + 1 == correct),
        ],
      );
      await Dao.saveQuestion(draft);
      saved++;
    }
    if (mounted) {
      setState(() {
        busy = false;
        imported = saved;
        rows = null;
        fileName = null;
        message = 'Imported $saved questions into the bank.';
        AppState.I.refresh();
      });
    }
  }

  String _typeFor(_Row r, List<String> filled) {
    final declared = r.typeName.trim().toLowerCase();
    if (declared.isNotEmpty) {
      if (declared.startsWith('case')) return 'case';
      if (declared.startsWith('essay') || declared.startsWith('short') || declared.startsWith('long')) return 'essay';
      if (declared.startsWith('tf') || declared.startsWith('true')) return 'tf';
      if (declared.startsWith('mcq') || declared.startsWith('multi')) return 'mcq';
    }
    return filled.isEmpty ? 'essay' : (filled.length == 2 && _isTrueFalse(filled) ? 'tf' : 'mcq');
  }

  bool _isTrueFalse(List<String> opts) {
    final a = opts[0].toLowerCase();
    final b = opts[1].toLowerCase();
    return (a == 'true' && b == 'false') || (a == 'false' && b == 'true');
  }

  Color _color(String s) => switch (s) {
        'ready' => T.green,
        'warning' => T.amber,
        'duplicate' => T.muted,
        _ => T.red,
      };

  Color _bg(String s) => switch (s) {
        'ready' => T.greenSoft,
        'warning' => T.amberSoft,
        'duplicate' => const Color(0xFFF1F2F6),
        _ => T.redSoft,
      };

  @override
  Widget build(BuildContext context) {
    final list = rows;
    final ready = list?.where((r) => r.status == 'ready').length ?? 0;
    final warn = list?.where((r) => r.status == 'warning').length ?? 0;
    final bad = list?.where((r) => r.status == 'error').length ?? 0;
    final dups = list?.where((r) => r.status == 'duplicate').length ?? 0;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: 'Import & Export',
            subtitle: AppState.I.importTopicName == null
                ? 'Excel in, Excel out, and a backup of the database'
                : 'Importing into ${AppState.I.importTopicName}: every row lands in that topic',
          ),
          if (AppState.I.importTopicName != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(10)),
                child: Row(
                  children: [
                    const Icon(Icons.filter_alt_outlined, size: 16, color: T.indigo),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Rows imported from here go into ${AppState.I.importTopicName}. The Module code and Topic columns can stay empty.',
                        style: const TextStyle(fontSize: 12, color: T.indigo),
                      ),
                    ),
                    TextButton(
                      onPressed: () => AppState.I.openImport(),
                      child: const Text('Import to the whole bank', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ),
            ),
          AppCard(
            title: 'Excel',
            subtitle: 'Column A question, column B the correct answer number, columns C to G the options',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'The sheet keeps the layout you already use: the question in column A, the number of the correct answer in column B (1 = A ... 5 = E), '
                  'and the options in columns C to G. Three optional columns make the import richer: H module code, I topic, J explanation. '
                  'A row with no options is imported as an essay question.',
                  style: TextStyle(fontSize: 13, color: T.inkSoft, height: 1.55),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    FilledButton.icon(
                      onPressed: busy ? null : _pick,
                      icon: const Icon(Icons.upload_file_outlined, size: 17),
                      label: const Text('Import an Excel file'),
                    ),
                    OutlinedButton.icon(
                      onPressed: busy ? null : _exportAll,
                      icon: const Icon(Icons.download_outlined, size: 17),
                      label: const Text('Export all questions'),
                    ),
                    OutlinedButton.icon(
                      onPressed: busy ? null : _exportTemplate,
                      icon: const Icon(Icons.description_outlined, size: 17),
                      label: const Text('Download the template'),
                    ),
                  ],
                ),
                if (message != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: T.greenSoft, borderRadius: BorderRadius.circular(10)),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_outline, size: 16, color: T.green),
                        const SizedBox(width: 8),
                        Expanded(child: Text(message!, style: const TextStyle(fontSize: 12, color: T.green))),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          AppCard(
            title: 'Word or PDF',
            subtitle: 'Number each question "1." and its options "A)" - the answer line or a bold option marks the correct one',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'A Word file written the usual way is read as it stands: a numbered stem, lettered options, and the correct answer either in bold, '
                  'marked with *, or on an "Answer: B" line. An "Explanation:" line becomes the explanation. A numbered question with no options is '
                  'imported as an essay question. Everything is shown for review first, and only the rows you keep are saved.',
                  style: TextStyle(fontSize: 13, color: T.inkSoft, height: 1.55),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: busy ? null : _pickWord,
                      icon: const Icon(Icons.article_outlined, size: 17),
                      label: const Text('Import a Word file'),
                    ),
                    OutlinedButton.icon(
                      onPressed: busy ? null : _pickPdf,
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                      label: const Text('Import a PDF'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'A PDF works when its text can be selected. A scanned paper is pictures, and MedQ says so rather than reading nothing.',
                  style: TextStyle(fontSize: 12, color: T.muted, height: 1.5),
                ),
              ],
            ),
          ),
          if (busy) const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: Center(child: CircularProgressIndicator())),
          if (list != null) ...[
            const SizedBox(height: 16),
            AppCard(
              title: 'Preview: $fileName',
              subtitle: '$ready ready · $warn with a warning · ${dups > 0 ? '$dups already in the term · ' : ''}$bad with an error',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final r in list)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 34,
                            child: Text('${r.line}', style: const TextStyle(fontSize: 11, color: T.faint)),
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  r.text.isEmpty ? '(empty)' : r.text,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12.5, color: T.ink, height: 1.4),
                                ),
                                if (r.note.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(r.note, style: TextStyle(fontSize: 10.5, color: _color(r.status))),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Pill(
                              r.status == 'ready'
                                  ? 'Ready'
                                  : (r.status == 'warning' ? 'Warning' : (r.status == 'duplicate' ? 'Duplicate' : 'Error')),
                              color: _color(r.status),
                              bg: _bg(r.status)),
                        ],
                      ),
                    ),
                  const Divider(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          bad > 0
                              ? '$bad rows will be skipped. ${ready + warn} questions will be added.'
                              : 'All ${ready + warn} questions will be added.',
                          style: const TextStyle(fontSize: 12.5, color: T.muted),
                        ),
                      ),
                      if (dups > 0) ...[
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Checkbox(
                              value: allowDuplicates,
                              onChanged: (v) => setState(() => allowDuplicates = v == true),
                            ),
                            const Text('Add the duplicates too', style: TextStyle(fontSize: 12)),
                          ],
                        ),
                        const SizedBox(width: 8),
                      ],
                      TextButton(onPressed: () => setState(() { rows = null; fileName = null; }), child: const Text('Cancel')),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: (ready + warn + (allowDuplicates ? dups : 0)) == 0 ? null : _import,
                        icon: const Icon(Icons.check, size: 17),
                        label: Text('Import ${ready + warn + (allowDuplicates ? dups : 0)} questions'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
