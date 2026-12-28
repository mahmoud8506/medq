import 'dart:convert';

import 'db/dao.dart';

/// The chapters the teacher marked, kept in the app's own settings so a
/// restart, a backup and a restore all carry them.
class Bookmarks {
  static const _key = 'chapter_bookmarks';

  static Future<Set<int>> load() async {
    final raw = await Dao.setting(_key);
    if (raw == null || raw.trim().isEmpty) return <int>{};
    try {
      final list = jsonDecode(raw);
      if (list is List) {
        return {
          for (final v in list)
            if (v is int) v else if (v is String) int.tryParse(v) ?? -1
        }..remove(-1);
      }
    } catch (_) {}
    return <int>{};
  }

  static Future<void> save(Set<int> ids) =>
      Dao.setSetting(_key, jsonEncode(ids.toList()..sort()));

  /// Marks or unmarks a chapter and returns its new state.
  static Future<bool> toggle(int topicId) async {
    final ids = await load();
    final now = !ids.contains(topicId);
    if (now) {
      ids.add(topicId);
    } else {
      ids.remove(topicId);
    }
    await save(ids);
    return now;
  }
}
