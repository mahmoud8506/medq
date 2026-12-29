/// The chapter as a teaching deck: a title slide, what the chapter covers, one
/// slide per section opening, bullets instead of walls of text, every table a
/// real PowerPoint table, and the case, questions and MCQs closing the deck
/// with each answer on the slide after its question.
///
/// Kept free of Flutter so the deck can be built and checked on its own.
library;

import 'dart:typed_data';

import 'chapter_markup.dart';
import 'chapter_text.dart';
import 'pptx.dart';

/// One table of the chapter, ready to place on a slide.
class DeckTable {
  final String title;
  final List<String> columns;
  final List<List<String>> rows;
  const DeckTable(this.columns, this.rows, {this.title = ''});
}

/// One practice question: the stem, its options, the answer and why.
class DeckQuestion {
  final String text;
  final List<String> options;
  final String answer;
  final String explanation;
  const DeckQuestion(
    this.text, {
    this.options = const [],
    this.answer = '',
    this.explanation = '',
  });
}

/// Everything the deck is built from.
class DeckInput {
  final String chapterTitle;
  final String bookName;
  final String body;
  final List<Uint8List> images;
  final List<String> imageTitles;
  final List<DeckTable> tables;
  final List<DeckQuestion> questions;

  const DeckInput({
    required this.chapterTitle,
    this.bookName = '',
    this.body = '',
    this.images = const [],
    this.imageTitles = const [],
    this.tables = const [],
    this.questions = const [],
  });
}

/// The sections the book closes with, in the order he wrote them.
const _assessmentTitles = {
  'case scenario',
  'case',
  'clinical scenario',
  'questions',
  'answers',
  'multiple choice questions',
  'mcqs',
  'sources and further reading',
  'sources',
  'further reading',
};

bool _isAssessment(String title) =>
    _assessmentTitles.contains(title.trim().toLowerCase().replaceAll(':', ''));

bool _isQuestions(String title) {
  final t = title.trim().toLowerCase();
  return t == 'questions' || t == 'multiple choice questions' || t == 'mcqs';
}

bool _isAnswers(String title) => title.trim().toLowerCase() == 'answers';

// ------------------------------------------------------------------ reading

class _Item {
  final String? heading;
  final List<String> lines;
  final DeckTable? table;
  final String? number;
  final bool caption;

  const _Item.heading(this.heading)
      : lines = const [],
        table = null,
        number = null,
        caption = false;
  const _Item.text(this.lines, {this.number})
      : heading = null,
        table = null,
        caption = false;
  const _Item.caption(this.lines)
      : heading = null,
        table = null,
        number = null,
        caption = true;
  const _Item.table(this.table)
      : lines = const [],
        heading = null,
        number = null,
        caption = false;
}

class _Section {
  final String title;
  final List<_Item> items = [];
  _Section(this.title);
}

final _barePage = RegExp(r'^(page\s*)?\d{1,3}(\s*(/|of|-)\s*\d{1,3})?$', caseSensitive: false);
final _captionStart = RegExp(r'^(table|figure|box|exhibit)\s+\d+', caseSensitive: false);

/// The running header and the page numbers the book carries from the printed
/// page: they belong to the page, not to a slide.
bool _furniture(String text, String book) {
  final t = text.trim();
  if (t.isEmpty) return true;
  if (_barePage.hasMatch(t)) return true;
  if (book.isNotEmpty && t.toLowerCase() == book.toLowerCase()) return true;
  return false;
}

/// A line of prose cut into bullets that fit a slide: whole sentences, packed
/// up to a readable length instead of one long paragraph.
List<String> _bullets(String text) {
  final out = <String>[];
  var buffer = StringBuffer();
  for (final sentence in splitSentences(text.trim())) {
    final s = sentence.trim();
    if (s.isEmpty) continue;
    if (buffer.isEmpty) {
      buffer.write(s);
    } else if (buffer.length + s.length + 1 <= 190) {
      buffer.write(' ');
      buffer.write(s);
    } else {
      out.add(buffer.toString());
      buffer = StringBuffer(s);
    }
  }
  if (buffer.isNotEmpty) out.add(buffer.toString());
  return out.isEmpty ? [text.trim()] : out;
}

