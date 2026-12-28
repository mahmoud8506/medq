import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'chapter_export.dart';
import 'widgets.dart';

/// The chapter's quiz, laid out as a full screen: what the quiz holds at the
/// top, then one question at a time with its options, the reason behind the
/// answer, and the ways out at the bottom. Everything on it comes from the
/// chapter's own questions.
class ChapterQuizPage extends StatefulWidget {
  final Topic topic;
  final String bookName;
  final int chapterNumber;

  const ChapterQuizPage(
      {super.key,
      required this.topic,
      required this.bookName,
      this.chapterNumber = 0});

  @override
  State<ChapterQuizPage> createState() => _ChapterQuizPageState();
}

class _ChapterQuizPageState extends State<ChapterQuizPage> {
  bool loading = true;
  List<Question> all = const [];
  String filter = 'all';
  int index = 0;
  int? picked;
  int score = 0;
  final Set<int> answeredIds = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await Dao.randomQuestions(
        topicId: widget.topic.id, count: 300);
    if (!mounted) return;
    setState(() {
      all = list.where((q) => q.options.isNotEmpty).toList()
        ..sort((a, b) => a.id.compareTo(b.id));
      loading = false;
    });
  }

  List<Question> get shown {
    switch (filter) {
      case 'mcq':
        return all.where((q) => q.type == 'mcq').toList();
      case 'tf':
        return all.where((q) => q.type == 'tf').toList();
      case 'draft':
        return all.where((q) => q.status == 'draft').toList();
      default:
        return all;
    }
  }

  int get mcqCount => all.where((q) => q.type == 'mcq').length;
  int get tfCount => all.where((q) => q.type == 'tf').length;
  int get draftCount => all.where((q) => q.status == 'draft').length;

  void _pick(int i) {
    if (picked != null) return;
    final q = shown[index];
    final correct =
        i < q.options.length && q.options[i].isCorrect;
    setState(() {
      picked = i;
      answeredIds.add(q.id);
      if (correct) score++;
    });
  }

  void _next() {
    final list = shown;
    if (index + 1 >= list.length) {
      setState(() => index = 0);
      return;
    }
    setState(() {
      index++;
      picked = null;
    });
  }

  void _setFilter(String f) {
    setState(() {
      filter = f;
      index = 0;
      picked = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final list = shown;
    final q = list.isEmpty ? null : list[index.clamp(0, list.length - 1)];
    return Scaffold(
      backgroundColor: T.canvas,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _head(),
            if (!loading && all.isNotEmpty) _chips(),
            Expanded(
              child: loading
                  ? const Center(child: CircularProgressIndicator())
                  : q == null
                      ? _empty()
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 18),
                          children: [_card(q, list.length)],
                        ),
            ),
            if (q != null) _footer(q),
          ],
        ),
      ),
    );
  }

  Widget _head() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => Navigator.of(context).maybePop(),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(Icons.arrow_back, size: 20, color: T.ink),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    '${widget.chapterNumber > 0 ? 'Chapter ${widget.chapterNumber} Quiz' : 'Chapter quiz'}'
                    '${mcqCount > 0 ? ' ($mcqCount ${mcqCount == 1 ? 'MCQ' : 'MCQs'})' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontFamily: 'Georgia',
                        fontSize: 17,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                        color: T.ink)),
                const SizedBox(height: 2),
                Text(
                    '${widget.bookName}  ·  ${widget.topic.name}'
                        .replaceAll('  ·  ', ' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, height: 1.3, color: T.muted)),
              ],
            ),
          ),
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert, size: 20, color: T.ink),
            onSelected: (v) {
              if (v == 'export') {
                exportChapterSheet(context,
                    book: null, topic: widget.topic);
              }
            },
            itemBuilder: (c) => const [
              PopupMenuItem(value: 'export', child: Text('Export this chapter')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chips() {
    final chips = <Widget>[
      _chip('all', 'All', all.length),
      if (mcqCount > 0) _chip('mcq', 'MCQs', mcqCount),
      if (tfCount > 0) _chip('tf', 'True/False', tfCount),
      if (draftCount > 0) _chip('draft', 'Drafts', draftCount),
    ];
    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          for (final c in chips)
            Padding(padding: const EdgeInsets.only(right: 8), child: c),
        ],
      ),
    );
  }

  Widget _chip(String key, String label, int n) {
    final on = filter == key;
    return InkWell(
      onTap: () => _setFilter(key),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: on ? T.indigo : T.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: on ? T.indigo : T.border),
        ),
        child: Text('$label ($n)',
            style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: on ? T.canvas : T.muted)),
      ),
    );
  }

  Widget _card(Question q, int total) {
    final percent = total == 0 ? 0 : (((index + 1) / total) * 100).round();
    final hasExplanation = (q.explanation ?? '').trim().isNotEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: T.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: T.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Question ${index + 1} of $total',
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: T.muted)),
              const Spacer(),
              Text('$percent%',
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: T.indigo)),
            ],
          ),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: SizedBox(
              height: 4,
              child: Stack(children: [
                Container(color: T.border),
                FractionallySizedBox(
                  widthFactor: percent / 100,
                  child: Container(color: T.indigo),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          Text(q.text,
              style: TextStyle(
                  fontSize: 14.5,
                  height: 1.45,
                  fontWeight: FontWeight.w700,
                  color: T.ink)),
          const SizedBox(height: 12),
          for (var i = 0; i < q.options.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: _option(q, i),
            ),
          if (picked != null) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Text(
                    picked! < q.options.length && q.options[picked!].isCorrect
                        ? 'Correct'
                        : 'Not this one',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color:
                            picked! < q.options.length && q.options[picked!].isCorrect
                                ? T.green
                                : T.red)),
                const Spacer(),
                TextButton(
                  onPressed: _next,
                  child: Text(index + 1 >= total
                      ? 'Back to the first question'
                      : 'Next question'),
                ),
              ],
            ),
            if (hasExplanation) _explanation(q.explanation!.trim()),
          ],
        ],
      ),
    );
  }

  Widget _option(Question q, int i) {
    final o = q.options[i];
    final answered = picked != null;
    final chosen = picked == i;
    final correct = answered && o.isCorrect;
    final wrong = answered && chosen && !o.isCorrect;
    final border = correct
        ? T.indigo
        : wrong
            ? T.red
            : T.border;
    final fill = correct
        ? T.indigo.withValues(alpha: .06)
        : wrong
            ? T.red.withValues(alpha: .05)
            : T.canvas;
    return InkWell(
      onTap: answered ? null : () => _pick(i),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 9, 10, 9),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: border, width: correct ? 1.4 : 1),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 18,
              height: 18,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                    color: correct ? T.indigo : T.faint, width: 1.2),
              ),
              child: correct
                  ? Icon(Icons.check, size: 12, color: T.indigo)
                  : null,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text('${o.label}. ${o.text}',
                  style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: T.ink,
                      fontWeight: correct ? FontWeight.w600 : FontWeight.w400)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _explanation(String text) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
      decoration: BoxDecoration(
        color: T.indigo.withValues(alpha: .05),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: T.indigo.withValues(alpha: .18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.lightbulb_outline_rounded, size: 14, color: T.indigo),
            const SizedBox(width: 6),
            Text('WHY',
                style: TextStyle(
                    fontSize: 9.5,
                    letterSpacing: 1.4,
                    fontWeight: FontWeight.w700,
                    color: T.indigo)),
          ]),
          const SizedBox(height: 5),
          Text(text,
              style: TextStyle(fontSize: 12.5, height: 1.5, color: T.ink)),
        ],
      ),
    );
  }

  Widget _empty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          filter == 'all'
              ? 'No choice questions on this chapter yet. Add MCQs or true/false questions to this topic and they show up here.'
              : 'Nothing in this filter.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12.5, height: 1.55, color: T.muted),
        ),
      ),
    );
  }

  Widget _footer(Question q) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: T.card,
        border: Border(top: BorderSide(color: T.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () {
                Navigator.of(context).maybePop();
                AppState.I.openQuestion(q.id);
              },
              icon: const Icon(Icons.edit_outlined, size: 15),
              label: const Text('Edit Question',
                  style: TextStyle(fontSize: 11.5)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () =>
                  exportChapterSheet(context, book: null, topic: widget.topic),
              icon: const Icon(Icons.ios_share, size: 15),
              label: const Text('Export', style: TextStyle(fontSize: 11.5)),
            ),
          ),
        ],
      ),
    );
  }
}
