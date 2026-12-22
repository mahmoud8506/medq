import 'dart:convert';
import 'dart:typed_data';

/// A very small PDF writer for MedQ's printed output: A4 pages of plain text
/// lines, with bold headings. It writes the minimum a PDF needs (catalog,
/// pages, one content stream per page, Helvetica fonts) so the app can hand
/// out a real .pdf without pulling in a full PDF engine.
///
/// Only Latin text is drawn: the standard PDF fonts carry no Arabic glyphs, so
/// non-Latin characters are replaced with '?' rather than printing garbage.
class PdfDoc {
  final String title;
  final List<_Line> _lines = [];

  PdfDoc({required this.title});

  void heading(String text, {double size = 14}) => _lines.add(_Line(text, size, true, gapAfter: 6));
  void text(String value, {double size = 10}) => _lines.add(_Line(value, size, false));
  void space([double height = 8]) => _lines.add(_Line('', 1, false, gapAfter: height));

  Uint8List build() {
    const pageWidth = 595.0;
    const pageHeight = 842.0;
    const margin = 48.0;
    final usable = pageHeight - margin * 2;

    // Lay the lines out into pages.
    final pages = <List<_Placed>>[];
    var current = <_Placed>[];
    var y = pageHeight - margin;
    for (final line in _lines) {
      final wrapped = _wrap(line.text, line.size, pageWidth - margin * 2);
      for (final part in wrapped) {
        final needed = line.size * 1.45;
        if (y - needed < margin) {
          pages.add(current);
          current = <_Placed>[];
          y = pageHeight - margin;
        }
        y -= needed;
        current.add(_Placed(part, line.size, line.bold, y));
      }
      y -= line.gapAfter;
    }
    if (current.isNotEmpty || pages.isEmpty) pages.add(current);

    final objects = <String>[];
    // 1 catalog, 2 pages, 3 font regular, 4 font bold, then page + content pairs.
    final pageIds = <int>[];
    for (var i = 0; i < pages.length; i++) {
      pageIds.add(5 + i * 2);
    }
    objects.add('<< /Type /Catalog /Pages 2 0 R >>');
    objects.add('<< /Type /Pages /Kids [${pageIds.map((id) => '$id 0 R').join(' ')}] /Count ${pages.length} >>');
    objects.add('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>');
    objects.add('<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>');

    for (var i = 0; i < pages.length; i++) {
      final content = StringBuffer();
      for (final p in pages[i]) {
        content.write('BT /${p.bold ? 'F2' : 'F1'} ${p.size} Tf ${margin.toStringAsFixed(1)} ${p.y.toStringAsFixed(1)} Td ');
        content.write('(${_escape(p.text)}) Tj ET\n');
      }
      final stream = content.toString();
      objects.add('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $pageWidth $pageHeight] '
          '/Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> /Contents ${pageIds[i] + 1} 0 R >>');
      objects.add('<< /Length ${stream.length} >>\nstream\n$stream\nendstream');
    }

    final out = StringBuffer('%PDF-1.4\n');
    final offsets = <int>[];
    for (var i = 0; i < objects.length; i++) {
      offsets.add(out.length);
      out.write('${i + 1} 0 obj\n${objects[i]}\nendobj\n');
    }
    final xrefPos = out.length;
    out.write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n');
    for (final o in offsets) {
      out.write('${o.toString().padLeft(10, '0')} 00000 n \n');
    }
    out.write('trailer\n<< /Size ${objects.length + 1} /Root 1 0 R /Info << /Title (${_escape(title)}) >> >>\n');
    out.write('startxref\n$xrefPos\n%%EOF');
    return Uint8List.fromList(latin1.encode(out.toString()));
  }

  List<String> _wrap(String value, double size, double maxWidth) {
    if (value.isEmpty) return [''];
    final perChar = size * 0.5;
    final maxChars = (maxWidth / perChar).floor().clamp(20, 200);
    final words = value.replaceAll('\n', ' ').split(' ');
    final lines = <String>[];
    var line = StringBuffer();
    for (final w in words) {
      if (line.isEmpty) {
        line.write(w);
      } else if (line.length + 1 + w.length <= maxChars) {
        line.write(' $w');
      } else {
        lines.add(line.toString());
        line = StringBuffer(w);
      }
    }
    if (line.isNotEmpty) lines.add(line.toString());
    return lines;
  }

  String _escape(String s) {
    final buffer = StringBuffer();
    for (final rune in s.runes) {
      final ch = rune >= 32 && rune <= 126 ? String.fromCharCode(rune) : '?';
      if (ch == '(' || ch == ')' || ch == r'\') buffer.write(r'\');
      buffer.write(ch);
    }
    return buffer.toString();
  }
}

class _Line {
  final String text;
  final double size;
  final bool bold;
  final double gapAfter;
  _Line(this.text, this.size, this.bold, {this.gapAfter = 2});
}

class _Placed {
  final String text;
  final double size;
  final bool bold;
  final double y;
  _Placed(this.text, this.size, this.bold, this.y);
}
