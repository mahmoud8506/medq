import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

/// Reading chapters out of a file: one chapter per heading in a Word file, per
/// spine entry in an EPUB, per heading line in a plain text file. Kept free of
/// Flutter so the readers can be checked on their own.

class ChapterDraft {
  final String title;
  final String body;
  final int tables;
  bool keep;

  ChapterDraft(this.title, this.body, {this.tables = 0, this.keep = true});
}

/// One chapter per heading in a Word file, per spine entry in an EPUB, or per
/// heading line in a plain text file.
List<ChapterDraft> parseChapters(Uint8List bytes, String fileName) {
  final name = fileName.toLowerCase();
  if (name.endsWith('.docx')) return _fromDocx(bytes);
  if (name.endsWith('.epub')) return _fromEpub(bytes);
  return _fromText(utf8.decode(bytes, allowMalformed: true));
}

bool _looksLikeHeading(String text, {bool bold = false}) {
  final t = text.trim();
  if (t.isEmpty || t.length > 120) return false;
  if (RegExp(r'^(chapter|unit|part|section|فصل|الفصل|الباب|الوحدة)\b', caseSensitive: false)
      .hasMatch(t)) {
    return true;
  }
  if (RegExp(r'^\d{1,2}\s*[.)\-]\s*\S').hasMatch(t) &&
      t.length < 60 &&
      !t.endsWith('.')) {
    return true;
  }
  if (bold && !t.endsWith('.') && t.split(' ').length <= 12) return true;
  return false;
}

bool _shortTitleLike(String text) {
  final t = text.trim();
  if (t.isEmpty || t.length > 90 || RegExp(r'[.!?;,:]$').hasMatch(t)) {
    return false;
  }
  if (t.contains(',') || t.contains('&') || t.contains('·')) return false;
  final words = t.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.length > 9) return false;
  const sentenceStarts = {
    'the', 'a', 'an', 'this', 'these', 'those', 'it', 'they', 'we', 'i', 'you',
    'he', 'she', 'patients', 'women', 'because', 'while', 'although', 'since',
    'if', 'when', 'after', 'before',
  };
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
  final first = words.first.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
  if (sentenceStarts.contains(first) ||
      words.skip(1).take(4).any((word) =>
          sentenceVerbs.contains(word.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '')))) {
    return false;
  }
  final initial = words.first.runes.first;
  return initial >= 65 && initial <= 90;
}

bool _isBoldOnlyHeading(XmlElement paragraph, String text) {
  if (!_shortTitleLike(text) && !_sectionHeading(text)) return false;
  final title = text.trim().toLowerCase();
  if (RegExp(r'^(table|box)\s+\d+\b').hasMatch(title)) return false;
  var hasText = false;
  for (final run in paragraph.findAllElements('w:r')) {
    final runText = run.findAllElements('w:t').map((t) => t.innerText).join();
    if (runText.trim().isEmpty) continue;
    hasText = true;
    final bold = run.findAllElements('w:b').firstOrNull;
    if (bold == null) return false;
    final value = (bold.getAttribute('w:val') ?? '').toLowerCase();
    if (value == '0' || value == 'false' || value == 'off') return false;
  }
  return hasText;
}

/// A numbered section heading in a Word file that carries no heading styles:
/// "8.3 Nutrition, exercise and weight", "1. Definitions", or a short line set
/// in capitals. It has to be short, it must not be a finished sentence, and it
/// must not run on like the numbered points of a list.
bool _sectionHeading(String text) {
  final t = text.trim();
  if (t.isEmpty || t.length > 90) return false;
  if (RegExp(r'[.!?;,:]$').hasMatch(t)) return false;
  final words = t.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return false;
  // 8.3 Title, 8. Title, 1.2.3 Title
  if (RegExp(r'^\d{1,2}(\.\d{1,2})*\.?\s+\S').hasMatch(t) && words.length <= 12) {
    return true;
  }
  // A short line in capitals, at least two words, never a single acronym.
  final letters = t.replaceAll(RegExp(r'[^A-Za-z]'), '');
  if (words.length >= 2 &&
      letters.length >= 6 &&
      t == t.toUpperCase() &&
      words.length <= 10 &&
      !t.contains('&') &&
      !t.contains('·')) {
    return true;
  }
  return false;
}

