import 'db/dao.dart';

/// The chapter the teacher was last reading in each book, so the cover can
/// offer Continue reading instead of making them find their place again.
class LastRead {
  static String _key(int bookId) => 'book_last_read_$bookId';

  static Future<int?> get(int bookId) async {
    final raw = await Dao.setting(_key(bookId));
    return raw == null ? null : int.tryParse(raw);
  }

  static Future<void> set(int bookId, int topicId) =>
      Dao.setSetting(_key(bookId), '$topicId');
}
