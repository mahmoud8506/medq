/// Builds the deck: plain OOXML in a zip, so no extra package and it opens in
/// PowerPoint, Keynote and Google Slides. One sheet for every slide, and a
/// table is a real PowerPoint table, not a run of text with bars in it.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// A table on a slide: the header row, the body rows, and how wide each column
/// is relative to the others.
class SlideTable {
  final List<String> columns;
  final List<List<String>> rows;

  /// Relative column widths. Empty means every column is the same width.
  final List<int> weights;

  /// Body text size in hundredths of a point, the way OOXML writes it.
  final int fontSize;

  const SlideTable(
    this.columns,
    this.rows, {
    this.weights = const [],
    this.fontSize = 1200,
  });
}

/// One slide's worth of content.
///
/// [kind] picks the layout: `cover` for the deck's opening slide, `contents`
/// for the list of sections, `section` for the slide that opens a section,
/// `content` for a slide of bullets, `table`, `image`, `question`, `answer`
/// and `end`. [kicker] is the small line above the title.
class SlideText {
  final String title;
  final List<String> lines;
  final String notes;
  final String kind;
  final String kicker;
  final String footer;
  final Uint8List? image;
  final String caption;
  final SlideTable? table;

  /// Bullets in front of the lines, or plain lines for a contents list and a
  /// question's options.
  final bool bullets;

  const SlideText({
    required this.title,
    this.lines = const [],
    this.notes = '',
    this.kind = 'content',
    this.kicker = '',
    this.footer = '',
    this.image,
    this.caption = '',
    this.table,
    this.bullets = true,
  });
}

const _ns = 'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
    'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"';

// The deck's sheet: a cream page, a quiet gold rule under the title, and the
// slide number alone in the foot. Restrained on purpose, so the chapter's own
// content is what stands out.
const _cream = 'FFFDF9';
const _brown = '7A4A20';
const _gold = 'C08A3E';
const _ink = '2B2A26';
const _muted = '7A7367';
const _band = 'FBF4E8';

/// The slide is 13.333 x 7.5 inches, the usual 16:9 projector frame.
const deckWidthEmu = 12192000;
const deckHeightEmu = 6858000;
const deckMarginEmu = 762000;
const deckContentWidthEmu = 10668000;
const deckTableTopEmu = 1720000;
const deckTableBottomEmu = 6050000;

/// How tall a table may grow on one slide before its rows move to the next.
const deckTableMaxHeightEmu = deckTableBottomEmu - deckTableTopEmu;

const _emuPerPoint = 12700;
const _cellPadXEmu = 100000;
const _cellPadYEmu = 45720;

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// The typeface of a run: Georgia for the titles, the theme's Calibri for the
/// text, so the deck looks the same on a phone and on a projector.
const _serif = 'Georgia';
const _sans = 'Calibri';

String _runProps(int size, {bool bold = false, String color = _ink, String face = _sans}) {
  return '<a:rPr lang="en-US" sz="$size" b="${bold ? 1 : 0}" dirty="0">'
      '<a:solidFill><a:srgbClr val="$color"/></a:solidFill>'
      '<a:latin typeface="$face"/></a:rPr>';
}

String _para(
  String text, {
  int size = 1600,
  bool bold = false,
  int spaceBefore = 0,
  int spaceAfter = 600,
  String color = _ink,
  String face = _sans,
  String align = 'l',
  bool bullet = false,
}) {
  // A numbered line already carries its own marker, so it gets no bullet.
  final marked = bullet && !RegExp(r'^\d{1,3}[.)]\s').hasMatch(text);
  final pPr = '<a:pPr algn="$align"${marked ? ' marL="285750" indent="-285750"' : ''}>'
      '<a:spcBef><a:spcPts val="$spaceBefore"/></a:spcBef>'
      '<a:spcAft><a:spcPts val="$spaceAfter"/></a:spcAft>'
      '${marked ? '<a:buFont typeface="Arial"/><a:buChar char="•"/>' : '<a:buNone/>'}'
      '</a:pPr>';
  return '<a:p>$pPr<a:r>${_runProps(size, bold: bold, color: color, face: face)}'
      '<a:t>${_esc(text)}</a:t></a:r></a:p>';
}

