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

/// Split a chapter body into blocks: blank lines separate them, and a heading,
/// a bullet, a numbered item or an alignment mark is a block of its own.
List<ChapterBlock> chapterBlocks(String body) {
  final out = <ChapterBlock>[];
  final paragraphs = body
      .split(RegExp(r'\n\s*\n'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty);
  var paraId = 0;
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
        // | --- | --- | is the markdown rule under a header, not a row of data.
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
      } else if (line.startsWith('## ')) {
        out.add(ChapterBlock(line.substring(3).trim(),
            heading: true, level: 2, align: align, para: paraId));
      } else if (line.startsWith('# ')) {
        out.add(ChapterBlock(line.substring(2).trim(),
            heading: true, level: 1, align: align, para: paraId));
      } else if (line.startsWith('- ') || line.startsWith('• ')) {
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
