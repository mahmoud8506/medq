import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../db/dao.dart';
import '../models.dart';
import '../share_code.dart';
import '../state.dart';
import '../theme.dart';
import 'widgets.dart';

/// Send a chapter or an exam to another device, and take one in. MedQ has no
/// server, so what travels is a code: the content itself, gzipped and written
/// in base64. Copy it into a message, paste it on the other device.
class SharePage extends StatefulWidget {
  const SharePage({super.key});

  @override
  State<SharePage> createState() => _SharePageState();
}

class _SharePageState extends State<SharePage> {
  int tab = 0;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: 'Share',
                  subtitle: 'A chapter or an exam as a code, from one device to another, with no server',
                  tabs: const ['Send', 'Receive'],
                  tabIndex: tab,
                  onTabChanged: (i) => setState(() => tab = i),
                ),
                if (tab == 0) const _SendCard() else const _ReceiveCard(),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SendCard extends StatefulWidget {
  const _SendCard();
  @override
  State<_SendCard> createState() => _SendCardState();
}

class _SendCardState extends State<_SendCard> {
  String kind = 'exam';
  bool loading = true;
  List<ExamRow> exams = const [];
  List<Module> modules = const [];
  int? moduleId;
  List<Topic> topics = const [];
  int? examId;
  int? topicId;
  String code = '';
  String message = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final e = await Dao.exams();
    final m = await Dao.modules_();
    if (!mounted) return;
    setState(() {
      exams = e;
      modules = m;
      loading = false;
      examId ??= e.isEmpty ? null : e.first.id;
      moduleId ??= m.isEmpty ? null : m.first.id;
    });
    if (moduleId != null) await _loadTopics(moduleId!);
  }

  Future<void> _loadTopics(int id) async {
    final t = await Dao.topics(id);
    if (!mounted) return;
    setState(() {
      topics = t;
      topicId = t.isEmpty ? null : t.first.id;
    });
  }

  Future<void> _make() async {
    setState(() => message = 'Building the code...');
    try {
      if (kind == 'exam') {
        final id = examId;
        if (id == null) {
          setState(() => message = 'There is no exam to share yet.');
          return;
        }
        final exam = await Dao.exam(id);
        if (exam == null) {
          setState(() => message = 'That exam is gone.');
          return;
        }
        final questions = await Dao.examQuestions(id);
        final built = encodeExamCode(exam, questions);
        if (!mounted) return;
        setState(() {
          code = built;
          message = '${questions.length} questions in the code.';
        });
      } else {
        final id = topicId;
        if (id == null) {
          setState(() => message = 'There is no chapter to share yet.');
          return;
        }
        final topic = await Dao.topic(id);
        if (topic == null) {
          setState(() => message = 'That chapter is gone.');
          return;
        }
        final refs = await Dao.chapterReferences(id);
        final built = encodeChapterCode(topic, refs);
        if (!mounted) return;
        setState(() {
          code = built;
          message = 'The chapter text and its references are in the code.';
        });
      }
    } catch (e) {
      if (mounted) setState(() => message = 'Could not build the code: $e');
    }
  }

  Future<void> _copy() async {
    if (code.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: code));
    if (mounted) setState(() => message = 'Copied. Paste it in a message to the other device.');
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      title: 'Send',
      subtitle: 'The code carries the whole thing: nothing is uploaded',
      child: loading
          ? const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    ChoiceChip(
                      label: const Text('An exam', style: TextStyle(fontSize: 12)),
                      selected: kind == 'exam',
                      onSelected: (_) => setState(() {
                        kind = 'exam';
                        code = '';
                        message = '';
                      }),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('A chapter', style: TextStyle(fontSize: 12)),
                      selected: kind == 'chapter',
                      onSelected: (_) => setState(() {
                        kind = 'chapter';
                        code = '';
                        message = '';
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (kind == 'exam')
                  DropdownButtonFormField<int>(
                    initialValue: examId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Exam'),
                    items: [
                      for (final e in exams)
                        DropdownMenuItem(value: e.id, child: Text('${e.title} · ${e.questionCount} q')),
                    ],
                    onChanged: (v) => setState(() => examId = v),
                  )
                else ...[
                  DropdownButtonFormField<int>(
                    initialValue: moduleId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Book'),
                    items: [
                      for (final m in modules)
                        DropdownMenuItem(value: m.id, child: Text('${m.code} · ${m.name}')),
                    ],
                    onChanged: (v) async {
                      if (v == null) return;
                      setState(() => moduleId = v);
                      await _loadTopics(v);
                    },
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    initialValue: topicId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Chapter'),
                    items: [
                      for (final t in topics)
                        DropdownMenuItem(value: t.id, child: Text(t.name)),
                    ],
                    onChanged: (v) => setState(() => topicId = v),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    FilledButton.icon(
                      onPressed: _make,
                      icon: const Icon(Icons.qr_code_2, size: 17),
                      label: const Text('Make the code'),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: code.isEmpty ? null : _copy,
                      icon: const Icon(Icons.copy_all_outlined, size: 16),
                      label: const Text('Copy'),
                    ),
                  ],
                ),
                if (message.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(message, style: TextStyle(fontSize: 12, color: T.muted)),
                  ),
                if (code.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF7F1E6),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: T.border),
                    ),
                    child: SelectableText(code,
                        maxLines: 6, style: const TextStyle(fontSize: 10.5, height: 1.4)),
                  ),
                  const SizedBox(height: 6),
                  Text('${code.length} characters. A long exam makes a long code; it still pastes as one piece.',
                      style: TextStyle(fontSize: 11, color: T.muted)),
                ],
              ],
            ),
    );
  }
}

