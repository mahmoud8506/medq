import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medq/ui/chapter_import.dart';

Uint8List _zip(Map<String, String> entries) {
  final a = Archive();
  entries.forEach((name, body) {
    final bytes = utf8.encode(body);
    a.addFile(ArchiveFile(name, bytes.length, bytes));
  });
  return Uint8List.fromList(ZipEncoder().encode(a));
}

void main() {
  test('a Word file splits into chapters by its headings', () {
    String para(String text, {bool heading = false}) =>
        '<w:p>${heading ? '<w:pPr><w:pStyle w:val="Heading1"/></w:pPr>' : ''}'
        '<w:r><w:t>$text</w:t></w:r></w:p>';
    final doc = '<?xml version="1.0"?><w:document xmlns:w="w"><w:body>'
        '${para('Booking visit', heading: true)}'
        '${para('The first visit confirms the dates and takes the history.')}'
        '${para('Blood pressure is measured at every visit.')}'
        '${para('Hypertensive disorders', heading: true)}'
        '${para('Pre-eclampsia is defined by hypertension after twenty weeks.')}'
        '</w:body></w:document>';
    final bytes = _zip({
      '[Content_Types].xml': '<Types/>',
      'word/document.xml': doc,
    });
    final drafts = parseChapters(bytes, 'ANC.docx');
    expect(drafts.length, 2);
    expect(drafts[0].title, 'Booking visit');
    expect(drafts[0].body, contains('confirms the dates'));
    expect(drafts[1].title, 'Hypertensive disorders');
  });

  test('an EPUB splits into chapters by its spine', () {
    String html(String h1, String p) =>
        '<html><body><h1>$h1</h1><p>$p</p></body></html>';
    final bytes = _zip({
      'mimetype': 'application/epub+zip',
      'META-INF/container.xml': '<?xml version="1.0"?><container/>',
      'OEBPS/content.opf': '<?xml version="1.0"?><package/>',
      'OEBPS/c1.xhtml': html('Booking visit', 'Dates are confirmed.'),
      'OEBPS/c2.xhtml': html('Diabetes in pregnancy', 'Screen at 24 weeks.'),
    });
    final drafts = parseChapters(bytes, 'ANC.epub');
    expect(drafts.length, 2);
    expect(drafts[0].title, 'Booking visit');
    expect(drafts[1].body, contains('24 weeks'));
  });

  test('a plain text file splits on heading lines', () {
    final bytes = Uint8List.fromList(utf8.encode(
        'Chapter 1 - Booking visit\nThe first visit confirms the dates.\n'
        'Chapter 2 - Diabetes\nScreen at 24 weeks.\n'));
    final drafts = parseChapters(bytes, 'notes.txt');
    expect(drafts.length, 2);
    expect(drafts[0].title, contains('Booking'));
  });
}
