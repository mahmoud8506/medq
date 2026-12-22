/// A question as a picture for a Facebook or Instagram post: 1080x1080 for the
/// feed, 1080x1920 for a story. The front asks, the back answers, and a caption
/// file holds the answer as text to paste.
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'models.dart';
import 'ui/save_file.dart';

const _ink = Color(0xFF2B2A26);
const _brown = Color(0xFF8C5A2B);
const _paper = Color(0xFFFBF7F0);
const _muted = Color(0xFF7A7367);

/// One card's worth of pixels.
Future<Uint8List> renderFlashcard({
  required Question question,
  required bool story,
  required bool showAnswer,
  String? footer,
}) async {
  const feedW = 1080.0;
  const feedH = 1080.0;
  const storyH = 1920.0;
  final w = feedW;
  final h = story ? storyH : feedH;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, w, h));

  canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = _paper);
  // A quiet brown band at the top and bottom, the same in every card.
  canvas.drawRect(Rect.fromLTWH(0, 0, w, 12), Paint()..color = _brown);
  canvas.drawRect(Rect.fromLTWH(0, h - 12, w, 12), Paint()..color = _brown);

  final margin = 72.0;
  var y = story ? 150.0 : 90.0;

  void text(String value, {double size = 40, bool bold = false, Color color = _ink, double gap = 22, TextAlign align = TextAlign.left}) {
    if (value.trim().isEmpty) return;
    final painter = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          color: color,
          fontSize: size,
          height: 1.35,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          fontFamily: 'Georgia',
        ),
      ),
      textAlign: align,
      textDirection: TextDirection.ltr,
      maxLines: 40,
    )..layout(maxWidth: w - margin * 2);
    painter.paint(canvas, Offset(margin, y));
    y += painter.height + gap;
  }

  if (showAnswer) {
    text('Answer', size: 34, bold: true, color: _brown, gap: 18);
    final correct = question.options.where((o) => o.isCorrect).map((o) => '${o.label}. ${o.text}').join('\n');
    text(correct.isNotEmpty ? correct : (question.modelAnswer ?? 'See the model answer'), size: 44, bold: true, gap: 26);
    if (question.hasExplanation) {
      text(question.explanation!.trim(), size: 32, color: _muted);
    }
  } else {
    text(question.text.trim(), size: story ? 52 : 46, bold: true, gap: 30);
    for (final o in question.options) {
      text('${o.label}. ${o.text}', size: 36, color: _ink);
    }
    if (question.options.isEmpty && (question.modelAnswer ?? '').isEmpty) {
      text('Answer: ______________________', size: 32, color: _muted);
    }
  }

  if ((footer ?? '').trim().isNotEmpty) {
    final painter = TextPainter(
      text: TextSpan(text: footer!.trim(), style: const TextStyle(color: _muted, fontSize: 26, fontFamily: 'Georgia')),
      textDirection: TextDirection.ltr,
      maxLines: 2,
    )..layout(maxWidth: w - margin * 2);
    painter.paint(canvas, Offset(margin, h - painter.height - 70));
  }

  final picture = recorder.endRecording();
  final image = await picture.toImage(w.toInt(), h.toInt());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

/// Writes the front, the back and the caption, and returns where they went.
Future<List<String>> exportFlashcards(
  Question question, {
  required bool story,
  String? footer,
}) async {
  final size = story ? 'story' : 'post';
  final base = 'MedQ card ${question.code ?? question.id} $size';
  final front = await renderFlashcard(question: question, story: story, showAnswer: false, footer: footer);
  final back = await renderFlashcard(question: question, story: story, showAnswer: true, footer: footer);
  final saved = <String>[];
  saved.add(await saveBytes('$base front.png', front));
  saved.add(await saveBytes('$base back.png', back));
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
  saved.add(await saveBytes('$base caption.txt', Uint8List.fromList(caption.toString().codeUnits)));
  return saved;
}
