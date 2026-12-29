/// Questions as a teaching deck: the question and its options on one slide,
/// the answer on the next one and in the speaker notes.
library;

import 'dart:typed_data';

import 'models.dart';
import 'pptx.dart';
import 'ui/save_file.dart';

/// Builds the slides for a set of questions and saves the .pptx, returning
/// where it went.
Future<String> exportQuestionsToSlides(
  List<Question> questions, {
  required String fileName,
  List<String> header = const [],
  List<String> folders = const [],
}) async {
  final slides = <SlideText>[];
  final deckName = header.isEmpty ? 'MedQ' : header.first;
  if (header.isNotEmpty) {
    slides.add(SlideText(
      title: header.first,
      lines: header.skip(1).toList(),
      notes: header.join('\n'),
      kind: 'cover',
      kicker: 'MedQ · teaching deck',
      footer: deckName,
      bullets: false,
    ));
  }
  for (var i = 0; i < questions.length; i++) {
    final q = questions[i];
    final number = i + 1;
    // The question itself is the slide title, so the body carries the stem it
    // belongs to, then the options, then the sub-questions with their marks.
    final lines = <String>[
      if ((q.caseText ?? '').trim().isNotEmpty) q.caseText!.trim(),
      for (final o in q.options) '${o.label}. ${o.text}',
      for (var s = 0; s < q.subparts.length; s++)
        '${s + 1}) ${q.subparts[s].prompt}  (${q.subparts[s].marks.toStringAsFixed(0)})',
    ];
    final answer = _answerLine(q);
    slides.add(SlideText(
      title: q.text.trim().isEmpty ? 'Q$number · ${q.typeLabel}' : q.text.trim(),
      lines: lines,
      notes: 'Answer: $answer${q.hasExplanation ? '\n\n${q.explanation}' : ''}',
      kind: 'question',
      kicker: 'Question $number of ${questions.length} · ${q.typeLabel}',
      footer: deckName,
      bullets: false,
    ));
    slides.add(SlideText(
      title: 'Answer · Q$number',
      lines: [
        answer,
        if (q.hasExplanation) '',
        if (q.hasExplanation) q.explanation!.trim(),
      ],
      notes: 'Answer: $answer',
      kind: 'answer',
      kicker: 'Answer',
      footer: deckName,
      bullets: false,
    ));
  }
  final bytes = buildPptx(slides: slides);
  return saveBytes(fileName, Uint8List.fromList(bytes), folders: folders);
}

String _answerLine(Question q) {
  final correct = q.options.where((o) => o.isCorrect).map((o) => '${o.label}. ${o.text}').join(', ');
  if (correct.isNotEmpty) return correct;
  if ((q.modelAnswer ?? '').trim().isNotEmpty) return q.modelAnswer!.trim();
  if (q.subparts.isNotEmpty) {
    return q.subparts
        .asMap()
        .entries
        .map((e) => '${e.key + 1}) ${e.value.modelAnswer ?? 'see the rubric'}')
        .join('\n');
  }
  return 'See the rubric';
}
