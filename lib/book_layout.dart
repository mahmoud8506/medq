import 'models.dart';

/// Where each chapter starts in the book, and how long the book is.
///
/// The reader counts pages the way a printed book does: every chapter takes as
/// many pages as its text needs, and the numbers run on across the whole book
/// so "page 13" means the same thing on the contents page and in the reader.
class BookPages {
  final List<int> startPage;
  final List<int> pages;
  final int total;

  const BookPages(this.startPage, this.pages, this.total);

  int pageOf(int chapterIndex) =>
      chapterIndex < 0 || chapterIndex >= startPage.length
          ? 1
          : startPage[chapterIndex];

  /// 0 to 1: how far into the book this chapter begins.
  double progressOf(int chapterIndex) =>
      total <= 0 ? 0 : (pageOf(chapterIndex) - 1) / total;
}

/// About this much text fits a phone page of the reading view at the type size
/// the chapter page uses. It is an estimate, and it is stable: the same chapter
/// always reports the same page.
const int charsPerPage = 1250;

BookPages bookPagination(List<Topic> chapters) {
  final start = <int>[];
  final pages = <int>[];
  var page = 1;
  for (final t in chapters) {
    final length = t.bodyLength ?? (t.body ?? '').trim().length;
    final count = length == 0 ? 1 : (length / charsPerPage).ceil();
    start.add(page);
    pages.add(count);
    page += count;
  }
  return BookPages(start, pages, page - 1);
}
