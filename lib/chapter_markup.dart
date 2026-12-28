/// The small formatting a chapter body carries in its own text, so it needs no
/// extra table and survives every save, restore and export.
///
/// * a line starting with `# ` is a main heading and `## ` a subheading;
/// * a line starting with `- ` is a bullet;
/// * `**like this**` is bold, `==like this==` is highlighted.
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

  const ChapterBlock(this.text,
      {this.heading = false, this.bullet = false, this.level = 0});
}

/// Split a chapter body into blocks: blank lines separate them, and a heading
/// or a bullet is a block of its own.
List<ChapterBlock> chapterBlocks(String body) {
  final out = <ChapterBlock>[];
  final paragraphs = body
      .split(RegExp(r'\n\s*\n'))
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty);
  for (final para in paragraphs) {
    for (final raw in para.split(RegExp(r'\r?\n'))) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('## ')) {
        out.add(ChapterBlock(line.substring(3).trim(),
            heading: true, level: 2));
      } else if (line.startsWith('# ')) {
        out.add(ChapterBlock(line.substring(2).trim(),
            heading: true, level: 1));
      } else if (line.startsWith('- ') || line.startsWith('• ')) {
        out.add(ChapterBlock(line.substring(2).trim(), bullet: true));
      } else {
        out.add(ChapterBlock(line));
      }
    }
  }
  return out;
}

/// One run of text with its weight: the pieces between `**` markers.
class ChapterRun {
  final String text;
  final bool bold;
  final bool highlight;

  const ChapterRun(this.text, {this.bold = false, this.highlight = false});
}

List<ChapterRun> inlineRuns(String text) {
  final runs = <ChapterRun>[];
  // Bold first, then the highlight inside each piece.
  final boldParts = text.split('**');
  for (var i = 0; i < boldParts.length; i++) {
    final bold = i.isOdd;
    final hiParts = boldParts[i].split('==');
    for (var j = 0; j < hiParts.length; j++) {
      if (hiParts[j].isEmpty) continue;
      runs.add(ChapterRun(hiParts[j], bold: bold, highlight: j.isOdd));
    }
  }
  if (runs.isEmpty) runs.add(ChapterRun(text));
  return runs;
}

/// The text with its markers gone, for anything that cannot show them.
String plainText(String text) =>
    text.replaceAll('**', '').replaceAll('==', '').trim();

/// A block as one plain line, bullets kept as a leading dot.
String plainLine(ChapterBlock b) =>
    b.bullet ? '• ${plainText(b.text)}' : plainText(b.text);
