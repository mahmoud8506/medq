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
import 'ui/save_file.dart';

/// The doctor line is optional and off by default: the card carries only the
/// small MedQ mark unless he switches it on.
const doctorFooter = 'د. محمود أبو العطا · أستاذ أمراض النساء والتوليد';

// The card is pinned to the teal look he approved, not to the app theme: a post
// made while Sand is chosen must still come out teal.
const _accent = Color(0xFF0F766E);
const _accentSoft = Color(0xFFDDF1EE);
const _ink = Color(0xFF12211F);
const _inkSoft = Color(0xFF33443F);
const _muted = Color(0xFF6B7C77);
const _paper = Color(0xFFF7FBFA);
const _cardWhite = Color(0xFFFFFFFF);
const _line = Color(0xFFDCE7E4);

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
  const accent = _accent;
  const accentSoft = _accentSoft;

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, w, h));

  // Paper, with a hint of the accent at the top.
  canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = _paper);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, w, h * 0.42),
    Paint()
      ..shader = ui.Gradient.linear(Offset(0, 0), Offset(0, h * 0.42), [accentSoft, _paper]),
  );

  _drawPill(canvas, showAnswer ? 'ANSWER' : (kicker ?? 'QUESTION'), Offset(margin, story ? 130 : 78), accent, accentSoft, showAnswer);

  final cardTop = story ? 226.0 : 154.0;
  final cardLeft = margin;
  final cardWidth = w - margin * 2;
  final left = cardLeft + 46;
  final width = cardWidth - 92;
  final rowHeight = story ? 96.0 : 84.0;
  final maxCardBottom = h - (story ? 190.0 : 130.0);

  // The question text, the same size and the same place on both images.
  var questionSize = story ? 50.0 : 42.0;
  final questionPainter = TextPainter(
    text: TextSpan(
      text: question.text.trim(),
      style: TextStyle(color: _ink, fontSize: questionSize, height: 1.3, fontWeight: FontWeight.w700),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 6,
  );
  // Shrink the question until it and its options fit the card.
  double contentHeight() =>
      40 + questionPainter.height + 20 + question.options.length * (rowHeight + 12) + 24;
  while (true) {
    questionPainter.text = TextSpan(
      text: question.text.trim(),
      style: TextStyle(color: _ink, fontSize: questionSize, height: 1.3, fontWeight: FontWeight.w700),
    );
    questionPainter.layout(maxWidth: width);
    if (cardTop + contentHeight() <= maxCardBottom || questionSize <= 26) break;
    questionSize -= 2;
  }
  // The card hugs its content, so the options sit right under the question and
  // the two images of a pair are the same height.
  final cardBottom = (cardTop + contentHeight()).clamp(cardTop + 240, maxCardBottom);
  final cardRect = RRect.fromRectAndRadius(
    Rect.fromLTRB(cardLeft, cardTop, cardLeft + cardWidth, cardBottom),
    const Radius.circular(28),
  );
  canvas.drawRRect(cardRect.shift(const Offset(0, 8)), Paint()..color = const Color(0x14000000));
  canvas.drawRRect(cardRect, Paint()..color = _cardWhite);
  canvas.drawRRect(
    RRect.fromRectAndCorners(
      Rect.fromLTRB(cardLeft, cardTop, cardLeft + 10, cardBottom),
      topLeft: const Radius.circular(28),
      bottomLeft: const Radius.circular(28),
    ),
    Paint()..color = accent,
  );

  var y = cardTop + 40;
  questionPainter.paint(canvas, Offset(left, y));
  y += questionPainter.height + 20;

  // The options: identical rows in both images, only the correct one changes.
  for (final o in question.options) {
    final right = showAnswer && o.isCorrect;
    final rowRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, y, width, rowHeight),
      const Radius.circular(16),
    );
    canvas.drawRRect(rowRect, Paint()..color = right ? accent : _cardWhite);
    if (!right) {
      canvas.drawRRect(
        rowRect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = _line,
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
          color: right ? Colors.white : _inkSoft,
          fontSize: story ? 32 : 29,
          height: 1.25,
          fontWeight: right ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '…',
    )..layout(maxWidth: width - 90 - (right ? 62 : 0));
    textPainter.paint(canvas, Offset(left + 72, y + (rowHeight - textPainter.height) / 2));

    if (right) {
      final tick = TextPainter(
        text: const TextSpan(text: '✓', style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w700)),
        textDirection: TextDirection.ltr,
      )..layout();
      tick.paint(canvas, Offset(left + width - 50, y + (rowHeight - tick.height) / 2));
    }
    y += rowHeight + 12;
  }

  // Footer: only the small MedQ mark, as he asked.
  final footerY = h - (story ? 120.0 : 78.0);
  canvas.drawRect(Rect.fromLTWH(margin, footerY - 22, w - margin * 2, 1), Paint()..color = _line);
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
      text: TextSpan(text: footer!.trim(), style: TextStyle(color: _muted, fontSize: 22, height: 1.3)),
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
