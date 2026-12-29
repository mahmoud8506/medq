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

/// The chapters of a book that have actually been opened, so the book can say
/// how much of it has been read. The page estimate is a guess about length; a
/// chapter that was opened is a fact.
class ReadChapters {
  static String _key(int bookId) => 'book_read_$bookId';

  static Future<Set<int>> get(int bookId) async {
    final raw = await Dao.setting(_key(bookId));
    if (raw == null || raw.trim().isEmpty) return <int>{};
    return {
      for (final part in raw.split(','))
        if (int.tryParse(part.trim()) != null) int.parse(part.trim()),
    };
  }

  static Future<void> mark(int bookId, int topicId) async {
    final read = await get(bookId);
    if (read.add(topicId)) {
      final list = read.toList()..sort();
      await Dao.setSetting(_key(bookId), list.join(','));
    }
  }
}

/// The book the teacher was last inside, whichever chapter. The home page uses
/// it to offer the chapter that was left open.
class LastBook {
  static const _key = 'book_last_book';

  static Future<int?> get() async {
    final raw = await Dao.setting(_key);
    return raw == null ? null : int.tryParse(raw);
  }

  static Future<void> set(int bookId) => Dao.setSetting(_key, '$bookId');
}
