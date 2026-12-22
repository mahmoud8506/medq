// Dev check: dart run tool/check_import.dart <file.docx>
import 'dart:io';

import 'package:medq/docx_import.dart';

void main(List<String> args) {
  final bytes = File(args.first).readAsBytesSync();
  final qs = parseDocxQuestions(bytes);
  print('parsed ${qs.length} questions');
  for (final q in qs) {
    print('--- ${q.number}: ${q.text}');
    for (var i = 0; i < q.options.length; i++) {
      print('   ${String.fromCharCode(65 + i)}) ${q.options[i]}${q.correct == i ? '   <= correct' : ''}');
    }
    if (q.explanation != null) print('   why: ${q.explanation}');
    if (q.warning != null) print('   WARN: ${q.warning}');
  }
}