String _textBox(int id, String name, int x, int y, int cx, int cy, List<String> paragraphs,
    {String anchor = 't'}) {
  return '<p:sp><p:nvSpPr><p:cNvPr id="$id" name="$name"/><p:cNvSpPr txBox="1"/><p:nvPr/></p:nvSpPr>'
      '<p:spPr><a:xfrm><a:off x="$x" y="$y"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
      '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/></p:spPr>'
      '<p:txBody><a:bodyPr wrap="square" anchor="$anchor" lIns="0" tIns="0" rIns="0" bIns="0">'
      '<a:normAutofit/></a:bodyPr><a:lstStyle/>${paragraphs.join()}</p:txBody></p:sp>';
}

/// The notes box carries a body placeholder, which is what PowerPoint and
/// Google Slides look for when they show the speaker notes.
String _notesBox(int id, String name, int x, int y, int cx, int cy, List<String> paragraphs) {
  return '<p:sp><p:nvSpPr><p:cNvPr id="$id" name="$name"/><p:cNvSpPr txBox="1"/>'
      '<p:nvPr><p:ph type="body" idx="1"/></p:nvPr></p:nvSpPr>'
      '<p:spPr><a:xfrm><a:off x="$x" y="$y"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
      '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/></p:spPr>'
      '<p:txBody><a:bodyPr wrap="square"><a:normAutofit/></a:bodyPr><a:lstStyle/>'
      '${paragraphs.join()}</p:txBody></p:sp>';
}

/// A filled rectangle, the page's background and the small rules.
String _rect(int id, String name, int x, int y, int cx, int cy, String color) {
  return '<p:sp><p:nvSpPr><p:cNvPr id="$id" name="$name"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr>'
      '<p:spPr><a:xfrm><a:off x="$x" y="$y"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
      '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom>'
      '<a:solidFill><a:srgbClr val="$color"/></a:solidFill><a:ln><a:noFill/></a:ln></p:spPr></p:sp>';
}

String _picture(int id, String name, int x, int y, int cx, int cy, String relId) {
  return '<p:pic><p:nvPicPr><p:cNvPr id="$id" name="$name"/><p:cNvPicPr/><p:nvPr/></p:nvPicPr>'
      '<p:blipFill><a:blip r:embed="$relId"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>'
      '<p:spPr><a:xfrm><a:off x="$x" y="$y"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
      '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr></p:pic>';
}

// ------------------------------------------------------------------ tables

/// How wide each column is on the slide, in EMU, from the columns' weights.
List<int> tableWidths(List<int> weights, {int widthEmu = deckContentWidthEmu}) {
  final n = weights.length;
  if (n == 0) return const [];
  final total = weights.fold<int>(0, (a, w) => a + w);
  final out = <int>[];
  var used = 0;
  for (var i = 0; i < n; i++) {
    final w = i == n - 1 ? widthEmu - used : (widthEmu * weights[i] / total).round();
    out.add(w);
    used += w;
  }
  return out;
}

/// How wide a run of text is at a size, in points, near enough for laying out
/// a table: caps and digits are wider than lower case, spaces are narrow.
double _textWidthPt(String text, int fontSize) {
  final size = fontSize / 100; // the size is written in hundredths of a point
  var width = 0.0;
  for (final rune in text.runes) {
    final ch = String.fromCharCode(rune);
    if (ch == ' ') {
      width += size * 0.27;
    } else if (ch == '|') {
      width += size * 0.25;
    } else if (RegExp(r'[A-Z]').hasMatch(ch)) {
      width += size * 0.62;
    } else if (RegExp(r'[0-9]').hasMatch(ch)) {
      width += size * 0.55;
    } else if (RegExp(r'[il.,;:!|\[\]\(\)]').hasMatch(ch)) {
      width += size * 0.28;
    } else {
      width += size * 0.52;
    }
  }
  return width;
}