List<List<String>> _cleanRows(List<List<String>> rows) {
  final cols = rows.fold<int>(0, (a, r) => r.length > a ? r.length : a);
  final out = <List<String>>[];
  for (final row in rows) {
    final padded = [for (var c = 0; c < cols; c++) c < row.length ? row[c].trim() : ''];
    if (padded.every((c) => c.isEmpty)) continue;
    // A markdown rule under the header is not a row of data.
    if (padded.every((c) => RegExp(r'^:?-{2,}:?$').hasMatch(c))) continue;
    out.add(padded);
  }
  return out;
}

/// "Table 1.Classification" is how the importer glues a caption that Word
/// broke over two lines; the slide shows it as "Table 1. Classification".
String _tidyCaption(String text) {
  final one = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  return one.replaceAllMapped(
    RegExp(r'^((?:table|figure|box|exhibit)\s+\d+[.:]?)(?=[A-Za-z])', caseSensitive: false),
    (m) => '${m[1]} ',
  );
}

/// The caption that belongs to the next table, with the table's own name when
/// the book puts it on the line under the number.
(String, int)? _captionAt(List<ChapterBlock> blocks, int i, String book) {
  final first = plainText(blocks[i].text).trim();
  if (!_captionStart.hasMatch(first)) return null;
  var caption = first;
  var j = i + 1;
  var extra = 0;
  while (j < blocks.length && blocks[j].table == null && extra < 2) {
    final next = plainText(blocks[j].text).trim();
    if (next.isEmpty || _furniture(next, book) || _captionStart.hasMatch(next)) break;
    if (next.length > 120 || RegExp(r'[.;]$').hasMatch(next)) break;
    caption = '$caption $next';
    extra++;
    j++;
  }
  if (j >= blocks.length || blocks[j].table == null) return null;
  return (_tidyCaption(caption), j);
}

List<_Item> _items(String body, String book, String chapter) {
  final blocks = chapterBlocks(body);
  final items = <_Item>[];
  var i = 0;
  while (i < blocks.length) {
    final block = blocks[i];

    if (block.table != null) {
      // Rows that were written as separate paragraphs are still one table.
      var rows = <List<String>>[for (final row in block.table!) [...row]];
      var j = i + 1;
      while (j < blocks.length && blocks[j].table != null) {
        rows.addAll([for (final row in blocks[j].table!) [...row]]);
        j++;
      }
      i = j;
      rows = _cleanRows(rows);
      if (rows.length > 1) {
        var title = '';
        if (items.isNotEmpty && items.last.caption) {
          title = items.removeLast().lines.join(' ').trim();
        }
        items.add(_Item.table(DeckTable(rows.first, rows.skip(1).toList(), title: title)));
      }
      continue;
    }

    final caption = _captionAt(blocks, i, book);
    if (caption != null) {
      items.add(_Item.caption([caption.$1]));
      i = caption.$2;
      continue;
    }

    final text = plainText(block.text).trim();
    i++;
    if (text.isEmpty || _furniture(text, book)) continue;

    if (block.heading) {
      // The chapter's own title is already the cover.
      if (text.toLowerCase() == chapter.toLowerCase() && items.isEmpty) continue;
      items.add(_Item.heading(text));
      continue;
    }
    if (block.number != null) {
      items.add(_Item.text(_bullets(text), number: block.number));
      continue;
    }
    if (block.note) {
      items.add(_Item.text(['Note: $text']));
      continue;
    }
    items.add(_Item.text(_bullets(text)));
  }
  return items;
}

