import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../chapter_markup.dart';
import '../chapter_text.dart';
import '../db/dao.dart';
import '../docx.dart';
import '../models.dart';
import '../pdf.dart';
import '../pptx.dart';
import '../state.dart';
import '../theme.dart';
import 'medq_dialog.dart';
import 'save_file.dart';

/// One chapter ready to export: its text, its pictures, its tables and the
/// practice questions that close it.
class ChapterPack {
  final Topic topic;
  final String? body;
  final List<Uint8List> images;
  final List<String> imageTitles;
  final List<ChapterTable> tables;
  final List<Question> questions;

  const ChapterPack({
    required this.topic,
    this.body,
    this.images = const [],
    this.imageTitles = const [],
    this.tables = const [],
    this.questions = const [],
  });
}

Future<ChapterPack> loadChapterPack(Topic topic) async {
  final images = <Uint8List>[];
  final titles = <String>[];
  for (final m in await Dao.topicImages(topic.id)) {
    final bytes = await Dao.materialBytes(m.id);
    if (bytes != null && bytes.isNotEmpty) {
      images.add(Uint8List.fromList(bytes));
      titles.add(m.title);
    }
  }
  final questions = <Question>[];
  for (final q in await Dao.questions(QuestionFilter(topicId: topic.id, limit: 200))) {
    final full = await Dao.question(q.id);
    questions.add(full ?? q);
  }
  return ChapterPack(
    topic: topic,
    body: topic.body,
    images: images,
    imageTitles: titles,
    tables: await Dao.chapterTables(topic.id),
    questions: questions,
  );
}

List<String> _exportFolders(String kind) => [
      AppState.I.currentTerm?.name ?? 'Semester',
      'Book',
      kind,
    ];

String _answerLine(Question q) {
  final correct = q.options.where((o) => o.isCorrect).map((o) => '${o.label}. ${o.text}').join(', ');
  if (correct.isNotEmpty) return correct;
  if ((q.modelAnswer ?? '').trim().isNotEmpty) return q.modelAnswer!.trim();
  return 'See the rubric';
}

// ------------------------------------------------------------------------ PDF

/// One chapter written into an existing PDF document, for the whole-book file.
void _pdfChapterBody(PdfDoc doc, ChapterPack pack) {
  doc.heading(pack.topic.name, size: 15);
  doc.space(4);
  final body = (pack.body ?? '').trim();
  for (final b in chapterBlocks(body)) {
    if (b.table != null) {
      final rows = b.table!;
      final cols = rows.map((r) => r.length).reduce((a, c) => a > c ? a : c);
      final head = [
        for (var c = 0; c < cols; c++) c < rows.first.length ? rows.first[c] : ''
      ];
      final rest = [
        for (final r in rows.skip(1))
          [for (var c = 0; c < cols; c++) c < r.length ? r[c] : '']
      ];
      doc.table(head, rest, flex: [for (final _ in head) 1]);
      doc.space(6);
    } else if (b.heading) {
      doc.heading(plainText(b.text), size: 12);
    } else if (b.bullet || b.number != null) {
      doc.text(plainLine(b), size: 10);
    } else if (b.note) {
      doc.text('Note: ${plainText(b.text)}', size: 9.5);
    } else {
      for (final sentence in splitSentences(b.text)) {
        doc.text(plainText(sentence), size: 10.5);
      }
    }
  }
  for (final img in pack.images) {
    doc.image(img, width: 420);
  }
  for (final t in pack.tables) {
    doc.space(4);
    if (t.title.trim().isNotEmpty) doc.heading(t.title, size: 11);
    doc.table(t.columns, t.rows, flex: [for (final _ in t.columns) 1]);
    doc.space(6);
  }
  doc.space(8);
}