/// How many lines a cell's text takes in a column of [widthEmu].
int cellLines(String text, int widthEmu, int fontSize) {
  final usable = (widthEmu - 2 * _cellPadXEmu) / _emuPerPoint;
  final gapWidth = fontSize / 100 * 0.27;
  if (text.trim().isEmpty) return 1;
  var lines = 1;
  var lineWidth = 0.0;
  var first = true;
  for (final word in text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty)) {
    final w = _textWidthPt(word, fontSize);
    final gap = first ? 0.0 : gapWidth;
    if (!first && lineWidth + gap + w > usable) {
      lines++;
      lineWidth = w;
    } else {
      lineWidth += gap + w;
    }
    first = false;
  }
  return lines;
}

/// A row's height in EMU: the tallest cell sets it, and the cell's padding is
/// added on top.
int tableRowHeight(List<String> row, List<int> widths, int fontSize) {
  var lines = 1;
  for (var c = 0; c < widths.length; c++) {
    final text = c < row.length ? row[c] : '';
    final n = cellLines(text, widths[c], fontSize);
    if (n > lines) lines = n;
  }
  final points = lines * fontSize / 100 * 1.24 + 2 * (_cellPadYEmu / _emuPerPoint) + 2;
  return (points * _emuPerPoint).round();
}

/// The height a whole table needs, header row included.
int tableHeight(List<List<String>> rows, List<int> widths, int fontSize) {
  var total = 0;
  for (final row in rows) {
    total += tableRowHeight(row, widths, fontSize);
  }
  return total;
}

String _cell(String text, int width, int fontSize, {bool header = false, bool band = false}) {
  final fill = header ? _brown : (band ? _band : 'FFFFFF');
  final color = header ? _cream : _ink;
  final lines = text.split(RegExp(r'\n'));
  final paras = <String>[
    for (final line in lines)
      line.trim().isEmpty
          ? '<a:p><a:pPr><a:spcBef><a:spcPts val="0"/></a:spcBef><a:spcAft><a:spcPts val="0"/></a:spcAft></a:pPr>'
              '<a:endParaRPr lang="en-US" sz="$fontSize"/></a:p>'
          : '<a:p><a:pPr><a:spcBef><a:spcPts val="0"/></a:spcBef>'
              '<a:spcAft><a:spcPts val="0"/></a:spcAft><a:buNone/></a:pPr>'
              '<a:r>${_runProps(fontSize, bold: header, color: color)}'
              '<a:t>${_esc(line.trim())}</a:t></a:r></a:p>',
  ];
  const line = '<a:solidFill><a:srgbClr val="D9CBB3"/></a:solidFill>';
  return '<a:tc><a:txBody><a:bodyPr/><a:lstStyle/>${paras.join()}</a:txBody>'
      '<a:tcPr marL="$_cellPadXEmu" marR="$_cellPadXEmu" marT="$_cellPadYEmu" marB="$_cellPadYEmu" anchor="ctr">'
      '<a:lnL w="6350">$line</a:lnL><a:lnR w="6350">$line</a:lnR>'
      '<a:lnT w="6350">$line</a:lnT><a:lnB w="6350">$line</a:lnB>'
      '<a:solidFill><a:srgbClr val="$fill"/></a:solidFill></a:tcPr></a:tc>';
}

/// A native PowerPoint table, laid out from the top of the body area.
String _tableFrame(int id, String name, SlideTable table, int x, int y, int cx) {
  final widths = tableWidths(table.weights.isEmpty
      ? List<int>.filled(table.columns.length, 1)
      : table.weights, widthEmu: cx);
  final rows = <List<String>>[table.columns, ...table.rows];
  final heights = [for (final row in rows) tableRowHeight(row, widths, table.fontSize)];
  final total = heights.fold<int>(0, (a, h) => a + h);
  final b = StringBuffer();
  b.write('<p:graphicFrame><p:nvGraphicFramePr>'
      '<p:cNvPr id="$id" name="$name"/>'
      '<p:cNvGraphicFramePr><a:graphicFrameLocks noGrp="1"/></p:cNvGraphicFramePr>'
      '<p:nvPr/></p:nvGraphicFramePr>'
      '<p:xfrm><a:off x="$x" y="$y"/><a:ext cx="$cx" cy="$total"/></p:xfrm>'
      '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/table">'
      '<a:tbl><a:tblPr firstRow="1" bandRow="1"/>'
      '<a:tblGrid>${[for (final w in widths) '<a:gridCol w="$w"/>'].join()}</a:tblGrid>');
  for (var r = 0; r < rows.length; r++) {
    b.write('<a:tr h="${heights[r]}">');
    for (var c = 0; c < widths.length; c++) {
      final text = c < rows[r].length ? rows[r][c] : '';
      b.write(_cell(text, widths[c], table.fontSize, header: r == 0, band: r.isEven));
    }
    b.write('</a:tr>');
  }
  b.write('</a:tbl></a:graphicData></a:graphic></p:graphicFrame>');
  return b.toString();
}

