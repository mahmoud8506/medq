import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:xml/xml.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'medq_dialog.dart';

/// A chapter found in a file, waiting for the teacher's review.
class ChapterDraft {
  final String title;
  final String body;
  final int tables;
  bool keep;

  ChapterDraft(this.title, this.body, {this.tables = 0, this.keep = true});
}

/// One chapter per heading in a Word file, per spine entry in an EPUB, or per
/// heading line in a plain text file.
List<ChapterDraft> parseChapters(Uint8List bytes, String fileName) {
  final name = fileName.toLowerCase();
  if (name.endsWith('.docx')) return _fromDocx(bytes);
  if (name.endsWith('.epub')) return _fromEpub(bytes);
  return _fromText(utf8.decode(bytes, allowMalformed: true));
}

bool _looksLikeHeading(String text, {bool bold = false}) {
  final t = text.trim();
  if (t.isEmpty || t.length > 120) return false;
  if (RegExp(r'^(chapter|unit|part|section|فصل|الفصل|الباب|الوحدة)\b', caseSensitive: false)
      .hasMatch(t)) {
    return true;
  }
  if (RegExp(r'^\d{1,2}\s*[.)\-]\s*\S').hasMatch(t) && t.length < 90) return true;
  if (bold && !t.endsWith('.') && t.split(' ').length <= 12) return true;
  return false;
}

List<ChapterDraft> _fromDocx(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes, verify: false);
  final file = archive.files.where((f) => f.name == 'word/document.xml').firstOrNull;
  if (file == null) return const [];
  final content = file.content;
  final xmlText = utf8.decode(content as List<int>, allowMalformed: true);
  final doc = XmlDocument.parse(xmlText);
  final drafts = <ChapterDraft>[];
  String? title;
  final body = <String>[];
  var tables = 0;

  void flush() {
    if (title == null && body.isEmpty && tables == 0) return;
    drafts.add(ChapterDraft(
      (title ?? 'Chapter ${drafts.length + 1}').trim(),
      body.join('\n\n').trim(),
      tables: tables,
    ));
    title = null;
    body.clear();
    tables = 0;
  }

  for (final node in doc.findAllElements('w:body').firstOrNull?.children ?? const <XmlNode>[]) {
    if (node is! XmlElement) continue;
    if (node.localName == 'p') {
      final style = node
              .findAllElements('w:pStyle')
              .firstOrNull
              ?.getAttribute('w:val') ??
          '';
      var bold = false;
      final buf = StringBuffer();
      for (final r in node.findAllElements('w:r')) {
        if (r.findElements('w:rPr').any((e) => e.findElements('w:b').isNotEmpty)) {
          bold = true;
        }
        for (final t in r.findElements('w:t')) {
          buf.write(t.innerText);
        }
      }
      final text = buf.toString().trim();
      if (text.isEmpty) continue;
      final heading = style.toLowerCase().contains('heading') ||
          style.toLowerCase() == 'title' ||
          _looksLikeHeading(text, bold: bold);
      if (heading) {
        flush();
        title = text;
      } else {
        body.add(text);
      }
    } else if (node.localName == 'tbl') {
      final rows = <String>[];
      for (final tr in node.findElements('w:tr')) {
        final cells = <String>[];
        for (final tc in tr.findElements('w:tc')) {
          cells.add(tc.findAllElements('w:t').map((e) => e.innerText).join(' ').trim());
        }
        if (cells.isNotEmpty) rows.add(cells.join(' | '));
      }
      if (rows.isNotEmpty) {
        tables++;
        body.add(rows.join('\n'));
      }
    }
  }
  flush();
  return drafts;
}

List<ChapterDraft> _fromText(String text) {
  final drafts = <ChapterDraft>[];
  String? title;
  final body = <String>[];
  void flush() {
    if (title == null && body.isEmpty) return;
    drafts.add(ChapterDraft(
      (title ?? 'Chapter ${drafts.length + 1}').trim(),
      body.join('\n\n').trim(),
    ));
    title = null;
    body.clear();
  }

  for (final block in text.split(RegExp(r'\r?\n\s*\r?\n'))) {
    final trimmed = block.trim();
    if (trimmed.isEmpty) continue;
    final firstLine = trimmed.split(RegExp(r'\r?\n')).first.trim();
    if (_looksLikeHeading(firstLine)) {
      flush();
      title = firstLine;
      final rest = trimmed.substring(firstLine.length).trim();
      if (rest.isNotEmpty) body.add(rest);
    } else {
      body.add(trimmed);
    }
  }
  flush();
  return drafts;
}