List<ChapterDraft> _fromDocx(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes, verify: false);
  final file =
      archive.files.where((f) => f.name == 'word/document.xml').firstOrNull;
  if (file == null) return const [];
  final xmlText = utf8.decode(file.content as List<int>, allowMalformed: true);
  final doc = XmlDocument.parse(xmlText);
  final root = doc.findAllElements('w:body').firstOrNull;
  if (root == null) return const [];

  // A Word file marks its headings with a paragraph style or an outline level.
  // When it does, that is the only thing that opens a chapter: guessing from
  // the shape of a line turned ordinary paragraphs into chapters and threw
  // their text away.
  final styledHeadings = root.findAllElements('w:p').any((p) {
    final style =
        p.findAllElements('w:pStyle').firstOrNull?.getAttribute('w:val') ?? '';
    final s = style.toLowerCase();
    final outline = p.findAllElements('w:outlineLvl').firstOrNull?.getAttribute('w:val');
    final level = outline == null ? null : int.tryParse(outline);
    return s.contains('heading') ||
        s == 'title' ||
        s == 'subtitle' ||
        (level != null && level >= 0 && level < 9);
  });

  final drafts = <ChapterDraft>[];
  String? title;
  final lines = <String>[];
  var tables = 0;
  var inAssessment = false;

  void updateOutlineContext(String text) {
    final key = text.trim().toLowerCase();
    if (const {'questions', 'answers', 'multiple choice questions'}.contains(key)) {
      inAssessment = true;
    } else if (key == 'sources and further reading') {
      inAssessment = false;
    }
  }

  bool isAssessmentHeading(String text) => const {
        'questions',
        'answers',
        'multiple choice questions',
        'sources and further reading',
      }.contains(text.trim().toLowerCase());

  void flush() {
    if (title == null && lines.isEmpty && tables == 0) return;
    drafts.add(ChapterDraft(
      (title ?? 'Chapter ${drafts.length + 1}').trim(),
      lines.join('\n\n').trim(),
      tables: tables,
    ));
    title = null;
    lines.clear();
    tables = 0;
  }

  /// How deep a heading is: 1 for a chapter title, 2 and more for a section
  /// inside the chapter, 0 when the paragraph is not a heading at all.
  int headingLevel(XmlElement p) {
    final style =
        p.findAllElements('w:pStyle').firstOrNull?.getAttribute('w:val') ?? '';
    final s = style.toLowerCase();
    final outline =
        p.findAllElements('w:outlineLvl').firstOrNull?.getAttribute('w:val');
    final level = outline == null ? null : int.tryParse(outline);
    if (s == 'title') return 1;
    final digit = RegExp(r'(\d+)').firstMatch(s)?.group(1);
    if (s.contains('heading')) return int.tryParse(digit ?? '1') ?? 1;
    if (level != null && level >= 0 && level < 9) return level + 1;
    return 0;
  }

  String textOf(XmlElement p) {
    final buf = StringBuffer();
    // Every run of the paragraph, wherever it sits: a plain run, a tracked
    // insertion, a hyperlink or a field. Reading only the direct children of
    // the paragraph lost text that Word had wrapped.
    for (final t in p.findAllElements('w:t')) {
      buf.write(t.innerText);
    }
    return buf.toString().trim();
  }

  void addParagraph(XmlElement p) {
    final text = textOf(p);
    if (text.isEmpty) return;
    if (styledHeadings) {
      final level = headingLevel(p);
      if (level == 1) {
        // Only a chapter-level heading starts a new chapter: a section
        // heading belongs inside the chapter it is in. Keep the title as a
        // marked body heading too, so it is available in the reader outline.
        flush();
        title = text;
        lines.add('# $text');
        inAssessment = false;
        return;
      }
      if (level >= 2) {
        lines.add('## $text');
        updateOutlineContext(text);
        return;
      }
      if (!inAssessment && _isBoldOnlyHeading(p, text)) {
        lines.add('## $text');
        updateOutlineContext(text);
        return;
      }
      if (inAssessment && isAssessmentHeading(text)) {
        lines.add('## $text');
        updateOutlineContext(text);
        return;
      }
      lines.add(text);
      return;
    }
    // With no heading styles to go on, only a line that says it is a chapter
    // starts one. Guessing from the shape of a line turned every numbered
    // section of a well-structured file into a chapter of its own.
    if (RegExp(r'^(chapter|unit|part|section|فصل|الفصل|الباب|الوحدة)\b',
            caseSensitive: false)
        .hasMatch(text)) {
      flush();
      title = text;
      inAssessment = false;
    } else if (inAssessment && isAssessmentHeading(text)) {
      lines.add('## $text');
      updateOutlineContext(text);
    } else if (!inAssessment &&
        (_sectionHeading(text) || _isBoldOnlyHeading(p, text))) {
      // Store actual section headings in the same small markup the reader
      // uses. This covers style-less Word files with bold-only headings.
      lines.add('## $text');
      updateOutlineContext(text);
    } else {
      lines.add(text);
    }
  }

  void addTable(XmlElement tbl) {
    final rows = <String>[];
    for (final tr in tbl.findElements('w:tr')) {
      final cells = <String>[];
      for (final tc in tr.findElements('w:tc')) {
        final text = tc
            .findAllElements('w:p')
            .map(textOf)
            .where((t) => t.isNotEmpty)
            .join(' ')
            .trim();
        cells.add(text);
      }
      if (cells.any((c) => c.isNotEmpty)) {
        rows.add('| ${cells.join(' | ')} |');
      }
    }
    if (rows.isEmpty) return;
    tables++;
    lines.add(rows.join('\n'));
  }

  // The body is walked, not scanned flat: Word puts real paragraphs inside
  // content controls, smart tags and tracked changes, and a flat pass over the
  // body's children skipped every one of them.
  void walk(XmlElement node) {
    for (final child in node.children) {
      if (child is! XmlElement) continue;
      switch (child.localName) {
        case 'p':
          addParagraph(child);
        case 'tbl':
          addTable(child);
        case 'sectPr':
          break;
        default:
          walk(child);
      }
    }
  }

  walk(root);
  flush();
  return drafts;
}