// ------------------------------------------------------------------- slides

/// How large the bullets can be and still fit the body area: the type has to
/// stay readable, so a full slide keeps its lines short instead of shrinking.
int _bodySize(List<String> lines) {
  var rows = 0;
  for (final line in lines) {
    rows += (line.length / 68).ceil().clamp(1, 8);
  }
  if (rows <= 3) return 2400;
  if (rows <= 5) return 2200;
  if (rows <= 7) return 2000;
  if (rows <= 9) return 1800;
  return 1600;
}

int _titleSize(String title, {int base = 2800}) {
  final n = title.trim().length;
  if (n <= 46) return base;
  if (n <= 70) return base - 400;
  if (n <= 100) return base - 700;
  return base - 1000;
}

String _slideXml(SlideText slide, int number, int total) {
  final kind = slide.kind;
  final dark = kind == 'cover' || kind == 'end';
  final shapes = <String>[
    _rect(3, 'Page', 0, 0, deckWidthEmu, deckHeightEmu, dark ? _brown : _cream),
  ];

  if (kind == 'cover' || kind == 'end') {
    shapes.add(_rect(4, 'Accent', deckMarginEmu, 1980000, 1000000, 42000, _gold));
    if (slide.kicker.trim().isNotEmpty) {
      shapes.add(_textBox(5, 'Kicker', deckMarginEmu, 1680000, deckContentWidthEmu, 260000,
          [_para(slide.kicker, size: 1300, bold: true, color: 'EFD6AE', spaceAfter: 0)]));
    }
    final size = kind == 'end' ? 3400 : _titleSize(slide.title, base: 4000);
    shapes.add(_textBox(6, 'Title', deckMarginEmu, 2160000, deckContentWidthEmu, 1500000,
        [_para(slide.title, size: size, bold: true, color: _cream, face: _serif, spaceAfter: 0)]));
    if (slide.lines.isNotEmpty) {
      shapes.add(_textBox(7, 'Subtitle', deckMarginEmu, 3820000, deckContentWidthEmu, 1400000, [
        for (final line in slide.lines)
          _para(line, size: 1600, color: 'F3E6D2', spaceBefore: 0, spaceAfter: 500),
      ]));
    }
    shapes.add(_textBox(8, 'Brand', deckMarginEmu, 6150000, deckContentWidthEmu, 300000,
        [_para(slide.footer.isEmpty ? 'MedQ' : slide.footer, size: 1100, color: 'D8C4A4', spaceAfter: 0)]));
  } else {
    // The small line above the title, the title itself and the gold rule are
    // the same on every light slide, so the deck reads as one document. A
    // section title and a question sit lower, with their content centred, so
    // a single line on the slide still looks deliberate.
    final section = kind == 'section';
    final statement = kind == 'question' || kind == 'answer';
    // The same four marks on every light slide, moved to where the content of
    // that kind of slide wants them: a rule, the small line, the title, the
    // body. A section title and a question sit lower, so one line still reads
    // as a designed slide rather than an empty one.
    final int ruleY;
    final int kickerY;
    final int titleY;
    final int titleH;
    final int bodyY;
    final int bodyH;
    if (section) {
      kickerY = 2450000;
      ruleY = 2760000;
      titleY = 2900000;
      titleH = 1400000;
      bodyY = 4400000;
      bodyH = 1600000;
    } else if (statement) {
      kickerY = 1900000;
      ruleY = 2210000;
      titleY = 2340000;
      titleH = 1400000;
      bodyY = 3300000;
      bodyH = 2600000;
    } else {
      ruleY = 1560000;
      kickerY = 400000;
      titleY = 680000;
      titleH = 820000;
      bodyY = deckTableTopEmu;
      bodyH = deckTableMaxHeightEmu;
    }

    if (slide.kicker.trim().isNotEmpty) {
      shapes.add(_textBox(5, 'Kicker', deckMarginEmu, kickerY, deckContentWidthEmu, 260000,
          [_para(slide.kicker, size: 1150, bold: true, color: _gold, spaceAfter: 0)]));
    }
    final titleSize = section
        ? 3400
        : (statement ? (kind == 'answer' ? 2600 : 2400) : _titleSize(slide.title));
    shapes.add(_textBox(6, 'Title', deckMarginEmu, titleY, deckContentWidthEmu, titleH,
        [_para(slide.title, size: titleSize, bold: true, color: _brown, face: _serif, spaceAfter: 0)]));
    shapes.add(_rect(7, 'Rule', deckMarginEmu, ruleY, 900000, 34000, _gold));

    if (slide.table != null) {
      shapes.add(_tableFrame(12, 'Table', slide.table!, deckMarginEmu, deckTableTopEmu,
          deckContentWidthEmu));
    }
    if (kind == 'contents' && slide.lines.length > 7) {
      // A long list of sections reads better in two columns than in one
      // shrinking column.
      final half = (slide.lines.length / 2).ceil();
      const colWidth = 5100000;
      shapes.add(_textBox(10, 'Body', deckMarginEmu, deckTableTopEmu, colWidth, deckTableMaxHeightEmu, [
        for (final line in slide.lines.sublist(0, half))
          _para(line, size: 1700, spaceBefore: 0, spaceAfter: 500),
      ]));
      if (slide.lines.length > half) {
        shapes.add(_textBox(15, 'Body2', deckMarginEmu + 5560000, deckTableTopEmu, colWidth,
            deckTableMaxHeightEmu, [
          for (final line in slide.lines.sublist(half))
            _para(line, size: 1700, spaceBefore: 0, spaceAfter: 500),
        ]));
      }
    } else if (slide.lines.isNotEmpty) {
      final size = statement
          ? 2100
          : (kind == 'contents' ? 1700 : (section ? 1600 : _bodySize(slide.lines)));
      shapes.add(_textBox(
        10,
        'Body',
        deckMarginEmu,
        bodyY,
        deckContentWidthEmu,
        bodyH,
        [
          for (final line in slide.lines)
            _para(line,
                size: size,
                color: _ink,
                bullet: slide.bullets,
                spaceBefore: 0,
                spaceAfter: slide.bullets ? 800 : 500),
        ],
      ));
    }
    if (slide.image != null) {
      shapes.add(_picture(11, 'Picture', 2000000, 1750000, 8200000, 3600000, 'rId3'));
      if (slide.caption.trim().isNotEmpty) {
        shapes.add(_textBox(13, 'Caption', deckMarginEmu, 5450000, deckContentWidthEmu, 340000,
            [_para(slide.caption, size: 1150, color: _muted, align: 'ctr', spaceAfter: 0)]));
      }
    }
    shapes.add(_rect(8, 'FooterRule', deckMarginEmu, 6180000, deckContentWidthEmu, 12000, 'E8DFD2'));
    shapes.add(_textBox(14, 'Number', 10200000, 6240000, 1220000, 300000,
        [_para('$number', size: 1000, color: _muted, align: 'r', spaceAfter: 0)]));
  }

  return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<p:sld $_ns><p:cSld><p:spTree>'
      '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
      '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>'
      '${shapes.join()}'
      '</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>';
}

