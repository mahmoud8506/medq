/// Reads the text out of a PDF so old exam papers can come into the bank
/// without retyping. A scanned PDF holds pictures, not text, so the caller
/// gets an empty string and says so.
library;

import 'dart:typed_data';

import 'package:pdfrx/pdfrx.dart';

bool _pdfrxReady = false;

/// pdfrx has to be initialized before the first document is opened. Native
/// builds set most of it up themselves, but the web build loads pdfium from
/// its wasm asset and throws before reading a page if this is skipped, so the
/// call is made here, once, on every platform.
Future<void> _ensurePdfrx() async {
  if (_pdfrxReady) return;
  await pdfrxFlutterInitialize();
  _pdfrxReady = true;
}

Future<String> pdfText(Uint8List bytes) async {
  await _ensurePdfrx();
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
