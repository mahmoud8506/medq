import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// MedQ's printable output: A4 pages of text written with a bundled font that
/// carries Arabic as well as Latin, so Arabic module and topic names print
/// properly instead of turning into question marks.
class PdfDoc {
  final String title;
  final List<_Line> _lines = [];

  PdfDoc({required this.title});

  void heading(String text, {double size = 14}) => _lines.add(_Line(text, size, true, gapAfter: 6));
  void text(String value, {double size = 10}) => _lines.add(_Line(value, size, false));

  /// A label with its numbers beside it. An Arabic label sits on the right and
  /// the numbers on the left, so mixed Arabic/Latin rows keep their order.
  void entry(String label, String detail, {double size = 10}) =>
      _lines.add(_Line(label, size, false, detail: detail));
  void space([double height = 8]) => _lines.add(_Line('', 1, false, gapAfter: height));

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
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(48, 48, 48, 48),
        theme: pw.ThemeData.withFont(base: font, bold: font, italic: font, boldItalic: font),
        build: (ctx) => [
          for (final l in _lines)
            pw.Padding(
              padding: pw.EdgeInsets.only(bottom: l.gapAfter),
              child: l.detail == null
                  ? pw.Text(
                      l.text,
                      textDirection: _isArabic(l.text) ? pw.TextDirection.rtl : pw.TextDirection.ltr,
                      textAlign: _isArabic(l.text) ? pw.TextAlign.right : pw.TextAlign.left,
                      style: _style(font, l),
                    )
                  : pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: _isArabic(l.text)
                          ? [
                              pw.Expanded(
                                child: pw.Text(l.detail!, textDirection: pw.TextDirection.ltr, style: _style(font, l)),
                              ),
                              pw.SizedBox(width: 12),
                              pw.Text(l.text, textDirection: pw.TextDirection.rtl, style: _style(font, l)),
                            ]
                          : [
                              pw.Expanded(
                                child: pw.Text(l.text, textDirection: pw.TextDirection.ltr, style: _style(font, l)),
                              ),
                              pw.SizedBox(width: 12),
                              pw.Text(l.detail!, textDirection: pw.TextDirection.ltr, style: _style(font, l)),
                            ],
                    ),
            ),
        ],
      ),
    );
    return doc.save();
  }

  pw.TextStyle _style(pw.Font font, _Line l) => pw.TextStyle(
        font: font,
        fontSize: l.size,
        fontWeight: l.bold ? pw.FontWeight.bold : pw.FontWeight.normal,
        color: PdfColors.black,
      );
}

class _Line {
  final String text;
  final double size;
  final bool bold;
  final double gapAfter;
  final String? detail;
  _Line(this.text, this.size, this.bold, {this.gapAfter = 2, this.detail});
}