String _notesXml(SlideText slide) {
  final body = <String>[
    if (slide.notes.trim().isNotEmpty)
      for (final line in slide.notes.split(RegExp(r'\n')))
        _para(line, size: 1400, spaceAfter: 400),
  ];
  return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<p:notes $_ns><p:cSld><p:spTree>'
      '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
      '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>'
      '${_notesBox(2, 'Notes Placeholder', 685800, 4343400, 5486400, 3200400, body)}'
      '</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:notes>';
}

const _presentationXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
    '<p:presentation xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
    'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" saveSubsetFonts="1">'
    '<p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>'
    '<p:notesMasterIdLst><p:notesMasterId r:id="rId2"/></p:notesMasterIdLst>'
    '<p:sldIdLst>__SLIDES__</p:sldIdLst>'
    '<p:sldSz cx="12192000" cy="6858000"/>'
    '<p:notesSz cx="6858000" cy="9144000"/>'
    '</p:presentation>';

const _slideMasterXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
    '<p:sldMaster $_ns><p:cSld><p:bg><p:bgPr><a:solidFill><a:srgbClr val="FFFDF9"/></a:solidFill><a:effectLst/></p:bgPr></p:bg>'
    '<p:spTree>'
    '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
    '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>'
    '</p:spTree></p:cSld>'
    '<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" '
    'accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>'
    '<p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst>'
    '<p:txStyles><p:titleStyle/><p:bodyStyle/><p:otherStyle/></p:txStyles>'
    '</p:sldMaster>';

