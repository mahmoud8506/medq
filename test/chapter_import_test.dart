import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medq/chapter_markup.dart';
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

  test('a Word heading style is preserved as a reader heading', () {
    String para(String text, {String? style}) =>
        '<w:p>${style == null ? '' : '<w:pPr><w:pStyle w:val="$style"/></w:pPr>'}'
        '<w:r><w:t>$text</w:t></w:r></w:p>';
    final doc = '<?xml version="1.0"?><w:document xmlns:w="w"><w:body>'
        '${para('Diabetes with Pregnancy', style: 'Heading1')}'
        '${para('Learning objectives', style: 'Heading2')}'
        '${para('1. Definitions and classification', style: 'Heading2')}'
        '${para('An ordinary sentence ends here.')}'
        '</w:body></w:document>';
    final drafts = parseChapters(_zip({
      '[Content_Types].xml': '<Types/>',
      'word/document.xml': doc,
    }), 'styled.docx');
    expect(drafts.length, 1);
    expect(drafts.single.title, 'Diabetes with Pregnancy');
    expect(drafts.single.body, startsWith('# Diabetes with Pregnancy'));
    expect(drafts.single.body, contains('## Learning objectives'));
    expect(drafts.single.body, contains('## 1. Definitions and classification'));
    final headings = chapterBlocks(drafts.single.body)
        .where((b) => b.heading)
        .map((b) => b.text)
        .toList();
    expect(headings, [
      'Diabetes with Pregnancy',
      'Learning objectives',
      '1. Definitions and classification',
    ]);
  });

  test('unstyled Word uses short bold headings and keeps list prose out', () {
    String para(String text, {bool bold = false}) =>
        '<w:p><w:r>${bold ? '<w:rPr><w:b/></w:rPr>' : ''}'
        '<w:t>$text</w:t></w:r></w:p>';
    final doc = '<?xml version="1.0"?><w:document xmlns:w="w"><w:body>'
        '${para('Chapter 6')}'
        '${para('Diabetes with Pregnancy', bold: true)}'
        '${para('Learning objectives', bold: true)}'
        '${para('1. Definitions and classification', bold: true)}'
        '${para('1.1 Glucose metabolism in normal pregnancy', bold: true)}'
        '${para('Diabetes develops quickly')}'
        '${para('The woman should be reviewed regularly.')}'
        '${para('B. Further assessment', bold: true)}'
        '${para('Questions', bold: true)}'
        '${para('A. This is an answer option.', bold: true)}'
        '${para('Answers', bold: true)}'
        '${para('Multiple choice questions', bold: true)}'
        '${para('B. Another answer option', bold: true)}'
        '${para('Sources and further reading', bold: true)}'
        '</w:body></w:document>';
    final drafts = parseChapters(_zip({
      '[Content_Types].xml': '<Types/>',
      'word/document.xml': doc,
    }), 'plain.docx');
    expect(drafts.length, 1);
    final headings = chapterBlocks(drafts.single.body)
        .where((b) => b.heading)
        .map((b) => b.text)
        .toList();
    expect(headings, [
      'Diabetes with Pregnancy',
      'Learning objectives',
      '1. Definitions and classification',
      '1.1 Glucose metabolism in normal pregnancy',
      'B. Further assessment',
      'Questions',
      'Answers',
      'Multiple choice questions',
      'Sources and further reading',
    ]);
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
