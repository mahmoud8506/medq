import 'dart:io';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

Future<void> main() async {
  final data = File('assets/fonts/Amiri-Regular.ttf').readAsBytesSync();
  final font = pw.Font.ttf(data.buffer.asByteData());
  final doc = pw.Document();
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(48),
    theme: pw.ThemeData.withFont(base: font, bold: font),
    build: (ctx) => [
      pw.Text('نساء وتوليد - Antenatal Care',
          textDirection: pw.TextDirection.rtl, style: pw.TextStyle(font: font, fontSize: 18)),
      pw.SizedBox(height: 10),
      pw.Text('By module', style: pw.TextStyle(font: font, fontSize: 12)),
      pw.Text('نساء وتوليد - 8 questions - 26 marks',
          textDirection: pw.TextDirection.rtl, style: pw.TextStyle(font: font, fontSize: 12)),
      pw.Text('Labour & Delivery - 4 questions - 13 marks', style: pw.TextStyle(font: font, fontSize: 12)),
    ],
  ));
  File('/tmp/arabic.pdf').writeAsBytesSync(await doc.save());
  stdout.writeln('wrote /tmp/arabic.pdf');
}
