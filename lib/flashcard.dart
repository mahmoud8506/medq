/// A question as a picture for a Facebook or Instagram post, in the look he
/// picked: a light card, a teal accent, the options as lettered rows, and the
/// answer on a second image plus a caption file. 1080x1080 for the feed,
/// 1080x1920 for a story.
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'models.dart';
import 'ui/save_file.dart';

const _teal = Color(0xFF0F766E);
const _tealSoft = Color(0xFFDDF1EE);
const _ink = Color(0xFF12211F);
const _inkSoft = Color(0xFF33443F);
const _muted = Color(0xFF6B7C77);
const _paper = Color(0xFFF7FBFA);
const _card = Color(0xFFFFFFFF);
const _line = Color(0xFFDCE7E4);

/// The doctor line is optional and off by default: the card carries only the
/// small MedQ mark unless he switches it on.
const doctorFooter = 'د. محمود أبو العطا · أستاذ أمراض النساء والتوليد';

/// Draws one card. `showAnswer` false is the question image, true the answer.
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
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, w, h));

  // Very light paper, a hint of teal at the top.
  canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = _paper);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, w, h * 0.42),
    Paint()
      ..shader = ui.Gradient.linear(
        Offset(0, 0),
        Offset(0, h * 0.42),
        [const Color(0xFFEAF5F3), _paper],
      ),
  );

  final pill = showAnswer ? 'ANSWER' : (kicker ?? 'QUESTION');
  _drawPill(canvas, pill, Offset(margin, story ? 150 : 90), showAnswer);

  // The card holds the question and its options.
  final cardTop = story ? 250.0 : 170.0;
  final cardLeft = margin;
  final cardWidth = w - margin * 2;
  final cardBottom = h - (story ? 240.0 : 170.0);
  final cardRect = RRect.fromRectAndRadius(
    Rect.fromLTRB(cardLeft, cardTop, cardLeft + cardWidth, cardBottom),
    const Radius.circular(28),
  );
  canvas.drawRRect(cardRect.shift(const Offset(0, 6)), Paint()..color = const Color(0x14000000));
  canvas.drawRRect(cardRect, Paint()..color = _card);
  // The teal accent bar down the left edge of the card.
  canvas.drawRRect(
    RRect.fromRectAndCorners(
      Rect.fromLTRB(cardLeft, cardTop, cardLeft + 10, cardBottom),
      topLeft: const Radius.circular(28),
      bottomLeft: const Radius.circular(28),
    ),
    Paint()..color = showAnswer ? _teal : _teal,
  );

  final textLeft = cardLeft + 46;
  final textWidth = cardWidth - 92;
  var y = cardTop + 44;

  void draw(String value,
      {double size = 40,
      bool bold = false,
      Color color = _ink,
      double gap = 20,
      String? family,
      TextAlign align = TextAlign.left}) {
    if (value.trim().isEmpty) return;
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          color: color,
          fontSize: size,
          height: 1.32,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          fontFamily: family,
        ),
      ),
      textAlign: align,
      textDirection: TextDirection.ltr,
      maxLines: 30,
    )..layout(maxWidth: textWidth);
    painter.paint(canvas, Offset(textLeft, y));
    y += painter.height + gap;
  }

  if (showAnswer) {
    final correct = question.options.where((o) => o.isCorrect).toList();
    if (correct.isNotEmpty) {
      draw('${correct.first.label}. ${correct.first.text}', size: 46, bold: true, color: _teal, gap: 24);
    } else if ((question.modelAnswer ?? '').trim().isNotEmpty) {
      draw(question.modelAnswer!.trim(), size: 40, bold: true, color: _teal, gap: 24);
    }
    if (question.hasExplanation) {
      draw(question.explanation!.trim(), size: 30, color: _inkSoft);
    }
    // The rest of the options, quiet, so the answer reads in context.
    for (final o in question.options.where((o) => !o.isCorrect)) {
      draw('${o.label}. ${o.text}', size: 28, color: _muted, gap: 12);
    }
  } else {
    draw(question.text.trim(), size: story ? 52 : 44, bold: true, gap: 30);
    var first = true;
    for (final o in question.options) {
      if (!first) {
        y += 6;
        canvas.drawRect(Rect.fromLTWH(textLeft, y - 12, textWidth, 1), Paint()..color = _line);
        y += 10;
      }
      first = false;
      draw('${o.label}.  ${o.text}', size: story ? 36 : 34, color: _inkSoft, gap: 10);
    }
    if (question.options.isEmpty) {
      draw('Answer: ______________________________', size: 30, color: _muted);
    }
  }

  // Footer: the MedQ mark, and the doctor line when it is switched on.
  final footerY = h - (story ? 150.0 : 96.0);
  canvas.drawRect(Rect.fromLTWH(margin, footerY - 24, w - margin * 2, 1), Paint()..color = _line);
  final mark = TextPainter(
    text: const TextSpan(
      text: 'MedQ',
      style: TextStyle(color: _teal, fontSize: 26, fontWeight: FontWeight.w700, fontFamily: 'Georgia'),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  mark.paint(canvas, Offset(margin, footerY));
  if ((footer ?? '').trim().isNotEmpty) {
    final line = TextPainter(
      text: TextSpan(text: footer!.trim(), style: const TextStyle(color: _muted, fontSize: 24, height: 1.3)),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.right,
      maxLines: 2,
    )..layout(maxWidth: w - margin * 2 - 160);
    line.paint(canvas, Offset(w - margin - line.width, footerY + 2));
  }

  final picture = recorder.endRecording();
  final image = await picture.toImage(w.toInt(), h.toInt());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

void _drawPill(Canvas canvas, String label, Offset at, bool answer) {
  final painter = TextPainter(
    text: TextSpan(
      text: label,
      style: TextStyle(
        color: answer ? Colors.white : _teal,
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
  canvas.drawRRect(rect, Paint()..color = answer ? _teal : _tealSoft);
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