List<_Section> _sections(List<_Item> items, String chapter) {
  final sections = <_Section>[];
  var current = _Section(chapter);
  for (final item in items) {
    if (item.heading != null) {
      if (current.items.isNotEmpty) sections.add(current);
      current = _Section(item.heading!);
      continue;
    }
    current.items.add(item);
  }
  if (current.items.isNotEmpty) sections.add(current);
  return sections;
}

// ------------------------------------------------------------------- layout

/// Column widths from what each column actually holds, so a long mechanism
/// column gets the room and a short one does not.
List<int> _weights(DeckTable table) {
  final cols = table.columns.length;
  if (cols == 0) return const [];
  final sums = List<int>.filled(cols, 0);
  for (final row in table.rows) {
    for (var c = 0; c < cols; c++) {
      sums[c] += c < row.length ? row[c].length : 0;
    }
  }
  final rows = table.rows.isEmpty ? 1 : table.rows.length;
  return [
    for (var c = 0; c < cols; c++)
      ((sums[c] / rows) > table.columns[c].length
              ? (sums[c] / rows).round()
              : table.columns[c].length)
          .clamp(6, 42),
  ];
}

int _fontFor(DeckTable table) {
  final cols = table.columns.length;
  final total = table.rows.fold<int>(
      0, (a, row) => a + row.fold<int>(0, (x, cell) => x + cell.length));
  if (cols >= 5) return 1200;
  if (cols == 4) return total > 3000 ? 1300 : 1450;
  if (cols == 3) return total > 2400 ? 1400 : 1550;
  return 1600;
}

/// A table broken into the rows that fit one slide, header row repeated. The
/// rows are spread evenly over the slides it needs, so the last slide is not
/// left holding one orphan row.
List<SlideTable> _tableParts(DeckTable table) {
  final weights = _weights(table);
  final widths = tableWidths(weights);
  // A row taller than the slide is clipped whatever the split, so the type
  // steps down until the tallest row fits.
  var fontSize = _fontFor(table);
  var room = 0;
  late List<int> heights;
  var headerHeight = 0;
  while (true) {
    headerHeight = tableRowHeight(table.columns, widths, fontSize);
    heights = [for (final row in table.rows) tableRowHeight(row, widths, fontSize)];
    room = deckTableMaxHeightEmu - headerHeight;
    if (fontSize <= 850 || heights.every((h) => h <= room)) break;
    fontSize -= 50;
  }

  var slidesNeeded = 1;
  var used = 0;
  for (final h in heights) {
    if (used > 0 && used + h > room) {
      slidesNeeded++;
      used = 0;
    }
    used += h;
  }
  SlideTable whole() =>
      SlideTable(table.columns, table.rows, weights: weights, fontSize: fontSize);
  if (slidesNeeded <= 1) return [whole()];

  final total = heights.fold<int>(0, (a, h) => a + h);
  final target = total / slidesNeeded;
  final parts = <SlideTable>[];
  var current = <List<String>>[];
  var currentHeight = 0;
  var left = slidesNeeded;
  for (var i = 0; i < table.rows.length; i++) {
    final h = heights[i];
    final overflow = currentHeight + h > room;
    final full = left > 1 && currentHeight >= target;
    if (current.isNotEmpty && (overflow || full)) {
      parts.add(SlideTable(table.columns, current, weights: weights, fontSize: fontSize));
      left--;
      current = <List<String>>[];
      currentHeight = 0;
    }
    current.add(table.rows[i]);
    currentHeight += h;
  }
  if (current.isNotEmpty) {
    parts.add(SlideTable(table.columns, current, weights: weights, fontSize: fontSize));
  }
  return parts;
}

List<List<String>> _chunks(List<String> lines, {int maxRows = 7}) {
  final out = <List<String>>[];
  var current = <String>[];
  var rows = 0;
  for (final line in lines) {
    final r = (line.length / 68).ceil().clamp(1, 8);
    if (current.isNotEmpty && rows + r > maxRows) {
      out.add(current);
      current = <String>[];
      rows = 0;
    }
    current.add(line);
    rows += r;
  }
  if (current.isNotEmpty) out.add(current);
  return out;
}