Future<Uint8List> _chapterPdfBytes(ChapterPack pack, {String? book}) async {
  final doc = PdfDoc(title: '${book ?? ''} ${pack.topic.name}'.trim());
  doc.heading(pack.topic.name, size: 17);
  if ((book ?? '').isNotEmpty) doc.text(book!, size: 9);
  doc.space(8);
  final body = (pack.body ?? '').trim();
  if (body.isNotEmpty) {
    for (final b in chapterBlocks(body)) {
      if (b.table != null) {
        final rows = b.table!;
        final cols = rows.map((r) => r.length).reduce((a, c) => a > c ? a : c);
        final head = [
          for (var c = 0; c < cols; c++) c < rows.first.length ? rows.first[c] : ''
        ];
        final rest = [
          for (final r in rows.skip(1))
            [for (var c = 0; c < cols; c++) c < r.length ? r[c] : '']
        ];
        doc.table(head, rest, flex: [for (final _ in head) 1]);
        doc.space(6);
      } else if (b.heading) {
        doc.heading(plainText(b.text), size: 12.5);
      } else if (b.bullet) {
        doc.text(plainLine(b), size: 10.5);
      } else {
        for (final sentence in splitSentences(b.text)) {
          doc.text(plainText(sentence), size: 10.5);
        }
      }
    }
    doc.space(6);
  }
  for (final img in pack.images) {
    doc.image(img, width: 420);
  }
  for (final t in pack.tables) {
    doc.space(4);
    if (t.title.trim().isNotEmpty) doc.heading(t.title, size: 11);
    doc.table(t.columns, t.rows, flex: [for (final _ in t.columns) 1]);
    doc.space(6);
  }
  if (pack.questions.isNotEmpty) {
    doc.heading('Practice questions', size: 13);
    for (var i = 0; i < pack.questions.length; i++) {
      final q = pack.questions[i];
      doc.heading('${i + 1}. ${q.text}', size: 11);
      for (final o in q.options) {
        doc.text('${o.label}. ${o.text}${o.isCorrect ? '   ✓' : ''}', size: 9.5);
      }
      if ((q.explanation ?? '').trim().isNotEmpty) {
        doc.text('Explanation: ${q.explanation!.trim()}', size: 9);
      }
      doc.space(7);
    }
  }
  return doc.build();
}

Future<String> _chapterPdf(ChapterPack pack, {String? book, String? fileName}) async {
  final doc = PdfDoc(title: '${book ?? ''} ${pack.topic.name}'.trim());
  doc.heading(pack.topic.name, size: 17);
  if ((book ?? '').isNotEmpty) doc.text(book!, size: 9);
  doc.space(8);
  final body = (pack.body ?? '').trim();
  if (body.isNotEmpty) {
    // The chapter's own formatting travels with the text: a heading stays a
    // heading, a bullet stays a bullet.
    for (final b in chapterBlocks(body)) {
      if (b.heading) {
        doc.heading(plainText(b.text), size: 12.5);
      } else if (b.bullet) {
        doc.text(plainLine(b), size: 10.5);
      } else {
        for (final sentence in splitSentences(b.text)) {
          doc.text(plainText(sentence), size: 10.5);
        }
      }
    }
    doc.space(6);
  }
  for (final img in pack.images) {
    doc.image(img, width: 420);
  }
  for (final t in pack.tables) {
    doc.space(4);
    if (t.title.trim().isNotEmpty) doc.heading(t.title, size: 11);
    doc.table(t.columns, t.rows,
        flex: [for (final _ in t.columns) 1]);
    doc.space(6);
  }
  if (pack.questions.isNotEmpty) {
    doc.space(6);
    doc.heading('Practice questions', size: 13);
    doc.space(4);
    for (var i = 0; i < pack.questions.length; i++) {
      final q = pack.questions[i];
      doc.heading('${i + 1}. ${q.text}', size: 11);
      for (final o in q.options) {
        doc.text('${o.label}. ${o.text}${o.isCorrect ? '   ✓' : ''}', size: 10);
      }
      if ((q.explanation ?? '').trim().isNotEmpty) {
        doc.text('Explanation: ${q.explanation!.trim()}', size: 9);
      }
      doc.space(7);
    }
  }
  final bytes = await doc.build();
  return saveBytes(fileName ?? '${pack.topic.name}.pdf', bytes, folders: _exportFolders('Chapters'));
}

// ----------------------------------------------------------------------- Word