const _slideLayoutXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
    '<p:sldLayout $_ns type="blank" preserve="1"><p:cSld name="Blank"><p:spTree>'
    '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
    '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>'
    '</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>';

const _notesMasterXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
    '<p:notesMaster $_ns><p:cSld><p:bg><p:bgRef idx="1001"><a:schemeClr val="bg1"/></p:bgRef></p:bg>'
    '<p:spTree>'
    '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
    '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>'
    '</p:spTree></p:cSld>'
    '<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" '
    'accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>'
    '<p:notesStyle><a:lvl1pPr><a:defRPr sz="1200"/></a:lvl1pPr></p:notesStyle>'
    '</p:notesMaster>';

const _themeXml = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
    '<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="MedQ">'
    '<a:themeElements>'
    '<a:clrScheme name="MedQ">'
    '<a:dk1><a:srgbClr val="2B2A26"/></a:dk1><a:lt1><a:srgbClr val="FFFDF9"/></a:lt1>'
    '<a:dk2><a:srgbClr val="3B2A18"/></a:dk2><a:lt2><a:srgbClr val="FBF7F0"/></a:lt2>'
    '<a:accent1><a:srgbClr val="7A4A20"/></a:accent1><a:accent2><a:srgbClr val="C08A3E"/></a:accent2>'
    '<a:accent3><a:srgbClr val="4B6B4A"/></a:accent3><a:accent4><a:srgbClr val="B4552F"/></a:accent4>'
    '<a:accent5><a:srgbClr val="7A7367"/></a:accent5><a:accent6><a:srgbClr val="EFE4D2"/></a:accent6>'
    '<a:hlink><a:srgbClr val="7A4A20"/></a:hlink><a:folHlink><a:srgbClr val="7A7367"/></a:folHlink>'
    '</a:clrScheme>'
    '<a:fontScheme name="MedQ">'
    '<a:majorFont><a:latin typeface="Georgia"/><a:ea typeface=""/><a:cs typeface=""/></a:majorFont>'
    '<a:minorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface=""/></a:minorFont>'
    '</a:fontScheme>'
    '<a:fmtScheme name="MedQ">'
    '<a:fillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill>'
    '<a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:fillStyleLst>'
    '<a:lnStyleLst><a:ln w="6350"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln>'
    '<a:ln w="12700"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln>'
    '<a:ln w="19050"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln></a:lnStyleLst>'
    '<a:effectStyleLst><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle>'
    '<a:effectStyle><a:effectLst/></a:effectStyle></a:effectStyleLst>'
    '<a:bgFillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill>'
    '<a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:bgFillStyleLst>'
    '</a:fmtScheme></a:themeElements></a:theme>';

String _rels(List<(String, String, String)> items) {
  final b = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">');
  for (final (id, type, target) in items) {
    b.write('<Relationship Id="$id" Type="$type" Target="$target"/>');
  }
  b.write('</Relationships>');
  return b.toString();
}

const _rel = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const _ct = 'application/vnd.openxmlformats-officedocument.presentationml';

