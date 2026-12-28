/// Builds a PowerPoint deck out of questions: one slide per question with its
/// options, then a slide with the answer, which also sits in the speaker notes
/// so the teacher sees it while presenting. Plain OOXML in a zip, so no extra
/// package and it opens in PowerPoint, Keynote and Google Slides.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// One slide's worth of content.
///
/// [kind] picks the layout: `cover` for the deck's opening slide, `question`
/// for a question slide, `answer` for the slide that follows it. [kicker] is the
/// small line above the title, such as "Question 4 of 20".
class SlideText {
  final String title;
  final List<String> lines;
  final String notes;
  final String kind;
  final String kicker;
  final String footer;

  /// A picture shown on the slide, with the caption printed under it.
  final Uint8List? image;
  final String caption;

  const SlideText({
    required this.title,
    this.lines = const [],
    this.notes = '',
    this.kind = 'question',
    this.kicker = '',
    this.footer = '',
    this.image,
    this.caption = '',
  });
}

const _ns = 'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
    'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
    'xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"';

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String _para(String text, {int size = 2000, bool bold = false, int spaceAfter = 600, String color = '2B2A26'}) {
  return '<a:p><a:pPr><a:spcAft><a:spcPts val="$spaceAfter"/></a:spcAft></a:pPr>'
      '<a:r><a:rPr lang="en-US" sz="$size" b="${bold ? 1 : 0}" dirty="0">'
      '<a:solidFill><a:srgbClr val="$color"/></a:solidFill></a:rPr>'
      '<a:t>${_esc(text)}</a:t></a:r></a:p>';
}

String _textBox(int id, String name, int x, int y, int cx, int cy, List<String> paragraphs) {
  return '<p:sp><p:nvSpPr><p:cNvPr id="$id" name="$name"/><p:cNvSpPr txBox="1"/><p:nvPr/></p:nvSpPr>'
      '<p:spPr><a:xfrm><a:off x="$x" y="$y"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
      '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/></p:spPr>'
      '<p:txBody><a:bodyPr wrap="square" lIns="91440" tIns="45720" rIns="91440" bIns="45720"><a:normAutofit/></a:bodyPr>'
      '<a:lstStyle/>${paragraphs.join()}</p:txBody></p:sp>';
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

/// A filled rectangle, the deck's header band and footer rule.
String _rect(int id, String name, int x, int y, int cx, int cy, String color) {
  return '<p:sp><p:nvSpPr><p:cNvPr id="$id" name="$name"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr>'
      '<p:spPr><a:xfrm><a:off x="$x" y="$y"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
      '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom>'
      '<a:solidFill><a:srgbClr val="$color"/></a:solidFill><a:ln><a:noFill/></a:ln></p:spPr></p:sp>';
}

/// Paragraph with no spacing of its own, for the header band and footer.
String _plain(String text, {int size = 1400, bool bold = false, String color = 'FFFDF9', String align = 'l'}) {
  return '<a:p><a:pPr algn="$align"><a:spcBef><a:spcPts val="0"/></a:spcBef>'
      '<a:spcAft><a:spcPts val="0"/></a:spcAft></a:pPr>'
      '<a:r><a:rPr lang="en-US" sz="$size" b="${bold ? 1 : 0}" dirty="0">'
      '<a:solidFill><a:srgbClr val="$color"/></a:solidFill></a:rPr>'
      '<a:t>${_esc(text)}</a:t></a:r></a:p>';
}

// The deck's sheet: a cream page, a brown band across the top carrying the
// title, a generous text column, and a quiet footer with the deck name and the
// slide number. Same design language as the post card export.
const _cream = 'FFFDF9';
const _brown = '8C5A2B';
const _gold = 'C98A2E';
const _ink = '2B2A26';
const _muted = '7A7367';
const _sand = 'F3EADA';

String _picture(int id, String name, int x, int y, int cx, int cy, String relId) {
  return '<p:pic><p:nvPicPr><p:cNvPr id="$id" name="$name"/><p:cNvPicPr/><p:nvPr/></p:nvPicPr>'
      '<p:blipFill><a:blip r:embed="$relId"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>'
      '<p:spPr><a:xfrm><a:off x="$x" y="$y"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
      '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr></p:pic>';
}

String _slideXml(SlideText slide, int number, int total) {
  final cover = slide.kind == 'cover';
  final answer = slide.kind == 'answer';
  final bandColor = answer ? _gold : _brown;
  final body = <String>[
    if (slide.kicker.trim().isNotEmpty)
      _plain(slide.kicker, size: 1200, color: 'F6E7D2'),
    _plain(slide.title, size: cover ? 3600 : 2400, bold: true, color: _cream),
  ];
  final shapes = <String>[
    _rect(3, 'Page', 0, 0, 12192000, 6858000, _cream),
    _rect(4, 'Band', 0, 0, 12192000, cover ? 2600000 : 1500000, bandColor),
    if (!cover) _rect(5, 'Rule', 0, 1500000, 12192000, 30000, _sand),
    _textBox(6, 'Content', 762000, cover ? 620000 : 240000, 10668000, cover ? 1500000 : 1120000, body),
    if (slide.lines.isNotEmpty)
      _textBox(
        7,
        'Body',
        762000,
        cover ? 3500000 : 1800000,
        10668000,
        cover ? 2400000 : 3900000,
        [
          for (final line in slide.lines)
            _para(line, size: cover ? 1800 : 1600, spaceAfter: 600, color: _ink),
        ],
      ),
    if (slide.image != null) ...[
      _picture(11, 'Picture', 2200000, 1900000, 7800000, 3500000, 'rId3'),
      if (slide.caption.trim().isNotEmpty)
        _textBox(12, 'Caption', 1400000, 5480000, 9400000, 400000,
            [_plain(slide.caption, size: 1100, color: _muted, align: 'ctr')]),
    ],
    _rect(8, 'FooterRule', 762000, 6180000, 10668000, 12000, 'E8DFD2'),
    _textBox(9, 'Footer', 762000, 6280000, 8000000, 400000,
        [_plain(slide.footer, size: 1000, color: _muted)]),
    _textBox(10, 'Number', 10000000, 6280000, 1400000, 400000,
        [_plain('$number / $total', size: 1000, color: _muted, align: 'r')]),
  ];
  return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n'
      '<p:sld $_ns><p:cSld><p:spTree>'
      '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
      '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>'
      '${shapes.join()}'
      '</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>';
}

String _notesXml(SlideText slide) {
  final body = <String>[
    if (slide.notes.trim().isNotEmpty) _para(slide.notes, size: 1400, spaceAfter: 400),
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
    '<a:accent1><a:srgbClr val="8C5A2B"/></a:accent1><a:accent2><a:srgbClr val="C98A2E"/></a:accent2>'
    '<a:accent3><a:srgbClr val="4B6B4A"/></a:accent3><a:accent4><a:srgbClr val="B4552F"/></a:accent4>'
    '<a:accent5><a:srgbClr val="7A7367"/></a:accent5><a:accent6><a:srgbClr val="E8DFD2"/></a:accent6>'
    '<a:hlink><a:srgbClr val="8C5A2B"/></a:hlink><a:folHlink><a:srgbClr val="7A7367"/></a:folHlink>'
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