List<ChapterDraft> _fromText(String text) {
  final drafts = <ChapterDraft>[];
  String? title;
  final body = <String>[];
  final para = <String>[];

  void endParagraph() {
    if (para.isEmpty) return;
    body.add(para.join(' ').trim());
    para.clear();
  }

  void flush() {
    endParagraph();
    if (title == null && body.isEmpty) return;
    drafts.add(ChapterDraft(
      (title ?? 'Chapter ${drafts.length + 1}').trim(),
      body.join('\n\n').trim(),
    ));
    title = null;
    body.clear();
  }

  for (final line in text.split(RegExp(r'\r?\n'))) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) {
      endParagraph();
      continue;
    }
    // A heading line opens a chapter whether or not a blank line came before
    // it: a text file exported from Word often has none.
    if (_looksLikeHeading(trimmed)) {
      flush();
      title = trimmed;
      continue;
    }
    para.add(trimmed);
  }
  flush();
  return drafts;
}

List<ChapterDraft> _fromEpub(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes, verify: false);
  Map<String, ArchiveFile> files = {
    for (final f in archive.files) f.name: f,
  };
  String textOf(String path) {
    final f = files[path];
    if (f == null) return '';
    return utf8.decode(f.content as List<int>, allowMalformed: true);
  }

  // container.xml points at the package document, which lists the reading order.
  var opfPath = '';
  try {
    final container = XmlDocument.parse(textOf('META-INF/container.xml'));
    opfPath = container
            .findAllElements('rootfile')
            .firstOrNull
            ?.getAttribute('full-path') ??
        '';
  } catch (_) {}
  if (opfPath.isEmpty) {
    opfPath = files.keys.where((k) => k.toLowerCase().endsWith('.opf')).firstOrNull ?? '';
  }
  if (opfPath.isEmpty) return _epubByFiles(files);
  final base = opfPath.contains('/') ? opfPath.substring(0, opfPath.lastIndexOf('/') + 1) : '';

  final drafts = <ChapterDraft>[];
  try {
    final opf = XmlDocument.parse(textOf(opfPath));
    final manifest = <String, String>{};
    for (final item in opf.findAllElements('item')) {
      final id = item.getAttribute('id');
      final href = item.getAttribute('href');
      if (id != null && href != null) manifest[id] = href;
    }
    final spine = <String>[];
    for (final itemref in opf.findAllElements('itemref')) {
      final idref = itemref.getAttribute('idref');
      if (idref != null && manifest.containsKey(idref)) spine.add(manifest[idref]!);
    }
    for (var i = 0; i < spine.length; i++) {
      final href = spine[i].split('#').first;
      final path = Uri.decodeFull('$base$href');
      final html = textOf(path);
      if (html.trim().isEmpty) continue;
      final title = _epubTitle(html, i + 1);
      final body = _epubText(html);
      if (body.trim().isEmpty) continue;
      drafts.add(ChapterDraft(title, body.trim()));
    }
  } catch (_) {
    return _epubByFiles(files);
  }
  // A package document that names no reading order still has its pages.
  if (drafts.isEmpty) return _epubByFiles(files);
  return drafts;
}