List<Object> _chapterBlocks(ChapterPack pack, {bool first = false}) {
  final blocks = <Object>[
    DocBlock(pack.topic.name, bold: true, size: 32, spaceAfter: 120),
  ];
  final body = (pack.body ?? '').trim();
  if (body.isNotEmpty) {
    for (final b in chapterBlocks(body)) {
      if (b.table != null) {
        final rows = b.table!;
        final cols = rows.map((r) => r.length).reduce((a, c) => a > c ? a : c);
        final head = [
          for (var c = 0; c < cols; c++) c < rows.first.length ? rows.first[c] : ''
        ];
        final rest = [
          for (final r in rows.skip(1))
            [for (var c = 0; c < cols; c++) c < r.length ? r[c] : '']
        ];
        blocks.add(DocTable(head, rest));
      } else if (b.heading) {
        blocks.add(DocBlock(plainText(b.text), bold: true, size: 26, spaceAfter: 80));
      } else if (b.bullet) {
        blocks.add(DocBlock(plainLine(b), size: 22, spaceAfter: 40));
      } else {
        for (final sentence in splitSentences(b.text)) {
          blocks.add(DocBlock(plainText(sentence), size: 22, spaceAfter: 60));
        }
        blocks.add(const DocBlock('', spaceAfter: 60));
      }
    }
  }
  for (final t in pack.tables) {
    if (t.title.trim().isNotEmpty) {
      blocks.add(DocBlock(t.title, bold: true, size: 22, spaceAfter: 60));
    }
    blocks.add(DocTable(t.columns, t.rows));
  }
  if (pack.questions.isNotEmpty) {
    blocks.add(DocBlock('Practice questions', bold: true, size: 26, spaceAfter: 100));
    for (var i = 0; i < pack.questions.length; i++) {
      final q = pack.questions[i];
      blocks.add(DocBlock('${i + 1}. ${q.text}', bold: true, size: 22, spaceAfter: 60));
      for (final o in q.options) {
        blocks.add(DocBlock('${o.label}. ${o.text}${o.isCorrect ? '   ✓' : ''}', size: 21, spaceAfter: 40));
      }
      if ((q.explanation ?? '').trim().isNotEmpty) {
        blocks.add(DocBlock('Explanation: ${q.explanation!.trim()}', size: 20, spaceAfter: 60));
      }
      blocks.add(const DocBlock('', spaceAfter: 80));
    }
  }
  return blocks;
}

// ------------------------------------------------------------------ PowerPoint

