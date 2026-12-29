/// The small formatting a chapter body carries in its own text, so it needs no
/// extra table and survives every save, restore and export.
///
/// * `# ` main heading, `## ` subheading;
/// * `- ` bullet, `1. ` numbered item;
/// * `^c ` centres the line, `^r ` sets it right;
/// * `| a | b |` lines make a table;
/// * `! ` starts a note he pinned to that line;
/// * `**bold**`, `*italic*`, `__underline__`, `[r]colour[/]`, `==highlight==`.
///
/// Anything else is an ordinary paragraph. A body written before this existed
/// still reads exactly as it did.
library;

class ChapterBlock {
  final bool heading;
  final bool bullet;
  final String text;

  /// 1 for a main heading, 2 for a subheading, 0 for ordinary text.
  final int level;

  /// 0 left, 1 centre, 2 right.
  final int align;

  /// The number of a numbered item, or null.
  final String? number;

  /// Rows of a table written as `| a | b |` lines, or null.
  final List<List<String>>? table;

  /// A note he pinned to this line, written as `! like this`.
  final bool note;

  /// Which source paragraph this block came from. Two blocks with the same
  /// number were written as one paragraph; a different number means a real
  /// paragraph break, which the reader keeps.
  final int para;

  const ChapterBlock(this.text,
      {this.heading = false,
      this.bullet = false,
      this.level = 0,
      this.align = 0,
      this.number,
      this.table,
      this.note = false,
      this.para = 0});
}

/// A plain paragraph is a heading only when its shape strongly suggests a
/// standalone label. Numbered/lettered headings need a short title after the
/// marker; unmarked lines need a short, capitalized title-like phrase. Sentence
/// punctuation, long lines and common sentence openings are deliberately
/// excluded to avoid turning prose or numbered learning objectives into TOC
/// entries.
int _fallbackHeadingLevel(String text) {
  final value = text.trim();
  if (value.isEmpty ||
      value.length > 100 ||
      RegExp(r'[.!?;,:]$').hasMatch(value) ||
      value.contains(',') ||
      value.contains('&') ||
      value.contains('·') ||
      RegExp(r'^(table|box)\s+\d+\b', caseSensitive: false).hasMatch(value)) {
    return 0;
  }
  final words = value.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.length > 12) return 0;

  const sentenceVerbs = {
    'is', 'are', 'was', 'were', 'be', 'been', 'being', 'has', 'have', 'had',
    'can', 'could', 'may', 'might', 'must', 'shall', 'should', 'will', 'would',
    'do', 'does', 'did', 'causes', 'occurs', 'affects', 'increases', 'reduces',
    'explains', 'describes', 'includes', 'means', 'shows', 'demonstrates',
    'provides', 'requires', 'allows', 'ensures', 'develops', 'presents',
    'classify', 'apply', 'state', 'deliver', 'set', 'plan', 'recognise',
    'recognize', 'list', 'describe', 'explain', 'compare', 'identify', 'use',
    'consider', 'choose', 'begin', 'monitor', 'assess', 'start', 'stop',
    'measure', 'screen', 'usually', 'often',
  };
  const sentenceStarts = {
    'the', 'a', 'an', 'this', 'these', 'those', 'it', 'they', 'we', 'i', 'you',
    'he', 'she', 'patients', 'women', 'because', 'while', 'although', 'since',
    'if', 'when', 'after', 'before',
  };

  final numbered = RegExp(r'^(\d{1,2}(?:\.\d{1,2})*\.?)\s+(.+)$')
      .firstMatch(value);
  if (numbered != null) {
    final title = numbered.group(2)!.trim();
    final titleWords = title.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (title.length > 80 || titleWords.length > 9) return 0;
    final first = titleWords.first.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
    if (sentenceVerbs.contains(first) ||
        titleWords.skip(1).take(3).any((word) =>
            sentenceVerbs.contains(word.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '')))) {
      return 0;
    }
    return numbered.group(1)!.split('.').where((part) => part.isNotEmpty).length > 1
        ? 2
        : 1;
  }

  final lettered = RegExp(r'^([A-Z])[.)]\s+(.+)$').firstMatch(value);
  if (lettered != null) {
    final title = lettered.group(2)!.trim();
    final titleWords = title.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (title.length > 80 || titleWords.length > 9) return 0;
    final first = titleWords.first.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
    if (sentenceVerbs.contains(first) ||
        titleWords.skip(1).take(3).any((word) =>
            sentenceVerbs.contains(word.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '')))) {
      return 0;
    }
    return 2;
  }

  if (value.contains(',') || value.contains('&') || value.contains('·')) return 0;
  final first = words.first.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  if (sentenceStarts.contains(first) ||
      words.skip(1).take(4).any((word) =>
          sentenceVerbs.contains(word.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '')))) {
    return 0;
  }
  final initial = words.first.runes.first;
  if (initial < 65 || initial > 90) return 0;
  // A short single-word label is a heading. Multiword labels must remain short.
  if (words.length > 9) return 0;
  return 2;
}