class _ReceiveCard extends StatefulWidget {
  const _ReceiveCard();
  @override
  State<_ReceiveCard> createState() => _ReceiveCardState();
}

class _ReceiveCardState extends State<_ReceiveCard> {
  final TextEditingController _code = TextEditingController();
  bool loading = true;
  List<Module> modules = const [];
  int? moduleId;
  Map<String, Object?>? data;
  String message = '';
  int? importedExamId;
  int? importedTopicId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final m = await Dao.modules_();
    if (!mounted) return;
    setState(() {
      modules = m;
      moduleId = m.isEmpty ? null : m.first.id;
      loading = false;
    });
  }

  void _check() {
    final d = decodeShareCode(_code.text);
    setState(() {
      data = d;
      importedExamId = null;
      importedTopicId = null;
      message = d == null ? 'That is not a MedQ code. Check that the whole code was pasted.' : describeShareCode(d);
    });
  }

  Future<void> _import() async {
    final d = data;
    final id = moduleId;
    if (d == null || id == null) return;
    setState(() => message = 'Importing...');
    try {
      if (d['kind'] == 'exam') {
        final examId = await importSharedExam(d, moduleId: id);
        if (!mounted) return;
        setState(() {
          importedExamId = examId;
          message = 'The exam is in the bank. Open Exams to see it.';
        });
      } else if (d['kind'] == 'chapter') {
        final topicId = await importSharedChapter(d, moduleId: id);
        if (!mounted) return;
        setState(() {
          importedTopicId = topicId;
          message = 'The chapter was added to the book.';
        });
      } else {
        setState(() => message = 'This code holds nothing MedQ can import.');
      }
    } catch (e) {
      if (mounted) setState(() => message = 'Could not import: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      title: 'Receive',
      subtitle: 'Paste a code from another device',
      child: loading
          ? const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _code,
                  minLines: 4,
                  maxLines: 8,
                  decoration: const InputDecoration(
                    hintText: 'Paste the code here (it starts with MEDQ1:)',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: moduleId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Put it in this book'),
                  items: [
                    for (final m in modules)
                      DropdownMenuItem(value: m.id, child: Text('${m.code} · ${m.name}')),
                  ],
                  onChanged: (v) => setState(() => moduleId = v),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: _check,
                      icon: const Icon(Icons.fact_check_outlined, size: 16),
                      label: const Text('Check the code'),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      onPressed: data == null ? null : _import,
                      icon: const Icon(Icons.download_rounded, size: 17),
                      label: const Text('Import'),
                    ),
                  ],
                ),
                if (message.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(message, style: TextStyle(fontSize: 12, color: T.muted, height: 1.5)),
                  ),
                if (importedExamId != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: TextButton(
                      onPressed: () => AppState.I.openExam(importedExamId!),
                      child: const Text('Open the imported exam'),
                    ),
                  ),
                if (importedTopicId != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: TextButton(
                      onPressed: () => AppState.I.openTopic(importedTopicId!),
                      child: const Text('Open the imported chapter'),
                    ),
                  ),
              ],
            ),
    );
  }
}
