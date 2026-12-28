import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// MedQ's printable output: A4 pages written with a bundled font that carries
/// Arabic as well as Latin, so Arabic module and topic names print properly
/// instead of turning into question marks. Content is either flowing text or a
/// real table with the copper palette and a bar that shows each row's share.
class PdfDoc {
  final String title;
  final bool landscape;
  final List<Object> _items = [];
  /// Indexes in [_items] where a new page starts, so a document can put one
  /// week (or one station) on each page and still flow inside a page.
  final List<int> _breaks = [];

  PdfDoc({required this.title, this.landscape = false});

  void pageBreak() => _breaks.add(_items.length);

  void heading(String text, {double size = 14}) => _items.add(_Line(text, size, true, gapAfter: 6));
  void text(String value, {double size = 10}) => _items.add(_Line(value, size, false));

  /// A label with its numbers beside it. An Arabic label sits on the right and
  /// the numbers on the left, so mixed Arabic/Latin rows keep their order.
  void entry(String label, String detail, {double size = 10}) =>
      _items.add(_Line(label, size, false, detail: detail));

  void space([double height = 8]) => _items.add(_Line('', 1, false, gapAfter: height));

  /// A real table: copper header row, alternating shaded rows, borders, and an
  /// optional bar column that shows each row's share at a glance.
  void table(List<String> headers, List<List<String>> rows,
          {List<int> flex = const [5, 2, 2, 2], List<double>? bars}) =>
      _items.add(_Table(headers, rows, flex, bars));

  /// A picture inside the document, kept to the text column's width.
  void image(Uint8List bytes, {double width = 460}) =>
      _items.add(_Image(bytes, width));

  static bool _isArabic(String s) {
    for (final rune in s.runes) {
      if (rune >= 0x0600 && rune <= 0x06FF) return true;
      if (rune >= 0xFB50 && rune <= 0xFEFF) return true;
    }
    return false;
  }

  Future<Uint8List> build() async {
    final data = await rootBundle.load('assets/fonts/Amiri-Regular.ttf');
    final font = pw.Font.ttf(data);
    final doc = pw.Document(title: title);
    final pageFormat = landscape ? PdfPageFormat.a4.landscape : PdfPageFormat.a4;
    final chunks = <List<Object>>[];
    var start = 0;
    for (final b in _breaks) {
      if (b > start) chunks.add(_items.sublist(start, b));
      start = b;
    }
    if (start < _items.length || chunks.isEmpty) chunks.add(_items.sublist(start));
    for (final chunk in chunks) {
      doc.addPage(
        pw.MultiPage(
          pageFormat: pageFormat,
          margin: const pw.EdgeInsets.fromLTRB(36, 36, 36, 36),
          theme: pw.ThemeData.withFont(base: font, bold: font, italic: font, boldItalic: font),
          build: (ctx) => [
            for (final item in chunk) _widget(font, item),
          ],
        ),
      );
    }
    return doc.save();
  }

  pw.Widget _widget(pw.Font font, Object item) {
    if (item is _Image) {
      return pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 8),
        child: pw.Image(pw.MemoryImage(item.bytes), width: item.width),
      );
    }
    if (item is _Table) return _table(font, item);
    final l = item as _Line;
    return pw.Padding(
      padding: pw.EdgeInsets.only(bottom: l.gapAfter),
      child: l.detail == null
          ? pw.Text(
              l.text,
              textDirection: _isArabic(l.text) ? pw.TextDirection.rtl : pw.TextDirection.ltr,
              textAlign: _isArabic(l.text) ? pw.TextAlign.right : pw.TextAlign.left,
              style: _style(font, l.size, l.bold),
            )
          : pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: _isArabic(l.text)
                  ? [
                      pw.Expanded(
                        child: pw.Text(l.detail!,
                            textDirection: pw.TextDirection.ltr, style: _style(font, l.size, l.bold)),
                      ),
                      pw.SizedBox(width: 12),
                      pw.Text(l.text, textDirection: pw.TextDirection.rtl, style: _style(font, l.size, l.bold)),
                    ]
                  : [
                      pw.Expanded(
                        child: pw.Text(l.text,
                            textDirection: pw.TextDirection.ltr, style: _style(font, l.size, l.bold)),
                      ),
                      pw.SizedBox(width: 12),
                      pw.Text(l.detail!, textDirection: pw.TextDirection.ltr, style: _style(font, l.size, l.bold)),
                    ],
            ),
    );
  }

  pw.TextStyle _style(pw.Font font, double size, bool bold) => pw.TextStyle(
        font: font,
        fontSize: size,
        fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: PdfColors.black,
      );

  pw.Widget _table(pw.Font font, _Table t) {
    final header = PdfColor.fromHex('#8C5A2B');
    final cream = PdfColor.fromHex('#FBF5EC');
    final shade = PdfColor.fromHex('#F3E7D3');
    final border = PdfColor.fromHex('#D9C9B4');
    final barColor = PdfColor.fromHex('#8C5A2B');

    pw.Widget cell(String value, {bool bold = false, PdfColor? bg, PdfColor? color, pw.Alignment? align}) =>
        pw.Container(
          color: bg,
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          alignment: align ?? (_isArabic(value) ? pw.Alignment.centerRight : pw.Alignment.centerLeft),
          child: pw.Text(
            value,
            textDirection: _isArabic(value) ? pw.TextDirection.rtl : pw.TextDirection.ltr,
            style: pw.TextStyle(
              font: font,
              fontSize: 9,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
              color: color ?? PdfColors.black,
            ),
          ),
        );

    final hasBars = t.bars != null;
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 10),
      child: pw.Table(
        border: pw.TableBorder.all(color: border, width: 0.6),
        columnWidths: {
          for (var i = 0; i < t.flex.length; i++) i: pw.FlexColumnWidth(t.flex[i].toDouble()),
          if (hasBars) t.flex.length: const pw.FlexColumnWidth(3),
        },
        children: [
          pw.TableRow(
            decoration: pw.BoxDecoration(color: header),
            children: [
              for (final h in t.headers) cell(h, bold: true, color: PdfColors.white),
              if (hasBars) cell('', bg: header),
            ],
          ),
          for (var r = 0; r < t.rows.length; r++)
            pw.TableRow(
              decoration: pw.BoxDecoration(color: r.isEven ? cream : PdfColors.white),
              children: [
                for (var c = 0; c < t.rows[r].length; c++) cell(t.rows[r][c], bold: c == 0),
                if (hasBars)
                  pw.Container(
                    color: r.isEven ? cream : PdfColors.white,
                    padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                    child: pw.LayoutBuilder(
                      builder: (ctx, constraints) {
                        final w = constraints!.maxWidth * (t.bars![r].clamp(0.0, 1.0));
                        return pw.Container(
                          height: 8,
                          decoration: pw.BoxDecoration(color: shade),
                          alignment: pw.Alignment.centerLeft,
                          child: pw.Container(width: w, height: 8, color: barColor),
                        );
                      },
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Line {
  final String text;
  final double size;
  final bool bold;
  final double gapAfter;
  final String? detail;
  _Line(this.text, this.size, this.bold, {this.gapAfter = 2, this.detail});
}

class _Image {
  final Uint8List bytes;
  final double width;
  _Image(this.bytes, this.width);
}

class _Table {
  final List<String> headers;
  final List<List<String>> rows;
  final List<int> flex;
  final List<double>? bars;
  _Table(this.headers, this.rows, this.flex, this.bars);
}
