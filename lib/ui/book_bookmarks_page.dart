import 'package:flutter/material.dart';

import '../bookmarks.dart';
import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'system.dart';
import 'widgets.dart';

/// The chapters of one book that the teacher marked, ready to reopen.
class BookBookmarksPage extends StatefulWidget {
  final int moduleId;

  const BookBookmarksPage({super.key, required this.moduleId});

  @override
  State<BookBookmarksPage> createState() => _BookBookmarksPageState();
}

class _BookBookmarksPageState extends State<BookBookmarksPage> {
  bool loading = true;
  List<Topic> chapters = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final mods = await Dao.modules_();
    final mod = mods.where((m) => m.id == widget.moduleId).firstOrNull;
    final all = mod == null ? <Topic>[] : await Dao.topics(mod.id);
    final marks = await Bookmarks.load();
    if (!mounted) return;
    setState(() {
      chapters = all.where((t) => marks.contains(t.id)).toList();
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: T.canvas,
      appBar: AppBar(
        backgroundColor: T.canvas,
        surfaceTintColor: T.canvas,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: T.ink),
        title: Text('Bookmarks',
            style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.w700, color: T.ink)),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : chapters.isEmpty
              ? Center(
                  child: EmptyState(
                    icon: Icons.bookmark_border_rounded,
                    title: 'No bookmarks yet',
                    message:
                        'Mark a chapter from the bookmark icon on its page, and it shows up here.',
                    action: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Back to the book')),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    for (final t in chapters)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AppCard(
                          child: InkWell(
                            onTap: () {
                              Navigator.of(context).pop();
                              AppState.I.openTopic(t.id);
                            },
                            child: Row(
                              children: [
                                Icon(Icons.bookmark_rounded,
                                    size: 16, color: T.indigo),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(t.name,
                                      style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: T.ink)),
                                ),
                                Icon(Icons.chevron_right, size: 18, color: T.faint),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
    );
  }
}
