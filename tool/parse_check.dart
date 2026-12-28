import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:medq/chapter_parse.dart';

Uint8List zip(Map<String, String> entries) {
  final a = Archive();
  entries.forEach((name, body) {
    final b = utf8.encode(body);
    a.addFile(ArchiveFile(name, b.length, b));
  });
  return Uint8List.fromList(ZipEncoder().encode(a));
}

void main() {
  String para(String t, {bool h = false}) =>
      '<w:p>${h ? '<w:pPr><w:pStyle w:val="Heading1"/></w:pPr>' : ''}'
      '<w:r><w:t>$t</w:t></w:r></w:p>';
  final docx = zip({
    '[Content_Types].xml': '<Types/>',
    'word/document.xml': '<?xml version="1.0"?><w:document xmlns:w="w"><w:body>'
        '${para('Booking visit', h: true)}'
        '${para('The first visit confirms the dates and takes the history.')}'
        '${para('Hypertensive disorders', h: true)}'
        '${para('Pre-eclampsia is hypertension after twenty weeks.')}'
        '</w:body></w:document>',
  });
  final d = parseChapters(docx, 'ANC.docx');
  print('DOCX chapters: ${d.length} -> ${d.map((e) => e.title).toList()}');

  String html(String h1, String p) => '<html><body><h1>$h1</h1><p>$p</p></body></html>';
  final epub = zip({
    'mimetype': 'application/epub+zip',
    'META-INF/container.xml': '<?xml version="1.0"?><container/>',
    'OEBPS/content.opf': '<?xml version="1.0"?><package/>',
    'OEBPS/c1.xhtml': html('Booking visit', 'Dates are confirmed.'),
    'OEBPS/c2.xhtml': html('Diabetes in pregnancy', 'Screen at 24 weeks.'),
  });
  final e = parseChapters(epub, 'ANC.epub');
  print('EPUB chapters: ${e.length} -> ${e.map((x) => x.title).toList()}');

  final txt = Uint8List.fromList(utf8.encode(
      'Chapter 1 - Booking visit\nThe first visit confirms the dates.\n'
      'Chapter 2 - Diabetes\nScreen at 24 weeks.\n'));
  final t = parseChapters(txt, 'notes.txt');
  print('TXT chapters: ${t.length} -> ${t.map((x) => x.title).toList()}');
  print('body sample: ${e.isEmpty ? '' : e[1].body}');
}
