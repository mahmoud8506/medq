import 'db/dao.dart';
import 'material_store.dart';
import 'models.dart';

/// The pictures of a chapter live in a real folder on the phone,
/// Documents/Book/<book>/<chapter>/, and a copy of their bytes stays in the
/// database. After a restore the folders are written back from those bytes, so
/// the same book opens on another phone with its pictures in place.
Future<int> rebuildChapterImageFolders() async {
  var written = 0;
  try {
    final modules = await Dao.modules_();
    for (final Module book in modules) {
      final topics = await Dao.topics(book.id);
      for (final Topic chapter in topics) {
        final images = await Dao.topicImages(chapter.id);
        for (final m in images) {
          final bytes = await Dao.materialBytes(m.id);
          if (bytes == null || bytes.isEmpty) continue;
          final path = await storeChapterImage(
            m.filename ?? '${m.title}.png',
            bytes,
            bookName: book.name,
            chapterName: chapter.name,
          );
          if (path != null) {
            await Dao.setMaterialPath(m.id, path);
            written++;
          }
        }
      }
    }
  } catch (_) {}
  return written;
}