/// Every XHTML page in the file, in name order: the fallback for an EPUB whose
/// package document is missing or names no spine.
List<ChapterDraft> _epubByFiles(Map<String, ArchiveFile> files) {
  final pages = files.keys
      .where((k) => RegExp(r'\.x?html?$', caseSensitive: false).hasMatch(k))
      .toList()
    ..sort();
  final drafts = <ChapterDraft>[];
  for (var i = 0; i < pages.length; i++) {
    final f = files[pages[i]]!;
    final html = utf8.decode(f.content as List<int>, allowMalformed: true);
    final body = _epubText(html).trim();
    if (body.isEmpty) continue;
    drafts.add(ChapterDraft(_epubTitle(html, i + 1), body));
  }
  return drafts;
}

String _epubTitle(String html, int index) {
  try {
    final doc = XmlDocument.parse(_wellFormed(html));
    final h = doc.findAllElements('h1').firstOrNull ??
        doc.findAllElements('h2').firstOrNull ??
        doc.findAllElements('title').firstOrNull;
    final text = h?.innerText.trim() ?? '';
    if (text.isNotEmpty && text.length <= 120) return text;
  } catch (_) {}
  return 'Chapter $index';
}

String _epubText(String html) {
  try {
    final doc = XmlDocument.parse(_wellFormed(html));
    final blocks = <String>[];
    for (final el in doc.findAllElements('p')) {
      final t = el.innerText.trim();
      if (t.isNotEmpty) blocks.add(t);
    }
    return blocks.join('\n\n');
  } catch (_) {
    return html
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .trim();
  }
}

/// EPUB content documents are XHTML, which usually parses as XML once the
/// named entities are resolved.
String _wellFormed(String html) {
  var s = html;
  s = s.replaceAll(RegExp(r'<!DOCTYPE[^>]*>', caseSensitive: false), '');
  s = s.replaceAll('&nbsp;', '&#160;');
  s = s.replaceAll('&mdash;', '&#8212;');
  s = s.replaceAll('&ndash;', '&#8211;');
  s = s.replaceAll('&hellip;', '&#8230;');
  s = s.replaceAll('&rsquo;', '&#8217;');
  s = s.replaceAll('&lsquo;', '&#8216;');
  s = s.replaceAll('&rdquo;', '&#8221;');
  s = s.replaceAll('&ldquo;', '&#8220;');
  return s;
}
