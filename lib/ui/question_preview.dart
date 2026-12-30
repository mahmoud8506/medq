import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';
import 'add_to_exam.dart';
import 'widgets.dart';

/// The question as a student meets it, opened from the editor before saving.
///
/// It reads the editor's fields exactly as they are on screen, so the person
/// sees the question without saving it first, and closing it leaves the
/// editor untouched.
class QuestionPreviewDialog extends StatelessWidget {
  final Question question;

  /// The station behind an OSCE question: the editor holds it separately.
  final OsceStation? station;

  const QuestionPreviewDialog({super.key, required this.question, this.station});

  static Future<void> show(BuildContext context, Question question, {OsceStation? station}) {
    return showDialog<void>(
      context: context,
      builder: (_) => QuestionPreviewDialog(question: question, station: station),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
      backgroundColor: T.card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 760),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _header(context),
            Divider(height: 1, color: T.border),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
                child: _body(),
              ),
            ),
            _footer(context),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.visibility_outlined, size: 18, color: T.indigo),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Student view',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: T.ink)),
                const SizedBox(height: 2),
                Text('How this question reaches a student. Nothing here is saved.',
                    style: TextStyle(fontSize: 11.5, color: T.muted, height: 1.4)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Close',
            visualDensity: VisualDensity.compact,
            onPressed: () => Navigator.pop(context),
            icon: Icon(Icons.close, size: 18, color: T.muted),
          ),
        ],
      ),
    );
  }

  Widget _footer(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: T.card,
        border: Border(top: BorderSide(color: T.border)),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: double.infinity,
            height: 42,
            child: FilledButton(
              onPressed: () => Navigator.pop(context),
              style: FilledButton.styleFrom(
                backgroundColor: T.indigo,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('Close preview', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
            ),
          ),
          if (question.id != 0) ...[
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              height: 40,
              child: OutlinedButton.icon(
                onPressed: () => addQuestionToExamSheet(context, question),
                icon: Icon(Icons.playlist_add, size: 17, color: T.muted),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: T.border),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                label: Text('Add to an exam',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: T.inkSoft)),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------------ body

  Widget _body() {
    final q = question;
    if (q.type == 'osce') return _osceBody();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Pill.type(q.type),
            const SizedBox(width: 8),
            Pill(_marksLabel(q.marks), color: T.muted, bg: const Color(0xFFF1F2F6), small: true),
            const SizedBox(width: 8),
            Flexible(
              child: Text(q.typeLabel, style: TextStyle(fontSize: 11, color: T.faint), overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if ((q.caseText ?? '').trim().isNotEmpty) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFFF7F8FC), borderRadius: BorderRadius.circular(10)),
            child: Text(q.caseText!, style: TextStyle(fontSize: 12.5, height: 1.6, color: T.inkSoft)),
          ),
          const SizedBox(height: 12),
        ],
        Text(q.text.isEmpty ? 'No question text yet' : q.text,
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: q.text.isEmpty ? T.faint : T.ink,
                height: 1.5)),
        if (q.image != null) ...[
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(q.image!, fit: BoxFit.contain, height: 220),
          ),
        ],
        if ((q.textAr ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          Directionality(
            textDirection: TextDirection.rtl,
            child: Text(q.textAr!, style: TextStyle(fontSize: 13.5, color: T.muted, height: 1.6)),
          ),
        ],
        const SizedBox(height: 16),
        _answerArea(),
        ..._answerPanel(),
      ],
    );
  }

  /// What the student is given to answer with, by question type.
  Widget _answerArea() {
    final q = question;
    switch (q.type) {
      case 'mcq':
      case 'image':
      case 'tf':
        return _choices(q.options, multi: false);
      case 'mr':
        return _choices(q.options, multi: true);
      case 'ordering':
        return _ordering();
      case 'matching':
        return _matching();
      case 'fill':
        return _blankField(hint: 'Write the missing word');
      case 'short':
        return _writtenField(hint: 'Write a short answer', lines: 3);
      case 'essay':
        return _writtenField(hint: 'Write your answer', lines: 6);
      case 'case':
        return _caseParts();
      default:
        if (q.options.isNotEmpty) return _choices(q.options, multi: true);
        return _writtenField(hint: 'Write your answer', lines: 4);
    }
  }

  Widget _choices(List<QOption> options, {required bool multi}) {
    if (options.isEmpty) {
      return Text('No answer options yet', style: TextStyle(fontSize: 12.5, color: T.faint));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < options.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                color: options[i].isCorrect ? T.greenSoft : Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: options[i].isCorrect ? T.green : T.border),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: options[i].isCorrect ? T.green : const Color(0xFFF1F2F6),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      options[i].label,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: options[i].isCorrect ? Colors.white : T.muted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          options[i].text.trim().isEmpty ? 'Empty option' : options[i].text,
                          style: TextStyle(
                            fontSize: 13,
                            color: options[i].text.trim().isEmpty ? T.faint : T.ink,
                            height: 1.4,
                          ),
                        ),
                        if (options[i].image != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.memory(options[i].image!, fit: BoxFit.contain, height: 130),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (options[i].isCorrect)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Icon(Icons.check_circle, size: 16, color: T.green),
                    ),
                ],
              ),
            ),
          ),
        Text(
          multi
              ? 'The student ticks every correct answer; the ticked ones above are the key.'
              : 'The student picks one answer; the marked one above is the key.',
          style: TextStyle(fontSize: 11, color: T.faint, height: 1.4),
        ),
      ],
    );
  }

  /// Ordering keeps the right order in the option list itself, so the preview
  /// shows the student the shuffled-looking list with the key underneath.
  Widget _ordering() {
    final items = question.options.where((o) => o.text.trim().isNotEmpty).toList();
    if (items.isEmpty) {
      return Text('No steps yet', style: TextStyle(fontSize: 12.5, color: T.faint));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < items.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: T.border),
              ),
              child: Row(
                children: [
                  Icon(Icons.drag_indicator, size: 16, color: T.faint),
                  const SizedBox(width: 8),
                  Expanded(child: Text(items[i].text, style: TextStyle(fontSize: 13, color: T.ink, height: 1.4))),
                ],
              ),
            ),
          ),
        Text('The student puts these in order. The order above is the key.',
            style: TextStyle(fontSize: 11, color: T.faint, height: 1.4)),
      ],
    );
  }

  /// A matching pair is written as "left = right", so the preview splits it.
  Widget _matching() {
    final pairs = question.options.where((o) => o.text.trim().isNotEmpty).toList();
    if (pairs.isEmpty) {
      return Text('No pairs yet', style: TextStyle(fontSize: 12.5, color: T.faint));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < pairs.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: T.border),
              ),
              child: Row(
                children: [
                  Expanded(child: Text(_pairLeft(pairs[i].text), style: TextStyle(fontSize: 13, color: T.ink))),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Icon(Icons.arrow_forward, size: 14, color: T.faint),
                  ),
                  Expanded(child: Text(_pairRight(pairs[i].text), style: TextStyle(fontSize: 13, color: T.inkSoft))),
                ],
              ),
            ),
          ),
        Text('The student draws each line to the side it belongs to. The pairs above are the key.',
            style: TextStyle(fontSize: 11, color: T.faint, height: 1.4)),
      ],
    );
  }

  Widget _caseParts() {
    final parts = question.subparts;
    if (parts.isEmpty) {
      return Text('No sub-questions yet', style: TextStyle(fontSize: 12.5, color: T.faint));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < parts.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text('${i + 1}. ${parts[i].prompt}',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: T.ink, height: 1.5)),
                    ),
                    const SizedBox(width: 8),
                    Pill(_marksLabel(parts[i].marks), color: T.muted, bg: const Color(0xFFF1F2F6), small: true),
                  ],
                ),
                const SizedBox(height: 6),
                if (parts[i].isChoice)
                  for (var j = 0; j < parts[i].options.length; j++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                        decoration: BoxDecoration(
                          color: parts[i].options[j].isCorrect ? T.greenSoft : Colors.white,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(color: parts[i].options[j].isCorrect ? T.green : T.border),
                        ),
                        child: Row(
                          children: [
                            Text(parts[i].options[j].label,
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: T.muted)),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(parts[i].options[j].text,
                                  style: TextStyle(fontSize: 13, color: T.ink, height: 1.4)),
                            ),
                          ],
                        ),
                      ),
                    )
                else
                  Text('Answered in writing', style: TextStyle(fontSize: 11.5, color: T.faint)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _blankField({required String hint}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: T.border),
      ),
      child: Row(
        children: [
          Expanded(child: Text(hint, style: TextStyle(fontSize: 13, color: T.faint))),
          Container(width: 90, height: 1.5, color: T.border),
        ],
      ),
    );
  }

  Widget _writtenField({required String hint, required int lines}) {
    return Container(
      width: double.infinity,
      height: 26.0 * lines,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: T.border),
      ),
      child: Align(
        alignment: Alignment.topLeft,
        child: Text(hint, style: TextStyle(fontSize: 13, color: T.faint)),
      ),
    );
  }

  // -------------------------------------------------------- answer panel

  /// The key, in one place at the foot of the question. A student sees it only
  /// after answering, so it is labelled that way.
  List<Widget> _answerPanel() {
    final q = question;
    final rows = <Widget>[];

    void line(String label, String value) {
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: T.green, letterSpacing: 0.2)),
            const SizedBox(height: 2),
            Text(value, style: TextStyle(fontSize: 12.5, color: T.inkSoft, height: 1.5)),
          ],
        ),
      ));
    }

    switch (q.type) {
      case 'mcq':
      case 'image':
      case 'tf':
        final right = q.options.where((o) => o.isCorrect).map((o) => o.label).toList();
        if (right.isEmpty) {
          line('Correct answer', 'Not marked yet');
        } else {
          line('Correct answer', right.join(', '));
        }
        break;
      case 'mr':
        final right = q.options.where((o) => o.isCorrect).map((o) => o.label).toList();
        line('Correct answers', right.isEmpty ? 'Not marked yet' : right.join(', '));
        break;
      case 'fill':
        final accepted = (q.modelAnswer ?? '').split(';').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
        line('Accepted answers', accepted.isEmpty ? 'Not written yet' : accepted.join(' · '));
        break;
      case 'short':
        line('Model answer', (q.modelAnswer ?? '').trim().isEmpty ? 'Not written yet' : q.modelAnswer!.trim());
        break;
      case 'essay':
        line('Model answer', (q.modelAnswer ?? '').trim().isEmpty ? 'Not written yet' : q.modelAnswer!.trim());
        if ((q.rubric ?? '').trim().isNotEmpty) line('Marking rubric', q.rubric!.trim());
        break;
      case 'case':
        for (var i = 0; i < q.subparts.length; i++) {
          final s = q.subparts[i];
          final answer = s.isChoice
              ? s.options.where((o) => o.isCorrect).map((o) => '${o.label}. ${o.text}').join(', ')
              : (s.modelAnswer ?? '').trim();
          if (answer.isEmpty) continue;
          line('${i + 1}. ${s.isChoice ? 'Correct choice' : 'Model answer'}', answer);
        }
        break;
      default:
        break;
    }

    if (rows.isEmpty) return const [];
    return [
      const SizedBox(height: 14),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: T.greenSoft,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFCBDCC6)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.check_circle_outline, size: 14, color: T.green),
                const SizedBox(width: 6),
                Text('Answer key',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: T.green)),
              ],
            ),
            const SizedBox(height: 8),
            ...rows,
            if (q.hasExplanation)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('Explanation: ${q.explanation!.trim()}',
                    style: TextStyle(fontSize: 12, color: T.inkSoft, height: 1.5)),
              ),
          ],
        ),
      ),
    ];
  }

  // ------------------------------------------------------------------ OSCE

  Widget _osceBody() {
    final s = station;
    final q = question;
    final head = <String>[
      if (s != null && s.minutes > 0) '${s.minutes} minutes',
      if (q.marks > 0) _marksLabel(q.marks),
      if (s != null && s.venue.trim().isNotEmpty) s.venue.trim(),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Pill.type('osce'),
            const SizedBox(width: 8),
            if ((s?.stationNo ?? '').trim().isNotEmpty)
              Pill('Station ${s!.stationNo.trim()}', color: T.muted, bg: const Color(0xFFF1F2F6), small: true),
          ],
        ),
        if (head.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(head.join(' · '), style: TextStyle(fontSize: 11.5, color: T.faint)),
        ],
        const SizedBox(height: 12),
        if ((s?.objective ?? '').trim().isNotEmpty) ...[
          Text('Objective', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: T.muted)),
          const SizedBox(height: 3),
          Text(s!.objective.trim(), style: TextStyle(fontSize: 13, color: T.inkSoft, height: 1.5)),
          const SizedBox(height: 12),
        ],
        if ((s?.scenario ?? '').trim().isNotEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFFF7F8FC), borderRadius: BorderRadius.circular(10)),
            child: Text(s!.scenario.trim(), style: TextStyle(fontSize: 12.5, height: 1.6, color: T.inkSoft)),
          ),
        if ((s?.opening ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Opening line', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: T.muted)),
          const SizedBox(height: 3),
          Text(s!.opening.trim(), style: TextStyle(fontSize: 13, color: T.ink, height: 1.5)),
        ],
        if (s != null && (s.patientName.trim().isNotEmpty || s.patientAge.trim().isNotEmpty || s.complaint.trim().isNotEmpty)) ...[
          const SizedBox(height: 12),
          Text('Patient', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: T.muted)),
          const SizedBox(height: 3),
          Text(
            [s.patientName, s.patientAge, s.complaint]
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .join(' · '),
            style: TextStyle(fontSize: 13, color: T.ink, height: 1.5),
          ),
        ],
        if ((s?.studentInstructions ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('What the student is told', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: T.muted)),
          const SizedBox(height: 3),
          Text(s!.studentInstructions.trim(), style: TextStyle(fontSize: 13, color: T.ink, height: 1.5)),
        ],
        if ((s?.attachmentName ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.attach_file, size: 14, color: T.muted),
              const SizedBox(width: 6),
              Expanded(child: Text(s!.attachmentName, style: TextStyle(fontSize: 12, color: T.inkSoft))),
            ],
          ),
        ],
        if (s != null && s.checklist.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: T.greenSoft,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFCBDCC6)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Marking checklist',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: T.green)),
                const SizedBox(height: 6),
                for (final item in s.checklist)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: Text(item.text, style: TextStyle(fontSize: 12.5, color: T.inkSoft, height: 1.4))),
                        const SizedBox(width: 8),
                        Text(_marksLabel(item.marks), style: TextStyle(fontSize: 11, color: T.green)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (s == null)
          Text('The station details are still loading.', style: TextStyle(fontSize: 12, color: T.faint)),
      ],
    );
  }

  // --------------------------------------------------------------- helpers

  static String _marksLabel(double marks) =>
      '${marks == marks.roundToDouble() ? marks.toInt() : marks.toStringAsFixed(1)} ${marks == 1 ? 'mark' : 'marks'}';

  static String _pairLeft(String raw) {
    final i = raw.indexOf('=');
    return i < 0 ? raw.trim() : raw.substring(0, i).trim();
  }

  static String _pairRight(String raw) {
    final i = raw.indexOf('=');
    return i < 0 ? '' : raw.substring(i + 1).trim();
  }
}
