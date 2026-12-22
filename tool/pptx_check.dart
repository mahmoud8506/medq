import 'dart:io';
import '../lib/pptx.dart';

void main() {
  final bytes = buildPptx(slides: const [
    SlideText(title: 'Obstetrics · First term', lines: ['Final exam 2026', '20 questions · 40 marks'], notes: 'Header slide'),
    SlideText(title: '1. A 29-year-old G2P1 at 33 weeks with painless bleeding', lines: ['A. Placenta praevia', 'B. Abruption', 'C. Vasa praevia', 'D. Cervical ectropion'], notes: 'Answer: A. Placenta praevia'),
  ]);
  File('/tmp/medq_check.pptx').writeAsBytesSync(bytes);
  print('wrote ${bytes.length} bytes');
}