/// Split a chapter body into blocks: blank lines separate them, and a heading,
/// a bullet, a numbered item or an alignment mark is a block of its own.
List<ChapterBlock> chapterBlocks(String body) {
  final out = <ChapterBlock>[];
  final paragraphs = body
      .split(RegExp(r'\n\s*\n'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty);
  var paraId = 0;
  var inAssessment = false;
  const assessmentTitles = {
    'questions',
    'answers',
    'multiple choice questions',
  };
  const assessmentHeadings = {
    ...assessmentTitles,
    'sources and further reading',
  };

  for (final para in paragraphs) {
    paraId++;
    final lines = para.split(RegExp(r'\r?\n'));
    // A run of | a | b | lines is one table.
    if (lines.every((l) => l.trim().startsWith('|'))) {
      final rows = <List<String>>[];
      for (final l in lines) {
        final cells = l
            .trim()
            .split('|')
            .map((c) => c.trim())
            .toList();
        if (cells.isNotEmpty && cells.first.isEmpty) cells.removeAt(0);
        if (cells.isNotEmpty && cells.last.isEmpty) cells.removeLast();
        final rule = cells.every((c) => RegExp(r'^:?-{2,}:?$').hasMatch(c));
        if (!rule && cells.any((c) => c.isNotEmpty)) rows.add(cells);
      }
      if (rows.isNotEmpty) out.add(ChapterBlock('', table: rows, para: paraId));
      continue;
    }

    for (final raw in lines) {
      var line = raw.trim();
      if (line.isEmpty) continue;
      var align = 0;
      if (line.startsWith('^c ')) {
        align = 1;
        line = line.substring(3).trim();
      } else if (line.startsWith('^r ')) {
        align = 2;
        line = line.substring(3).trim();
      }
      if (line.startsWith('! ')) {
        out.add(ChapterBlock(line.substring(2).trim(), note: true, align: align, para: paraId));
        continue;
      }

      String? heading;
      var level = 0;
      if (line.startsWith('## ')) {
        heading = line.substring(3).trim();
        level = 2;
      } else if (line.startsWith('# ')) {
        heading = line.substring(2).trim();
        level = 1;
      } else {
        final normalized = plainText(line).toLowerCase().trim();
        final metaHeading = assessmentHeadings.contains(normalized);
        if (lines.length == 1 && (!inAssessment || metaHeading)) {
          level = _fallbackHeadingLevel(line);
          if (level > 0) heading = line;
        }
      }
      if (heading != null) {
        out.add(ChapterBlock(heading,
            heading: true, level: level, align: align, para: paraId));
        final normalized = plainText(heading).toLowerCase().trim();
        if (assessmentTitles.contains(normalized)) {
          inAssessment = true;
        } else if (normalized == 'sources and further reading') {
          inAssessment = false;
        }
        continue;
      }

      if (line.startsWith('- ') || line.startsWith('• ')) {
        out.add(ChapterBlock(line.substring(2).trim(), bullet: true, align: align, para: paraId));
      } else {
        final numbered = RegExp(r'^(\d{1,3})\.\s+(.*)$').firstMatch(line);
        if (numbered != null) {
          out.add(ChapterBlock(numbered.group(2)!.trim(),
              number: numbered.group(1), align: align, para: paraId));
        } else {
          out.add(ChapterBlock(line, align: align, para: paraId));
        }
      }
    }
  }
  return out;
}

/// Parse and join wrapped prose paragraphs away from the UI isolate. The reader
/// then builds only the visible block widgets from this lightweight model.
List<ChapterBlock> readerChapterBlocks(String body) {
  final raw = chapterBlocks(body.trim());
  final blocks = <ChapterBlock>[];
  for (final block in raw) {
    final isProse = !block.heading &&
        !block.bullet &&
        block.number == null &&
        !block.note &&
        block.table == null;
    if (isProse &&
        blocks.isNotEmpty &&
        blocks.last.para == block.para &&
        !blocks.last.heading &&
        !blocks.last.bullet &&
        blocks.last.number == null &&
        !blocks.last.note &&
        blocks.last.table == null) {
      final last = blocks.removeLast();
      blocks.add(ChapterBlock('${last.text} ${block.text}',
          align: last.align != 0 ? last.align : block.align,
          para: block.para));
    } else {
      blocks.add(block);
    }
  }
  return blocks;
}

/// One run of text with its weight: the pieces between the markers.
class ChapterRun {
  final String text;
  final bool bold;
  final bool italic;
  final bool underline;
  final bool highlight;
  final bool colour;

  const ChapterRun(this.text,
      {this.bold = false,
      this.italic = false,
      this.underline = false,
      this.highlight = false,
      this.colour = false});
}

List<ChapterRun> inlineRuns(String text) {
  final runs = <ChapterRun>[];
  // Bold first, then the rest inside each piece.
  final boldParts = text.split('**');
  for (var i = 0; i < boldParts.length; i++) {
    final bold = i.isOdd;
    final hiParts = boldParts[i].split('==');
    for (var j = 0; j < hiParts.length; j++) {
      final highlight = j.isOdd;
      final colourParts = hiParts[j].split('[r]');
      for (var k = 0; k < colourParts.length; k++) {
        final coloured = k.isOdd;
        final undParts = colourParts[k].split('__');
        for (var m = 0; m < undParts.length; m++) {
          final underline = m.isOdd;
          final itParts = undParts[m].replaceAll('[/]', '').split('*');
          for (var n = 0; n < itParts.length; n++) {
            final piece = itParts[n];
            if (piece.isEmpty) continue;
            runs.add(ChapterRun(piece,
                bold: bold,
                italic: n.isOdd,
                underline: underline,
                highlight: highlight,
                colour: coloured));
          }
        }
      }
    }
  }
  if (runs.isEmpty) runs.add(ChapterRun(text));
  return runs;
}

/// The text with its markers gone, for anything that cannot show them.
String plainText(String text) => text
    .replaceAll('**', '')
    .replaceAll('*', '')
    .replaceAll('__', '')
    .replaceAll('[r]', '')
    .replaceAll('[/]', '')
    .replaceAll('==', '')
    .trim();

/// A block as one plain line, bullets and numbers kept.
String plainLine(ChapterBlock b) {
  if (b.bullet) return '• ${plainText(b.text)}';
  if (b.number != null) return '${b.number}. ${plainText(b.text)}';
  return plainText(b.text);
}
