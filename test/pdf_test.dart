import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:medq/pdf.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('writes a pdf with arabic text', () async {
    final doc = PdfDoc(title: 'MedQ blueprint');
    doc.heading('نساء وتوليد - Antenatal Care', size: 16);
    doc.text('CMS 241 - 12 questions - 39 marks');
    doc.space();
    doc.heading('By module', size: 12);
    doc.text('نساء وتوليد - 8 questions - 26 marks');
    doc.text('Labour & Delivery - 4 questions - 13 marks');
    final bytes = await doc.build();
    File('/tmp/arabic.pdf').writeAsBytesSync(bytes);
    expect(bytes.length, greaterThan(1000));
  });
}
