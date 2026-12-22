/// Reads the text out of a PDF so old exam papers can come into the bank
/// without retyping. A scanned PDF holds pictures, not text, so the caller
/// gets an empty string and says so.
library;

import 'dart:typed_data';

import 'package:pdfrx/pdfrx.dart';

Future<String> pdfText(Uint8List bytes) async {
  final doc = await PdfDocument.openData(bytes);
  final buf = StringBuffer();
  try {
    for (final page in doc.pages) {
      final raw = await page.loadText();
      final text = raw?.fullText;
      if (text != null && text.trim().isNotEmpty) {
        buf.writeln(text);
      }
    }
  } finally {
    await doc.dispose();
  }
  return buf.toString();
}
