import 'package:flutter/material.dart';

import '../chapter_markup.dart';
import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'system.dart';
import 'widgets.dart';

class _Note {
  final Topic chapter;
  final int line;
  final String text;

  const _Note(this.chapter, this.line, this.text);
}

/// Every note he pinned to a line of the book, each one opening its chapter.
class BookNotesPage extends StatefulWidget {
  final int moduleId;

  const BookNotesPage({super.key, required this.moduleId});

  @override
  State<BookNotesPage> createState() => _BookNotesPageState();
}

class _BookNotesPageState extends State<BookNotesPage> {
  bool loading = true;
  List<_Note> notes = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final mods = await Dao.modules_();
    final mod = mods.where((m) => m.id == widget.moduleId).firstOrNull;
    final topics = mod == null ? <Topic>[] : await Dao.topics(mod.id);
    final found = <_Note>[];
    for (final t in topics) {
      final blocks = chapterBlocks(t.body ?? '');
      for (var i = 0; i < blocks.length; i++) {
        if (blocks[i].note) {
          found.add(_Note(t, i + 1, plainText(blocks[i].text)));
        }
      }
    }
    if (!mounted) return;
    setState(() {
      notes = found;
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
        title: Text('My notes',
            style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.w700, color: T.ink)),
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : notes.isEmpty
              ? Center(
                  child: EmptyState(
                    icon: Icons.sticky_note_2_outlined,
                    title: 'No notes yet',
                    message:
                        'In the chapter text, start a line with ! to pin a note to it, and it gathers here.',
                    action: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Back to the book')),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    Text(count(notes.length, 'note'),
                        style: TextStyle(
                            fontSize: 10.5,
                            letterSpacing: 1.2,
                            fontWeight: FontWeight.w700,
                            color: T.muted)),
                    const SizedBox(height: 8),
                    for (final n in notes)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: AppCard(
                          child: InkWell(
                            onTap: () {
                              Navigator.of(context).pop();
                              AppState.I.openTopic(n.chapter.id);
                            },
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(n.text,
                                    style: TextStyle(
                                        fontSize: 13.5,
                                        height: 1.5,
                                        fontStyle: FontStyle.italic,
                                        color: T.ink)),
                                const SizedBox(height: 6),
                                Text('${n.chapter.name} · line ${n.line}',
                                    style: TextStyle(
                                        fontSize: 11, color: T.muted)),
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
