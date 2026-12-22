/// Writes a simple Word .docx: headings, paragraphs and page breaks on A4.
///
/// Word documents are a zip of XML parts, so this reuses the same archive
/// package the Excel writer uses and keeps the markup to what a printable exam
/// paper needs.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

enum DocAlign { left, center, right, justify }

class DocBlock {
  final String text;
  final bool bold;
  final bool italic;
  final int size; // half-points: 24 = 12pt
  final DocAlign align;
  final int spaceAfter; // twips
  final bool pageBreakBefore;
  const DocBlock(
    this.text, {
    this.bold = false,
    this.italic = false,
    this.size = 22,
    this.align = DocAlign.left,
    this.spaceAfter = 80,
    this.pageBreakBefore = false,
  });
}

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

String _jc(DocAlign a) => switch (a) {
      DocAlign.center => 'center',
      DocAlign.right => 'right',
      DocAlign.justify => 'both',
      DocAlign.left => 'left',
    };

String _paragraph(DocBlock b) {
  final runs = <String>[];
  // Blank lines are their own paragraph; otherwise split on newlines.
  final lines = b.text.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final br = i == 0 ? '' : '<w:r><w:br/></w:r>';
    runs.add(
      '$br<w:r><w:rPr>'
      '${b.bold ? '<w:b/>' : ''}${b.italic ? '<w:i/>' : ''}'
      '<w:sz w:val="${b.size}"/><w:szCs w:val="${b.size}"/>'
      '</w:rPr><w:t xml:space="preserve">${_esc(line)}</w:t></w:r>',
    );
  }
  final pageBreak = b.pageBreakBefore ? '<w:r><w:br w:type="page"/></w:r>' : '';
  return '<w:p><w:pPr><w:jc w:val="${_jc(b.align)}"/>'
      '<w:spacing w:after="${b.spaceAfter}" w:line="288" w:lineRule="auto"/>'
      '</w:pPr>$pageBreak${runs.join()}</w:p>';
}

/// Builds a .docx from a list of blocks.
Uint8List buildDocx(List<DocBlock> blocks) {
  final body = StringBuffer();
  for (final b in blocks) {
    body.write(_paragraph(b));
  }
  final document = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
      '<w:body>$body'
      '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
      '<w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134" w:header="709" w:footer="709" w:gutter="0"/>'
      '</w:sectPr></w:body></w:document>';

  final files = <String, String>{
    '[Content_Types].xml': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
        '</Types>',
    '_rels/.rels': '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
        '</Relationships>',
    'word/document.xml': document,
  };

  final archive = Archive();
  files.forEach((name, body) {
    final bytes = utf8.encode(body);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  });
  return Uint8List.fromList(ZipEncoder().encode(archive)!);
}
