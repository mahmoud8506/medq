import 'package:flutter_test/flutter_test.dart';
import 'package:medq/book_layout.dart';
import 'package:medq/models.dart';

void main() {
  test('reader pagination uses metadata without chapter bodies', () {
    const chapters = [
      Topic(id: 1, moduleId: 1, name: 'Long chapter', bodyLength: 2501),
      Topic(id: 2, moduleId: 1, name: 'Empty chapter', bodyLength: 0),
    ];
    final pages = bookPagination(chapters);
    expect(pages.pages, [3, 1]);
    expect(pages.startPage, [1, 4]);
    expect(pages.total, 4);
  });
}
