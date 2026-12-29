import 'package:flutter_test/flutter_test.dart';
import 'package:medq/chapter_markup.dart';

void main() {
  test('outline recognises short standalone headings, not sentences', () {
    const body = '''
Learning objectives

1. Definitions and classification

1.1 Glucose metabolism in normal pregnancy

A. Further assessment

Diabetes develops quickly

The woman should be reviewed regularly.

2. Screening and diagnosis.
''';
    final headings = chapterBlocks(body)
        .where((block) => block.heading)
        .map((block) => block.text)
        .toList();
    expect(headings, [
      'Learning objectives',
      '1. Definitions and classification',
      '1.1 Glucose metabolism in normal pregnancy',
      'A. Further assessment',
    ]);
  });

  test('question options are not mistaken for outline headings', () {
    const body = '''
Multiple choice questions

1. Which treatment is appropriate for this patient?

A. Diet and exercise

B. Start insulin immediately

Sources and further reading
''';
    final headings = chapterBlocks(body)
        .where((block) => block.heading)
        .map((block) => block.text)
        .toList();
    expect(headings, ['Multiple choice questions', 'Sources and further reading']);
  });
}
