import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../chapter_parse.dart';
import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'medq_dialog.dart';
import 'system.dart';

export '../chapter_parse.dart' show ChapterDraft, parseChapters;

/// Pick a file, read the chapters out of it, and let the teacher review them
/// before anything is saved. Returns how many chapters were added.
Future<int> importChapters(BuildContext context, {required Module book}) async {
  // Any file, then check the extension here. A custom type filter depends on
  // the phone mapping every extension to a MIME type, and when it cannot, the
  // system picker greys the file out and the tap looks dead.
  List<PlatformFile> picked;
  try {
    picked = await FilePicker.pickFiles(type: FileType.any);
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open the file picker: $e')));
    }
    return 0;
  }
  if (picked.isEmpty) return 0;
  final file = picked.first;
  final lower = file.name.toLowerCase();
  if (!lower.endsWith('.docx') &&
      !lower.endsWith('.epub') &&
      !lower.endsWith('.txt') &&
      !lower.endsWith('.md')) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Choose a Word (.docx), text (.txt) or EPUB (.epub) file.')));
    }
    return 0;
  }
  final bytes = await file.readAsBytes();
  if (bytes.isEmpty) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not read ${file.name}.')));
    }
    return 0;
  }

  List<ChapterDraft> drafts;
  try {
    drafts = parseChapters(bytes, file.name);
  } catch (e) {
    drafts = const [];
  }
  if (drafts.isEmpty) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('No chapters were found in ${file.name}.')));
    }
    return 0;
  }
  if (!context.mounted) return 0;

  final chosen = await showDialog<List<ChapterDraft>>(
    context: context,
    builder: (ctx) => _ReviewDialog(fileName: file.name, drafts: drafts, book: book),
  );
  if (chosen == null || chosen.isEmpty) return 0;
  for (final d in chosen) {
    await Dao.addTopicWithBody(book.id, d.title, body: d.body);
  }
  AppState.I.refresh();
  return chosen.length;
}

class _ReviewDialog extends StatefulWidget {
  final String fileName;
  final List<ChapterDraft> drafts;
  final Module book;

  const _ReviewDialog(
      {required this.fileName, required this.drafts, required this.book});

  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  late List<TextEditingController> names;
  late List<bool> keep;

  @override
  void initState() {
    super.initState();
    names = [for (final d in widget.drafts) TextEditingController(text: d.title)];
    keep = [for (final d in widget.drafts) d.keep];
  }

  @override
  void dispose() {
    for (final c in names) {
      c.dispose();
    }
    super.dispose();
  }

  int get _kept => keep.where((k) => k).length;

  @override
  Widget build(BuildContext context) {
    final tables = widget.drafts.fold<int>(0, (a, d) => a + d.tables);
    return MedqDialog(
      title: 'Import chapters',
      saveLabel: 'Add ${count(_kept, 'chapter')}',
      onCancel: () => Navigator.pop(context),
      onSave: _kept == 0
          ? null
          : () {
              final out = <ChapterDraft>[];
              for (var i = 0; i < widget.drafts.length; i++) {
                if (!keep[i]) continue;
                out.add(ChapterDraft(names[i].text.trim(), widget.drafts[i].body,
                    tables: widget.drafts[i].tables));
              }
              Navigator.pop(context, out);
            },
      child: SizedBox(
        height: 480,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                      color: T.indigoSoft,
                      borderRadius: BorderRadius.circular(10)),
                  child: Icon(Icons.description_outlined,
                      size: 17, color: T.indigo),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: T.ink)),
                      Text(
                        '${count(widget.drafts.length, 'chapter')} found'
                        '${tables > 0 ? ' · $tables tables' : ''} · saved as chapters of ${widget.book.name}',
                        style: TextStyle(fontSize: 11, color: T.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: ListView.separated(
                itemCount: widget.drafts.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (ctx, i) {
                  final d = widget.drafts[i];
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Checkbox(
                        value: keep[i],
                        activeColor: T.indigo,
                        onChanged: (v) => setState(() => keep[i] = v ?? false),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TextField(
                              controller: names[i],
                              style: const TextStyle(fontSize: 13),
                              decoration: const InputDecoration(
                                  isDense: true, contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10)),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${d.body.length} characters${d.tables > 0 ? ' · ${d.tables} tables' : ''}',
                              style: TextStyle(fontSize: 10.5, color: T.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                  color: T.amberSoft, borderRadius: BorderRadius.circular(10)),
              child: Text(
                'Pictures inside the file are not imported yet. Add them to the chapter from the device after the import.',
                style: TextStyle(fontSize: 11, height: 1.45, color: T.inkSoft),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
