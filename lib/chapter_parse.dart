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
  if (RegExp(r'^\d{1,2}\s*[.)\-]\s*\S').hasMatch(t) && t.length < 90) return true;
  if (bold && !t.endsWith('.') && t.split(' ').length <= 12) return true;
  return false;
}

List<ChapterDraft> _fromDocx(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes, verify: false);
  final file = archive.files.where((f) => f.name == 'word/document.xml').firstOrNull;
  if (file == null) return const [];
  final content = file.content;
  final xmlText = utf8.decode(content as List<int>, allowMalformed: true);
  final doc = XmlDocument.parse(xmlText);
  final drafts = <ChapterDraft>[];
  String? title;
  final body = <String>[];
  var tables = 0;

  void flush() {
    if (title == null && body.isEmpty && tables == 0) return;
    drafts.add(ChapterDraft(
      (title ?? 'Chapter ${drafts.length + 1}').trim(),
      body.join('\n\n').trim(),
      tables: tables,
    ));
    title = null;
    body.clear();
    tables = 0;
  }

  for (final node in doc.findAllElements('w:body').firstOrNull?.children ?? const <XmlNode>[]) {
    if (node is! XmlElement) continue;
    if (node.localName == 'p') {
      final style = node
              .findAllElements('w:pStyle')
              .firstOrNull
              ?.getAttribute('w:val') ??
          '';
      var bold = false;
      final buf = StringBuffer();
      for (final r in node.findAllElements('w:r')) {
        if (r.findElements('w:rPr').any((e) => e.findElements('w:b').isNotEmpty)) {
          bold = true;
        }
        for (final t in r.findElements('w:t')) {
          buf.write(t.innerText);
        }
      }
      final text = buf.toString().trim();
      if (text.isEmpty) continue;
      final heading = style.toLowerCase().contains('heading') ||
          style.toLowerCase() == 'title' ||
          _looksLikeHeading(text, bold: bold);
      if (heading) {
        flush();
        title = text;
      } else {
        body.add(text);
      }
    } else if (node.localName == 'tbl') {
      final rows = <String>[];
      for (final tr in node.findElements('w:tr')) {
        final cells = <String>[];
        for (final tc in tr.findElements('w:tc')) {
          cells.add(tc.findAllElements('w:t').map((e) => e.innerText).join(' ').trim());
        }
        if (cells.isNotEmpty) rows.add(cells.join(' | '));
      }
      if (rows.isNotEmpty) {
        tables++;
        body.add(rows.join('\n'));
      }
    }
  }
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