// -------------------------------------------------------------------- deck

/// The paragraphs of a section, in the order the book has them.
List<_Item> _textItems(_Section section) =>
    [for (final item in section.items) if (item.table == null && item.lines.isNotEmpty) item];

/// The whole chapter as slides, in reading order.
List<SlideText> buildChapterDeck(DeckInput input) {
  final chapter = input.chapterTitle.trim();
  final book = input.bookName.trim();
  final sections = _sections(_items(input.body, book, chapter), chapter);

  // The chapter's own opening paragraphs are the introduction: they are not a
  // section, so they get no section slide and no line in the contents.
  final intro = sections.isNotEmpty &&
          sections.first.title.trim().toLowerCase() == chapter.toLowerCase()
      ? sections.removeAt(0)
      : null;

  final teaching = [for (final s in sections) if (!_isAssessment(s.title)) s];
  final back = [for (final s in sections) if (_isAssessment(s.title)) s];

  // A Questions section and an Answers section with the same number of entries
  // are one thing: each answer goes on the slide after its question.
  final paired = <_Section, _Section>{};
  for (final q in back) {
    if (!_isQuestions(q.title)) continue;
    final wanted = _textItems(q).length;
    if (wanted == 0) continue;
    for (final a in back) {
      if (!_isAnswers(a.title) || paired.containsValue(a)) continue;
      if (_textItems(a).length == wanted) {
        paired[q] = a;
        break;
      }
    }
  }

  final listed = [
    ...teaching,
    for (final s in back)
      if (!paired.containsValue(s)) s,
  ];

  final slides = <SlideText>[];
  var sectionNo = 0;

  void addTable(DeckTable table, String fallbackTitle) {
    final parts = _tableParts(table);
    final name = table.title.trim().isEmpty ? fallbackTitle : table.title.trim();
    for (var p = 0; p < parts.length; p++) {
      final part = parts[p];
      slides.add(SlideText(
        title: p == 0 ? name : '$name (continued)',
        kind: 'table',
        kicker: chapter,
        table: part,
        bullets: false,
      ));
    }
  }

  /// The section's paragraphs run together into slides of a readable length,
  /// rather than one lonely line per slide; a table gets its own slide.
  void addSection(_Section section, {bool divider = true, String? title}) {
    if (divider) {
      sectionNo++;
      slides.add(SlideText(
        title: section.title,
        kind: 'section',
        kicker: 'Section $sectionNo',
      ));
    }
    final slideTitle = title ?? section.title;
    var buffer = <String>[];
    var continued = false;

    void flush() {
      if (buffer.isEmpty) return;
      final chunks = _chunks(buffer);
      for (final chunk in chunks) {
        slides.add(SlideText(
          title: continued ? '$slideTitle (continued)' : slideTitle,
          lines: chunk,
          kind: 'content',
          kicker: chapter,
        ));
        continued = true;
      }
      buffer = <String>[];
    }

    for (final item in section.items) {
      if (item.table != null) {
        flush();
        addTable(item.table!, slideTitle);
        continue;
      }
      buffer.addAll(item.lines);
    }
    flush();
  }

  // 1. The chapter's own title slide.
  slides.add(SlideText(
    title: chapter,
    lines: [
      if (book.isNotEmpty) book,
      _summary(input, listed.length),
    ],
    kind: 'cover',
    kicker: 'MedQ · teaching deck',
    footer: 'MedQ',
    notes: book,
  ));

  // 2. What the chapter covers.
  if (listed.length > 1) {
    slides.add(SlideText(
      title: 'What this chapter covers',
      lines: [
        for (var i = 0; i < listed.length; i++) '${i + 1}.  ${listed[i].title}',
      ],
      kind: 'contents',
      kicker: chapter,
      bullets: false,
    ));
  }

  // 3. The opening paragraphs, then one section at a time.
  if (intro != null && intro.items.isNotEmpty) {
    addSection(intro, divider: false, title: 'Introduction');
  }
  for (final section in teaching) {
    addSection(section);
  }

  // 4. The chapter's own tables, when they were added to the book separately.
  for (final table in input.tables) {
    addTable(table, 'Table');
  }

  // 5. The pictures.
  for (var i = 0; i < input.images.length; i++) {
    slides.add(SlideText(
      title: i < input.imageTitles.length && input.imageTitles[i].trim().isNotEmpty
          ? input.imageTitles[i].trim()
          : 'Figure ${i + 1}',
      kind: 'image',
      kicker: chapter,
      image: input.images[i],
      caption: i < input.imageTitles.length ? input.imageTitles[i] : '',
      bullets: false,
    ));
  }

  // 6. The case, the questions and the MCQs, each answer after its question.
  for (final section in back) {
    if (paired.containsValue(section)) continue;
    final questions = _textItems(section);
    if (_isQuestions(section.title) && questions.isNotEmpty) {
      sectionNo++;
      slides.add(SlideText(
        title: section.title,
        kind: 'section',
        kicker: 'Section $sectionNo',
      ));
      final answers = paired[section] == null ? null : _textItems(paired[section]!);
      for (var i = 0; i < questions.length; i++) {
        final lines = questions[i].lines;
        final number = questions[i].number ?? '${i + 1}';
        slides.add(SlideText(
          title: 'Q$number.  ${lines.first}',
          lines: lines.skip(1).toList(),
          kind: 'question',
          kicker: 'Question ${i + 1} of ${questions.length}',
          bullets: false,
        ));
        if (answers != null && i < answers.length) {
          slides.add(SlideText(
            title: 'Answer $number',
            lines: answers[i].lines,
            kind: 'answer',
            kicker: 'Answer · Q$number',
            bullets: false,
          ));
        }
      }
      for (final item in section.items) {
        if (item.table != null) addTable(item.table!, section.title);
      }
      continue;
    }
    addSection(section);
  }

  // 7. The practice questions saved with the chapter.
  if (input.questions.isNotEmpty) {
    sectionNo++;
    slides.add(SlideText(
      title: 'Practice questions',
      kind: 'section',
      kicker: 'Section $sectionNo',
    ));
    for (var i = 0; i < input.questions.length; i++) {
      final q = input.questions[i];
      slides.add(SlideText(
        title: q.text,
        lines: q.options,
        kind: 'question',
        kicker: 'Question ${i + 1} of ${input.questions.length}',
        bullets: false,
        notes: q.answer,
      ));
      slides.add(SlideText(
        title: 'Answer',
        lines: [
          if (q.answer.trim().isNotEmpty) q.answer.trim(),
          if (q.explanation.trim().isNotEmpty) q.explanation.trim(),
        ],
        kind: 'answer',
        kicker: 'Answer · Q${i + 1}',
        bullets: false,
      ));
    }
  }

  // 8. The close.
  slides.add(SlideText(
    title: 'End of chapter',
    lines: [
      chapter,
      if (book.isNotEmpty) book,
    ],
    kind: 'end',
    kicker: 'MedQ',
    footer: 'MedQ',
  ));
  return slides;
}

String _summary(DeckInput input, int sections) {
  final parts = <String>['$sections sections'];
  if (input.images.isNotEmpty) parts.add('${input.images.length} figures');
  final tables = input.tables.length +
      _items(input.body, input.bookName.trim(), input.chapterTitle.trim())
          .where((i) => i.table != null)
          .length;
  if (tables > 0) parts.add('$tables tables');
  if (input.questions.isNotEmpty) parts.add('${input.questions.length} questions');
  return parts.join('  ·  ');
}