/// The deck itself.
Uint8List buildPptx({required List<SlideText> slides}) {
  final files = <String, List<int>>{};

  final contentTypes = StringBuffer('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/ppt/presentation.xml" ContentType="$_ct.presentation.main+xml"/>'
      '<Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="$_ct.slideMaster+xml"/>'
      '<Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="$_ct.slideLayout+xml"/>'
      '<Override PartName="/ppt/notesMasters/notesMaster1.xml" ContentType="$_ct.notesMaster+xml"/>'
      '<Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>');

  final presRels = <(String, String, String)>[
    ('rId1', '$_rel/slideMaster', 'slideMasters/slideMaster1.xml'),
    ('rId2', '$_rel/notesMaster', 'notesMasters/notesMaster1.xml'),
  ];

  final slideIds = StringBuffer();
  for (var i = 0; i < slides.length; i++) {
    final n = i + 1;
    files['ppt/slides/slide$n.xml'] = utf8.encode(_slideXml(slides[i], n, slides.length));
    files['ppt/notesSlides/notesSlide$n.xml'] = utf8.encode(_notesXml(slides[i]));
    final slideRels = <(String, String, String)>[
      ('rId1', '$_rel/slideLayout', '../slideLayouts/slideLayout1.xml'),
      ('rId2', '$_rel/notesSlide', '../notesSlides/notesSlide$n.xml'),
    ];
    final picture = slides[i].image;
    if (picture != null) {
      files['ppt/media/image$n.png'] = picture;
      slideRels.add(('rId3', '$_rel/image', '../media/image$n.png'));
      contentTypes.write('<Default Extension="png" ContentType="image/png"/>');
    }
    files['ppt/slides/_rels/slide$n.xml.rels'] = utf8.encode(_rels(slideRels));
    files['ppt/notesSlides/_rels/notesSlide$n.xml.rels'] = utf8.encode(_rels([
      ('rId1', '$_rel/notesMaster', '../notesMasters/notesMaster1.xml'),
      ('rId2', '$_rel/slide', '../slides/slide$n.xml'),
    ]));
    contentTypes.write('<Override PartName="/ppt/slides/slide$n.xml" ContentType="$_ct.slide+xml"/>');
    contentTypes.write('<Override PartName="/ppt/notesSlides/notesSlide$n.xml" ContentType="$_ct.notesSlide+xml"/>');
    slideIds.write('<p:sldId id="${255 + n}" r:id="rId${100 + n}"/>');
    presRels.add(('rId${100 + n}', '$_rel/slide', 'slides/slide$n.xml'));
  }
  contentTypes.write('</Types>');
  files['[Content_Types].xml'] = utf8.encode(contentTypes.toString());

  files['_rels/.rels'] = utf8.encode(_rels([('rId1', '$_rel/officeDocument', 'ppt/presentation.xml')]));
  files['ppt/presentation.xml'] = utf8.encode(_presentationXml.replaceFirst('__SLIDES__', slideIds.toString()));
  files['ppt/_rels/presentation.xml.rels'] = utf8.encode(_rels([
    ...presRels,
    ('rId900', '$_rel/theme', 'theme/theme1.xml'),
  ]));
  files['ppt/slideMasters/slideMaster1.xml'] = utf8.encode(_slideMasterXml);
  files['ppt/slideMasters/_rels/slideMaster1.xml.rels'] = utf8.encode(_rels([
    ('rId1', '$_rel/slideLayout', '../slideLayouts/slideLayout1.xml'),
    ('rId2', '$_rel/theme', '../theme/theme1.xml'),
  ]));
  files['ppt/slideLayouts/slideLayout1.xml'] = utf8.encode(_slideLayoutXml);
  files['ppt/slideLayouts/_rels/slideLayout1.xml.rels'] = utf8.encode(_rels([
    ('rId1', '$_rel/slideMaster', '../slideMasters/slideMaster1.xml'),
  ]));
  files['ppt/notesMasters/notesMaster1.xml'] = utf8.encode(_notesMasterXml);
  files['ppt/notesMasters/_rels/notesMaster1.xml.rels'] = utf8.encode(_rels([
    ('rId1', '$_rel/theme', '../theme/theme1.xml'),
  ]));
  files['ppt/theme/theme1.xml'] = utf8.encode(_themeXml);

  final archive = Archive();
  files.forEach((name, content) {
    archive.addFile(ArchiveFile(name, content.length, content));
  });
  final out = ZipEncoder().encode(archive);
  return Uint8List.fromList(out);
}