List<ChapterDraft> _fromEpub(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes, verify: false);
  Map<String, ArchiveFile> files = {
    for (final f in archive.files) f.name: f,
  };
  String textOf(String path) {
    final f = files[path];
    if (f == null) return '';
    return utf8.decode(f.content as List<int>, allowMalformed: true);
  }

  // container.xml points at the package document, which lists the reading order.
  var opfPath = '';
  try {
    final container = XmlDocument.parse(textOf('META-INF/container.xml'));
    opfPath = container
            .findAllElements('rootfile')
            .firstOrNull
            ?.getAttribute('full-path') ??
        '';
  } catch (_) {}
  if (opfPath.isEmpty) {
    opfPath = files.keys.where((k) => k.toLowerCase().endsWith('.opf')).firstOrNull ?? '';
  }
  if (opfPath.isEmpty) return const [];
  final base = opfPath.contains('/') ? opfPath.substring(0, opfPath.lastIndexOf('/') + 1) : '';

  final drafts = <ChapterDraft>[];
  try {
    final opf = XmlDocument.parse(textOf(opfPath));
    final manifest = <String, String>{};
    for (final item in opf.findAllElements('item')) {
      final id = item.getAttribute('id');
      final href = item.getAttribute('href');
      if (id != null && href != null) manifest[id] = href;
    }
    final spine = <String>[];
    for (final itemref in opf.findAllElements('itemref')) {
      final idref = itemref.getAttribute('idref');
      if (idref != null && manifest.containsKey(idref)) spine.add(manifest[idref]!);
    }
    for (var i = 0; i < spine.length; i++) {
      final href = spine[i].split('#').first;
      final path = Uri.decodeFull('$base$href');
      final html = textOf(path);
      if (html.trim().isEmpty) continue;
      final title = _epubTitle(html, i + 1);
      final body = _epubText(html);
      if (body.trim().isEmpty) continue;
      drafts.add(ChapterDraft(title, body.trim()));
    }
  } catch (_) {
    return const [];
  }
  return drafts;
}

String _epubTitle(String html, int index) {
  try {
    final doc = XmlDocument.parse(_wellFormed(html));
    final h = doc.findAllElements('h1').firstOrNull ??
        doc.findAllElements('h2').firstOrNull ??
        doc.findAllElements('title').firstOrNull;
    final text = h?.innerText.trim() ?? '';
    if (text.isNotEmpty && text.length <= 120) return text;
  } catch (_) {}
  return 'Chapter $index';
}

String _epubText(String html) {
  try {
    final doc = XmlDocument.parse(_wellFormed(html));
    final blocks = <String>[];
    for (final el in doc.findAllElements('p')) {
      final t = el.innerText.trim();
      if (t.isNotEmpty) blocks.add(t);
    }
    return blocks.join('\n\n');
  } catch (_) {
    return html
        .replaceAll(RegExp(r'<[^>]+>'), ' ')
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .trim();
  }
}

/// EPUB content documents are XHTML, which usually parses as XML once the
/// named entities are resolved.
String _wellFormed(String html) {
  var s = html;
  s = s.replaceAll(RegExp(r'<!DOCTYPE[^>]*>', caseSensitive: false), '');
  s = s.replaceAll('&nbsp;', '&#160;');
  s = s.replaceAll('&mdash;', '&#8212;');
  s = s.replaceAll('&ndash;', '&#8211;');
  s = s.replaceAll('&hellip;', '&#8230;');
  s = s.replaceAll('&rsquo;', '&#8217;');
  s = s.replaceAll('&lsquo;', '&#8216;');
  s = s.replaceAll('&rdquo;', '&#8221;');
  s = s.replaceAll('&ldquo;', '&#8220;');
  return s;
}

/// Pick a file, read the chapters out of it, and let the teacher review them
/// before anything is saved. Returns how many chapters were added.
Future<int> importChapters(BuildContext context, {required Module book}) async {
  final picked = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['docx', 'txt', 'epub', 'md'],
  );
  if (picked.isEmpty) return 0;
  final file = picked.first;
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
      saveLabel: 'Add $_kept chapters',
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
                        '${widget.drafts.length} chapters found'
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
