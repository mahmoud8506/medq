/// A question as a picture for a Facebook or Instagram post, in the look he
/// picked: a light card, the theme accent, the options as lettered rows, and
/// the answer on a second image where the right row is filled and ticked.
/// 1080x1080 for the feed, 1080x1920 for a story. The two images are drawn with
/// the same measurements, so they line up when swiped in a carousel.
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'models.dart';
import 'theme.dart';
import 'ui/save_file.dart';

/// The doctor line is optional and off by default: the card carries only the
/// small MedQ mark unless he switches it on.
const doctorFooter = 'د. محمود أبو العطا · أستاذ أمراض النساء والتوليد';

/// Draws one card. `showAnswer` false is the question image, true the answer
/// image with the correct option filled and ticked.
Future<Uint8List> renderFlashcard({
  required Question question,
  required bool story,
  required bool showAnswer,
  String? footer,
  String? kicker,
}) async {
  final w = 1080.0;
  final h = story ? 1920.0 : 1080.0;
  final margin = 72.0;
  final accent = T.indigo;
  final accentSoft = T.indigoSoft;

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, w, h));

  // Paper, with a hint of the accent at the top.
  canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = T.canvas);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, w, h * 0.42),
    Paint()
      ..shader = ui.Gradient.linear(Offset(0, 0), Offset(0, h * 0.42), [accentSoft, T.canvas]),
  );

  _drawPill(canvas, showAnswer ? 'ANSWER' : (kicker ?? 'QUESTION'), Offset(margin, story ? 130 : 78), accent, accentSoft, showAnswer);

  // The card, at the same place on both images.
  final cardTop = story ? 226.0 : 154.0;
  final cardLeft = margin;
  final cardWidth = w - margin * 2;
  final cardBottom = h - (story ? 190.0 : 130.0);
  final cardRect = RRect.fromRectAndRadius(
    Rect.fromLTRB(cardLeft, cardTop, cardLeft + cardWidth, cardBottom),
    const Radius.circular(28),
  );
  canvas.drawRRect(cardRect.shift(const Offset(0, 8)), Paint()..color = const Color(0x14000000));
  canvas.drawRRect(cardRect, Paint()..color = T.card);
  canvas.drawRRect(
    RRect.fromRectAndCorners(
      Rect.fromLTRB(cardLeft, cardTop, cardLeft + 10, cardBottom),
      topLeft: const Radius.circular(28),
      bottomLeft: const Radius.circular(28),
    ),
    Paint()..color = accent,
  );

  final left = cardLeft + 46;
  final width = cardWidth - 92;

  // The question text, the same size and the same place on both images.
  var questionSize = story ? 50.0 : 42.0;
  final questionPainter = TextPainter(
    text: TextSpan(
      text: question.text.trim(),
      style: TextStyle(color: T.ink, fontSize: questionSize, height: 1.3, fontWeight: FontWeight.w700),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 6,
  );
  // Shrink the question until it and its options fit the card.
  var y = cardTop + 40;
  while (true) {
    questionPainter.text = TextSpan(
      text: question.text.trim(),
      style: TextStyle(color: T.ink, fontSize: questionSize, height: 1.3, fontWeight: FontWeight.w700),
    );
    questionPainter.layout(maxWidth: width);
    final rowsHeight = question.options.length * (story ? 108.0 : 96.0);
    if (y + questionPainter.height + 28 + rowsHeight < cardBottom - 20 || questionSize <= 26) break;
    questionSize -= 2;
  }
  questionPainter.paint(canvas, Offset(left, y));
  y += questionPainter.height + 28;

  // The options: identical rows in both images, only the correct one changes.
  final rowHeight = story ? 96.0 : 84.0;
  for (final o in question.options) {
    final right = showAnswer && o.isCorrect;
    final rowRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, y, width, rowHeight),
      const Radius.circular(16),
    );
    canvas.drawRRect(rowRect, Paint()..color = right ? accent : T.card);
    if (!right) {
      canvas.drawRRect(
        rowRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = T.border,
      );
    }
    // The letter badge.
    final badgeRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(left + 14, y + (rowHeight - 44) / 2, 44, 44),
      const Radius.circular(11),
    );
    canvas.drawRRect(badgeRect, Paint()..color = right ? Colors.white.withValues(alpha: 0.22) : accentSoft);
    final letter = TextPainter(
      text: TextSpan(
        text: o.label,
        style: TextStyle(
          color: right ? Colors.white : accent,
          fontSize: 24,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    letter.paint(canvas, Offset(left + 14 + (44 - letter.width) / 2, y + (rowHeight - letter.height) / 2));

    // The option text.
    final textPainter = TextPainter(
      text: TextSpan(
        text: o.text,
        style: TextStyle(
          color: right ? Colors.white : T.inkSoft,
          fontSize: story ? 32 : 29,
          height: 1.25,
          fontWeight: right ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: width - 90 - (right ? 56 : 0));
    textPainter.paint(canvas, Offset(left + 72, y + (rowHeight - textPainter.height) / 2));

    if (right) {
      final tick = TextPainter(
        text: const TextSpan(text: '✓', style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w700)),
        textDirection: TextDirection.ltr,
      )..layout();
      tick.paint(canvas, Offset(left + width - 46, y + (rowHeight - tick.height) / 2));
    }
    y += rowHeight + 12;
  }

  // Footer: only the small MedQ mark, as he asked.
  final footerY = h - (story ? 120.0 : 78.0);
  canvas.drawRect(Rect.fromLTWH(margin, footerY - 22, w - margin * 2, 1), Paint()..color = T.border);
  final mark = TextPainter(
    text: TextSpan(
      text: 'MedQ',
      style: TextStyle(color: accent, fontSize: 26, fontWeight: FontWeight.w700, fontFamily: 'Georgia'),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  mark.paint(canvas, Offset(margin, footerY));
  if ((footer ?? '').trim().isNotEmpty) {
    final line = TextPainter(
      text: TextSpan(text: footer!.trim(), style: TextStyle(color: T.muted, fontSize: 22, height: 1.3)),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.right,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: w - margin * 2 - 150);
    line.paint(canvas, Offset(w - margin - line.width, footerY + 4));
  }

  final picture = recorder.endRecording();
  final image = await picture.toImage(w.toInt(), h.toInt());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

void _drawPill(Canvas canvas, String label, Offset at, Color accent, Color accentSoft, bool answer) {
  final painter = TextPainter(
    text: TextSpan(
      text: label,
      style: TextStyle(
        color: answer ? Colors.white : accent,
        fontSize: 24,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.6,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final rect = RRect.fromRectAndRadius(
    Rect.fromLTWH(at.dx, at.dy, painter.width + 44, painter.height + 22),
    const Radius.circular(24),
  );
  canvas.drawRRect(rect, Paint()..color = answer ? accent : accentSoft);
  painter.paint(canvas, Offset(at.dx + 22, at.dy + 11));
}

/// Writes the question image, the answer image and the caption, and says where
/// each one went.
Future<List<String>> exportFlashcards(
  Question question, {
  required bool story,
  String? footer,
  String? kicker,
}) async {
  final size = story ? 'story' : 'post';
  final base = 'MedQ card ${question.code ?? question.id} $size';
  final folders = ['Social posts'];
  final front = await renderFlashcard(question: question, story: story, showAnswer: false, footer: footer, kicker: kicker);
  final back = await renderFlashcard(question: question, story: story, showAnswer: true, footer: footer, kicker: kicker);
  final saved = <String>[];
  saved.add(await saveBytes('$base question.png', front, folders: folders));
  saved.add(await saveBytes('$base answer.png', back, folders: folders));

  final correct = question.options.where((o) => o.isCorrect).map((o) => '${o.label}. ${o.text}').join('\n');
  final caption = StringBuffer()
    ..writeln(question.text.trim())
    ..writeln()
    ..writeln([for (final o in question.options) '${o.label}. ${o.text}'].join('\n'))
    ..writeln()
    ..writeln('Answer: ${correct.isEmpty ? (question.modelAnswer ?? '-') : correct}');
  if (question.hasExplanation) {
    caption.writeln();
    caption.writeln(question.explanation!.trim());
  }
  if ((footer ?? '').trim().isNotEmpty) {
    caption.writeln();
    caption.writeln(footer!.trim());
  }
  saved.add(await saveBytes('$base caption.txt', Uint8List.fromList(caption.toString().codeUnits), folders: folders));
  return saved;
}