List<SlideText> _chapterSlides(ChapterPack pack, {String? book, String kicker = ''}) {
  final slides = <SlideText>[];
  final footer = book ?? 'MedQ';
  final body = (pack.body ?? '').trim();
  final paras = body.isEmpty
      ? <String>[]
      : body
          .split(RegExp(r'\n\s*\n'))
          .map((p) => p.trim())
          .where((p) => p.isNotEmpty)
          .toList();

  // Cover: the chapter, its book and what is inside it.
  slides.add(SlideText(
    title: pack.topic.name,
    lines: [
      if ((book ?? '').isNotEmpty) book!,
      '${paras.length} sections'
          '${pack.images.isNotEmpty ? ' · ${pack.images.length} pictures' : ''}'
          '${pack.tables.isNotEmpty ? ' · ${pack.tables.length} tables' : ''}'
          '${pack.questions.isNotEmpty ? ' · ${pack.questions.length} questions' : ''}',
    ],
    notes: body,
    kind: 'cover',
    kicker: kicker.isEmpty ? 'MedQ · chapter' : kicker,
    footer: footer,
  ));

  // One idea per slide: a heading taken from the paragraph, then its lines.
  for (final para in paras) {
    final sentences = para
        .split(RegExp(r'(?<=[.!?])\s+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (sentences.isEmpty) continue;
    final heading = sentences.first.length <= 64
        ? sentences.first
        : '${sentences.first.substring(0, 61).trimRight()}…';
    final rest = sentences.length > 1 ? sentences.sublist(1) : <String>[];
    slides.add(SlideText(
      title: heading,
      lines: rest,
      notes: para,
      kind: 'question',
      kicker: pack.topic.name,
      footer: footer,
    ));
  }

  for (var i = 0; i < pack.images.length; i++) {
    slides.add(SlideText(
      title: 'Figure ${i + 1}',
      lines: const [],
      notes: '',
      kind: 'image',
      kicker: pack.topic.name,
      footer: footer,
      image: pack.images[i],
      caption: i < pack.imageTitles.length ? pack.imageTitles[i] : '',
    ));
  }

  for (final t in pack.tables) {
    slides.add(SlideText(
      title: t.title.trim().isEmpty ? 'Table' : t.title,
      lines: [
        t.columns.join('   ·   '),
        '',
        for (final r in t.rows) r.join('   ·   '),
      ],
      notes: '',
      kind: 'question',
      kicker: pack.topic.name,
      footer: footer,
    ));
  }

  for (var i = 0; i < pack.questions.length; i++) {
    final q = pack.questions[i];
    slides.add(SlideText(
      title: q.text,
      lines: [for (final o in q.options) '${o.label}. ${o.text}'],
      notes: 'Answer: ${_answerLine(q)}',
      kind: 'question',
      kicker: 'Question ${i + 1} of ${pack.questions.length}',
      footer: footer,
    ));
    slides.add(SlideText(
      title: 'Answer · Q${i + 1}',
      lines: [
        _answerLine(q),
        if ((q.explanation ?? '').trim().isNotEmpty) '',
        if ((q.explanation ?? '').trim().isNotEmpty) q.explanation!.trim(),
      ],
      notes: 'Answer: ${_answerLine(q)}',
      kind: 'answer',
      kicker: 'Answer',
      footer: footer,
    ));
  }

  slides.add(SlideText(
    title: pack.topic.name,
    lines: [
      if ((book ?? '').isNotEmpty) book!,
      'End of the chapter',
      if (pack.questions.isNotEmpty)
        '${pack.questions.length} practice questions close this chapter in MedQ',
    ],
    notes: '',
    kind: 'cover',
    kicker: 'MedQ · chapter',
    footer: footer,
  ));
  return slides;
}

// ------------------------------------------------------------------- menus

Future<void> exportChapterSheet(BuildContext context,
    {required Module? book, required Topic topic}) async {
  final choice = await _formatSheet(
    context,
    title: 'Export this chapter',
    subtitle:
        '${topic.name} · text, pictures, tables and the practice questions',
  );
  if (choice == null) return;
  final pack = await loadChapterPack(topic);
  try {
    switch (choice) {
      case 'pdf':
        final where = await _chapterPdf(pack, book: book?.name);
        _say(context, 'PDF saved to $where');
      case 'docx':
        final bytes = buildDocx(_chapterBlocks(pack));
        final where = await saveBytes('${book?.code ?? 'MedQ'} ${topic.name}.docx', bytes,
            folders: _exportFolders('Chapters'));
        _say(context, 'Word saved to $where');
      case 'pptx':
        final bytes = buildPptx(slides: _chapterSlides(pack, book: book?.name));
        final where = await saveBytes('${book?.code ?? 'MedQ'} ${topic.name}.pptx', bytes,
            folders: _exportFolders('Chapters'));
        _say(context, 'Slides saved to $where');
      case 'print':
        final bytes = await _chapterPdfBytes(pack, book: book?.name);
        await Printing.layoutPdf(
            name: '${book?.code ?? 'MedQ'} ${topic.name}',
            onLayout: (_) async => bytes);
    }
  } catch (e) {
    _say(context, 'Could not export the chapter: $e', error: true);
  }
}

Future<void> exportBookSheet(BuildContext context, {required Module book}) async {
  final topics = await Dao.topics(book.id);
  // The page that asked for the export can be gone by now; a disposed context
  // throws if it is read again.
  if (!context.mounted) return;
  if (topics.isEmpty) {
    _say(context, 'This book has no chapters yet.', error: true);
    return;
  }
  final choice = await _formatSheet(
    context,
    title: 'Export the whole book',
    subtitle:
        '${book.name} · ${topics.length} chapters in order, each with its pictures, tables and questions',
  );
  if (choice == null) return;
  try {
    final packs = <ChapterPack>[];
    for (final t in topics) {
      packs.add(await loadChapterPack(t));
    }
    switch (choice) {
      case 'pdf':
      case 'print':
        final doc = PdfDoc(title: book.name);
        doc.heading(book.name, size: 22);
        doc.text('${book.code} · ${topics.length} chapters', size: 10);
        doc.space(10);
        for (var i = 0; i < packs.length; i++) {
          doc.text('${i + 1}. ${packs[i].topic.name}', size: 10.5);
        }
        for (final pack in packs) {
          doc.pageBreak();
          doc.heading(pack.topic.name, size: 17);
          doc.space(6);
          final body = (pack.body ?? '').trim();
          if (body.isNotEmpty) {
            for (final para in body.split(RegExp(r'\n\s*\n'))) {
              for (final sentence in splitSentences(para.trim())) {
                doc.text(sentence, size: 10.5);
              }
              doc.space(6);
            }
          }
          for (final img in pack.images) {
            doc.image(img, width: 420);
          }
          for (final t in pack.tables) {
            if (t.title.trim().isNotEmpty) doc.heading(t.title, size: 11);
            doc.table(t.columns, t.rows, flex: [for (final _ in t.columns) 1]);
            doc.space(6);
          }
          if (pack.questions.isNotEmpty) {
            doc.heading('Practice questions', size: 12);
            doc.space(3);
            for (var i = 0; i < pack.questions.length; i++) {
              final q = pack.questions[i];
              doc.heading('${i + 1}. ${q.text}', size: 10.5);
              for (final o in q.options) {
                doc.text('${o.label}. ${o.text}${o.isCorrect ? '   ✓' : ''}', size: 9.5);
              }
              doc.space(5);
            }
          }
        }
        final bytes = await doc.build();
        if (choice == 'print') {
          await Printing.layoutPdf(
              name: '${book.code} ${book.name}',
              onLayout: (_) async => bytes);
          break;
        }
        final where = await saveBytes('${book.code} ${book.name}.pdf', bytes,
            folders: _exportFolders('Books'));
        _say(context, 'Book PDF saved to $where');
      case 'both':
        final doc = PdfDoc(title: book.name);
        doc.heading(book.name, size: 22);
        doc.text('${book.code} · ${topics.length} chapters', size: 10);
        doc.space(10);
        for (var i = 0; i < packs.length; i++) {
          doc.text('${i + 1}. ${packs[i].topic.name}', size: 10.5);
        }
        for (final pack in packs) {
          doc.pageBreak();
          _pdfChapterBody(doc, pack);
        }
        final pdfBytes = await doc.build();
        final pdfWhere = await saveBytes('${book.code} ${book.name}.pdf', pdfBytes,
            folders: _exportFolders('Books'));
        final wordBlocks = <Object>[];
        for (var i = 0; i < packs.length; i++) {
          wordBlocks.addAll(_chapterBlocks(packs[i], first: i == 0));
        }
        final wordBytes = buildDocx(wordBlocks);
        final wordWhere = await saveBytes(
            '${book.code} ${book.name}.docx', wordBytes,
            folders: _exportFolders('Books'));
        _say(context, 'Saved both: $pdfWhere and $wordWhere');
      case 'docx':
        final blocks = <Object>[
          DocBlock(book.name, bold: true, size: 40, align: DocAlign.center, spaceAfter: 120),
          DocBlock('${book.code} · ${topics.length} chapters',
              size: 22, align: DocAlign.center, spaceAfter: 200),
          DocBlock('Chapters', bold: true, size: 26, spaceAfter: 100),
          for (var i = 0; i < packs.length; i++)
            DocBlock('${i + 1}. ${packs[i].topic.name}', size: 22, spaceAfter: 60),
        ];
        for (final pack in packs) {
          blocks.add(DocBlock(pack.topic.name,
              bold: true, size: 32, spaceAfter: 120, pageBreakBefore: true));
          blocks.addAll(_chapterBlocks(pack).skip(1));
        }
        final bytes = buildDocx(blocks);
        final where = await saveBytes('${book.code} ${book.name}.docx', bytes,
            folders: _exportFolders('Books'));
        _say(context, 'Book Word file saved to $where');
      case 'pptx':
        final slides = <SlideText>[
          SlideText(
            title: book.name,
            lines: [
              book.code,
              '${topics.length} chapters',
              '',
              for (var i = 0; i < packs.length; i++)
                '${i + 1}. ${packs[i].topic.name}',
            ],
            notes: book.name,
            kind: 'cover',
            kicker: 'MedQ · book',
            footer: book.name,
          ),
          for (final pack in packs)
            ..._chapterSlides(pack,
                book: book.name, kicker: 'Chapter · ${pack.topic.name}'),
        ];
        final bytes = buildPptx(slides: slides);
        final where = await saveBytes('${book.code} ${book.name}.pptx', bytes,
            folders: _exportFolders('Books'));
        _say(context, 'Book slides saved to $where');
    }
  } catch (e) {
    _say(context, 'Could not export the book: $e', error: true);
  }
}

Future<String?> _formatSheet(BuildContext context,
    {required String title, required String subtitle}) {
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: T.card,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (ctx) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                    color: T.border, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 12),
            Text(title,
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700, color: T.ink)),
            const SizedBox(height: 3),
            Text(subtitle,
                style: TextStyle(fontSize: 12, height: 1.45, color: T.muted)),
            const SizedBox(height: 10),
            _formatRow(
              ctx,
              icon: Icons.slideshow_outlined,
              title: 'PowerPoint',
              detail:
                  'A deck: cover, the chapter in slides, pictures and tables, then the questions with their answers',
              tag: 'PPTX',
              value: 'pptx',
              first: true,
            ),
            _formatRow(
              ctx,
              icon: Icons.picture_as_pdf_outlined,
              title: 'PDF',
              detail:
                  'Printable file: text, pictures, tables and the questions with answers',
              tag: 'PDF',
              value: 'pdf',
            ),
            _formatRow(
              ctx,
              icon: Icons.description_outlined,
              title: 'Word',
              detail:
                  '.docx with headings, the tables and the questions after the text',
              tag: 'DOCX',
              value: 'docx',
            ),
            _formatRow(
              ctx,
              icon: Icons.library_books_outlined,
              title: 'PDF and Word together',
              detail: 'One action writes both files, the whole book in order',
              tag: 'BOTH',
              value: 'both',
            ),
            _formatRow(
              ctx,
              icon: Icons.print_outlined,
              title: 'Print',
              detail:
                  'Send it straight to a printer, the same file the PDF export makes',
              tag: 'PRINT',
              value: 'print',
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget _formatRow(BuildContext context,
    {required IconData icon,
    required String title,
    required String detail,
    required String tag,
    required String value,
    bool first = false}) {
  return InkWell(
    borderRadius: BorderRadius.circular(10),
    onTap: () => Navigator.pop(context, value),
    child: Container(
      margin: first ? const EdgeInsets.only(bottom: 4) : EdgeInsets.zero,
      decoration: first
          ? BoxDecoration(
              color: const Color(0xFFFBF3E6),
              borderRadius: BorderRadius.circular(12),
            )
          : null,
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
                color: T.indigoSoft, borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 17, color: T.indigo),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: T.ink)),
                const SizedBox(height: 2),
                Text(detail,
                    style: TextStyle(fontSize: 11, height: 1.4, color: T.muted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
                color: T.indigoSoft, borderRadius: BorderRadius.circular(6)),
            child: Text(tag,
                style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: T.indigo)),
          ),
        ],
      ),
    ),
  );
}

void _say(BuildContext context, String message, {bool error = false}) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(message),
    backgroundColor: error ? T.red : null,
  ));
}

/// Kept so a caller can show the same confirmation the rest of the app uses.
void showExportNote(BuildContext context, String message) => _say(context, message);

/// A small helper the book page uses to name its files.
String exportBaseName(Module book, String ext) => '${book.code} ${book.name}.$ext';
