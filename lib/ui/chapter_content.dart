import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../chapter_markup.dart';
import '../chapter_parse.dart';

import '../db/dao.dart';
import '../material_store.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'material_actions.dart';
import 'medq_dialog.dart';
import 'widgets.dart';

/// What a chapter holds besides its questions: the text the teacher writes,
/// the pictures inside it and its tables. The module page and the book page
/// draw the same three cards, because a chapter is the topic itself.

class ChapterBodyCard extends StatelessWidget {
  final String? body;
  final VoidCallback onEdit;

  const ChapterBodyCard({super.key, required this.body, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final text = (body ?? '').trim();
    return AppCard(
      title: 'Chapter text',
      subtitle: 'What this chapter explains, in your own words',
      stackTrailingWhenNarrow: true,
      trailing: TextButton.icon(
        onPressed: onEdit,
        icon: const Icon(Icons.edit_outlined, size: 15),
        label: Text(text.isEmpty ? 'Write' : 'Edit'),
      ),
      child: text.isEmpty
          ? EmptyState(
              icon: Icons.notes_outlined,
              title: 'No text yet',
              message: 'Write the chapter here, or import it from a Word or text file.',
              action: TextButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit_outlined, size: 15),
                label: const Text('Write the chapter'),
              ),
            )
          : Text(text,
              style: TextStyle(fontSize: 13.5, height: 1.65, color: T.ink)),
    );
  }
}

/// Pick pictures for a chapter and file them in Book/<book>/<chapter>/.
Future<bool> addChapterImages(BuildContext context,
    {required Module book, required Topic chapter}) async {
  final picked = await FilePicker.pickFiles(type: FileType.image);
  var added = false;
  for (final f in picked) {
    final bytes = await f.readAsBytes();
    if (bytes.isEmpty) continue;
    final path = await storeChapterImage(f.name, bytes,
        bookName: book.name, chapterName: chapter.name);
    await Dao.addMaterial(
      moduleId: book.id,
      topicId: chapter.id,
      title: f.name.replaceAll(RegExp(r'\.[^.]+$'), ''),
      filename: f.name,
      mimeType: materialMimeFor(f.name),
      bytes: bytes,
      filePath: path,
    );
    added = true;
  }
  if (added) AppState.I.refresh();
  return added;
}

/// Asks for the chapter text in one box and saves it.
/// What the chapter text editor hands back: the text, and whether the teacher
/// also asked for a picture, which needs the chapter itself.
class ChapterTextResult {
  final String text;
  final bool addPicture;

  const ChapterTextResult(this.text, {this.addPicture = false});
}

/// The chapter text editor: a small toolbar for a heading, bold, bullets and
/// pulling the text out of a Word, EPUB or text file, then the text itself.
Future<ChapterTextResult?> editChapterText(BuildContext context, String? current) {
  return showDialog<ChapterTextResult>(
    context: context,
    builder: (ctx) => _ChapterTextDialog(current: current),
  );
}

class _ChapterTextDialog extends StatefulWidget {
  final String? current;

  const _ChapterTextDialog({this.current});

  @override
  State<_ChapterTextDialog> createState() => _ChapterTextDialogState();
}

/// The editor's own controller: it draws the marks as formatting while he
/// types, so a heading looks like a heading and **bold** looks bold in the
/// editing surface itself, not only after saving.
class MarkupController extends TextEditingController {
  MarkupController({super.text});

  @override
  TextSpan buildTextSpan(
      {required BuildContext context,
      TextStyle? style,
      required bool withComposing}) {
    final base = style ?? const TextStyle();
    final lines = text.split('\n');
    final children = <TextSpan>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      var prefix = '';
      var body = line;
      var size = 13.5;
      var weight = FontWeight.w400;
      var italic = false;
      if (line.startsWith('## ')) {
        prefix = '## ';
        body = line.substring(3);
        size = 15;
        weight = FontWeight.w700;
      } else if (line.startsWith('# ')) {
        prefix = '# ';
        body = line.substring(2);
        size = 17;
        weight = FontWeight.w700;
      } else if (line.startsWith('- ')) {
        prefix = '- ';
        body = line.substring(2);
      } else if (line.startsWith('! ')) {
        prefix = '! ';
        body = line.substring(2);
        italic = true;
      } else if (RegExp(r'^\d{1,3}\.\s').hasMatch(line)) {
        final m = RegExp(r'^(\d{1,3}\.\s)').firstMatch(line)!;
        prefix = m.group(1)!;
        body = line.substring(prefix.length);
      }
      if (prefix.isNotEmpty) {
        children.add(TextSpan(
            text: prefix,
            style: base.copyWith(color: const Color(0xFFB9AE9E), fontSize: 11)));
      }
      for (final r in inlineRuns(body)) {
        children.add(TextSpan(
          text: r.text,
          style: base.copyWith(
            fontSize: size,
            fontWeight: r.bold ? FontWeight.w700 : weight,
            fontStyle: (r.italic || italic) ? FontStyle.italic : FontStyle.normal,
            decoration:
                r.underline ? TextDecoration.underline : TextDecoration.none,
            color: r.colour ? const Color(0xFFA66F35) : base.color,
            backgroundColor: r.highlight ? const Color(0xFFF7E3BE) : null,
          ),
        ));
      }
      if (i < lines.length - 1) children.add(const TextSpan(text: '\n'));
    }
    return TextSpan(style: base, children: children);
  }
}

class _TableSizeDialog extends StatefulWidget {
  @override
  State<_TableSizeDialog> createState() => _TableSizeDialogState();
}

class _TableSizeDialogState extends State<_TableSizeDialog> {
  int rows = 3;
  int cols = 3;

  @override
  Widget build(BuildContext context) {
    return MedqDialog(
      title: 'Insert a table',
      saveLabel: 'Insert ${rows} × $cols',
      onCancel: () => Navigator.pop(context),
      onSave: () => Navigator.pop(context, [rows, cols]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _stepper('Rows', rows, (v) => setState(() => rows = v.clamp(1, 12))),
          const SizedBox(height: 10),
          _stepper('Columns', cols, (v) => setState(() => cols = v.clamp(1, 6))),
        ],
      ),
    );
  }

  Widget _stepper(String label, int value, ValueChanged<int> onChanged) {
    return Row(
      children: [
        Expanded(child: Text(label, style: TextStyle(fontSize: 13, color: T.ink))),
        IconButton(
          onPressed: () => onChanged(value - 1),
          icon: const Icon(Icons.remove_circle_outline, size: 20),
        ),
        SizedBox(
          width: 28,
          child: Text('$value',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        ),
        IconButton(
          onPressed: () => onChanged(value + 1),
          icon: const Icon(Icons.add_circle_outline, size: 20),
        ),
      ],
    );
  }
}

class _ChapterTextDialogState extends State<_ChapterTextDialog> {
  late final MarkupController ctrl =
      MarkupController(text: widget.current ?? '');
  String note = '';

  @override
  void dispose() {
    ctrl.dispose();
    super.dispose();
  }

  /// Every line the selection touches, so a style applies to the whole
  /// selection and not only to the line the cursor happens to sit on.
  TextRange _lines() {
    final text = ctrl.text;
    final sel = ctrl.selection;
    final from = sel.start < 0 ? text.length : sel.start;
    final to = sel.end < 0 ? from : sel.end;
    var start = from;
    while (start > 0 && text[start - 1] != '\n') {
      start--;
    }
    var end = to;
    while (end < text.length && text[end] != '\n') {
      end++;
    }
    return TextRange(start: start, end: end);
  }

  void _prefixLine(String prefix) {
    final range = _lines();
    final text = ctrl.text;
    final block = text.substring(range.start, range.end);
    final lines = block.split('\n');
    final allMarked = lines.every(
        (l) => l.trim().isEmpty || l.startsWith(prefix));
    final next = lines
        .map((l) {
          if (l.trim().isEmpty) return l;
          if (allMarked) return l.startsWith(prefix) ? l.substring(prefix.length) : l;
          return l.startsWith(prefix) ? l : '$prefix$l';
        })
        .join('\n');
    ctrl.value = TextEditingValue(
        text: text.replaceRange(range.start, range.end, next),
        selection: TextSelection.collapsed(offset: range.start + next.length));
    setState(() {});
  }

  /// A heading style for the line or the whole selection: 1 main, 2 sub, 0 none.
  void _style(int level) {
    final range = _lines();
    final text = ctrl.text;
    final block = text.substring(range.start, range.end);
    final stripped = block
        .split('\n')
        .map((l) => l.replaceFirst(RegExp(r'^#{1,2} '), ''))
        .join('\n');
    final prefix = level == 1 ? '# ' : (level == 2 ? '## ' : '');
    final marked = level == 0
        ? stripped
        : stripped.split('\n').map((l) => '$prefix$l').join('\n');
    final next = text.replaceRange(range.start, range.end, marked);
    ctrl.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: range.start + marked.length));
    setState(() => note = level == 0
        ? 'Set as normal text.'
        : (level == 1 ? 'Set as a main heading.' : 'Set as a subheading.'));
  }

  /// Wraps the selection in a pair of marks; with no selection it wraps the
  /// word the cursor is in, so a tap still does something sensible.
  void _wrap(String open, String close) {
    final text = ctrl.text;
    var sel = ctrl.selection;
    if (sel.isCollapsed) {
      var start = sel.start;
      while (start > 0 && !RegExp(r'[\s\n]').hasMatch(text[start - 1])) {
        start--;
      }
      var end = sel.end;
      while (end < text.length && !RegExp(r'[\s\n]').hasMatch(text[end])) {
        end++;
      }
      if (start == end) {
        setState(() => note = 'Select the words first.');
        return;
      }
      sel = TextSelection(baseOffset: start, extentOffset: end);
    }
    final chosen = text.substring(sel.start, sel.end);
    final next = text.replaceRange(sel.start, sel.end, '$open$chosen$close');
    ctrl.value = TextEditingValue(
        text: next,
        selection: TextSelection(
            baseOffset: sel.start, extentOffset: sel.end + open.length + close.length));
    setState(() => note = '');
  }

  /// Asks for rows and columns, then writes an empty table into the text as
  /// `| a | b |` lines: it saves with the chapter and exports with it.
  Future<void> _insertTable() async {
    final size = await showDialog<List<int>>(
      context: context,
      builder: (ctx) => _TableSizeDialog(),
    );
    if (size == null) return;
    final rows = size[0];
    final cols = size[1];
    final buffer = StringBuffer();
    for (var r = 0; r < rows; r++) {
      buffer.write('\n');
      buffer.write('|');
      for (var c = 0; c < cols; c++) {
        buffer.write(r == 0 ? ' Column ${c + 1} |' : '  |');
      }
    }
    final text = ctrl.text;
    final at = ctrl.selection.start < 0 ? text.length : ctrl.selection.end;
    final next = '${text.substring(0, at)}\n$buffer\n${text.substring(at)}';
    ctrl.value = TextEditingValue(
        text: next, selection: TextSelection.collapsed(offset: at + buffer.length + 2));
    setState(() => note = 'Table of $rows × $cols added: tap a cell in the text to fill it.');
  }

  void _picture() =>
      Navigator.pop(context, ChapterTextResult(ctrl.text, addPicture: true));

  void _numbered() {
    final range = _lines();
    final text = ctrl.text;
    final lines = text.substring(range.start, range.end).split('\n');
    var n = 1;
    final next = lines.map((l) {
      if (l.trim().isEmpty) return l;
      final stripped = l.replaceFirst(RegExp(r'^\d{1,3}\.\s+'), '');
      return '${n++}. $stripped';
    }).join('\n');
    ctrl.value = TextEditingValue(
        text: text.replaceRange(range.start, range.end, next),
        selection: TextSelection.collapsed(offset: range.start + next.length));
    setState(() {});
  }

  /// 0 left, 1 centre, 2 right, applied to every line of the selection.
  void _align(int align) {
    final range = _lines();
    final text = ctrl.text;
    final mark = align == 1 ? '^c ' : (align == 2 ? '^r ' : '');
    final next = text
        .substring(range.start, range.end)
        .split('\n')
        .map((l) {
          final bare = l.replaceFirst(RegExp(r'^\^[cr] '), '');
          return l.trim().isEmpty ? l : '$mark$bare';
        })
        .join('\n');
    ctrl.value = TextEditingValue(
        text: text.replaceRange(range.start, range.end, next),
        selection: TextSelection.collapsed(offset: range.start + next.length));
    setState(() {});
  }

  void _highlight() {
    final sel = ctrl.selection;
    if (sel.isCollapsed) {
      setState(() => note = 'Select the words you want highlighted first.');
      return;
    }
    final text = ctrl.text;
    final chosen = text.substring(sel.start, sel.end);
    final next = text.replaceRange(sel.start, sel.end, '==$chosen==');
    ctrl.value = TextEditingValue(
        text: next, selection: TextSelection.collapsed(offset: sel.end + 4));
    setState(() => note = 'Highlighted.');
  }

  void _bold() {
    final sel = ctrl.selection;
    if (sel.isCollapsed) {
      setState(() => note = 'Select the words you want in bold first.');
      return;
    }
    final text = ctrl.text;
    final chosen = text.substring(sel.start, sel.end);
    final next = text.replaceRange(sel.start, sel.end, '**$chosen**');
    ctrl.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: sel.end + 4));
    setState(() => note = '');
  }

  Future<void> _fromFile() async {
    List<PlatformFile> picked;
    try {
      picked = await FilePicker.pickFiles(type: FileType.any);
    } catch (e) {
      setState(() => note = 'Could not open the file picker: $e');
      return;
    }
    if (picked.isEmpty) return;
    final file = picked.first;
    final name = file.name.toLowerCase();
    if (!name.endsWith('.docx') &&
        !name.endsWith('.epub') &&
        !name.endsWith('.txt') &&
        !name.endsWith('.md')) {
      setState(() => note = 'Choose a Word (.docx), text (.txt) or EPUB (.epub) file.');
      return;
    }
    final bytes = await file.readAsBytes();
    final drafts = parseChapters(bytes, file.name);
    if (drafts.isEmpty) {
      setState(() => note = 'No text was found in ${file.name}.');
      return;
    }
    // The whole file goes into this one chapter: the file's own chapters become
    // headings in the text, and the teacher edits it here before saving.
    final buffer = StringBuffer();
    for (final d in drafts) {
      if (buffer.isNotEmpty) buffer.write('\n\n');
      buffer.write('# ${d.title}');
      if (d.body.trim().isNotEmpty) {
        buffer.write('\n\n');
        buffer.write(d.body.trim());
      }
    }
    final incoming = buffer.toString();
    final existing = ctrl.text.trim();
    final next = existing.isEmpty ? incoming : '$existing\n\n$incoming';
    ctrl.value = TextEditingValue(
        text: next, selection: TextSelection.collapsed(offset: next.length));
    setState(() => note = drafts.length == 1
        ? 'Read 1 chapter from ${file.name}.'
        : 'Read ${drafts.length} chapters from ${file.name}, as headings in this text.');
  }

  Widget _divider() => Container(
      width: 1, height: 18, margin: const EdgeInsets.symmetric(horizontal: 3), color: T.border);

  Widget _tool(IconData icon, String tip, VoidCallback onTap) {
    return IconButton(
      tooltip: tip,
      onPressed: onTap,
      icon: Icon(icon, size: 20, color: T.inkSoft),
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(width: 38, height: 40),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MedqDialog(
      title: 'Chapter text',
      saveLabel: 'Save text',
      onCancel: () => Navigator.pop(context),
      onSave: () => Navigator.pop(context, ChapterTextResult(ctrl.text)),
      extraAction: TextButton.icon(
        onPressed: () =>
            Navigator.pop(context, ChapterTextResult(ctrl.text, addPicture: true)),
        icon: const Icon(Icons.image_outlined, size: 16),
        label: const Text('Add a picture'),
      ),
      child: SizedBox(
        height: 380,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 44,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    PopupMenuButton<int>(
                      tooltip: 'Text style',
                      onSelected: _style,
                      icon: Icon(Icons.format_size_rounded, size: 20, color: T.inkSoft),
                      itemBuilder: (ctx) => const [
                        PopupMenuItem(
                            value: 1,
                            child: Text('Main heading',
                                style: TextStyle(
                                    fontSize: 15, fontWeight: FontWeight.w700))),
                        PopupMenuItem(
                            value: 2,
                            child: Text('Subheading',
                                style: TextStyle(
                                    fontSize: 13.5, fontWeight: FontWeight.w600))),
                        PopupMenuItem(value: 0, child: Text('Normal text')),
                      ],
                    ),
                    _tool(Icons.format_bold_rounded, 'Bold', () => _wrap('**', '**')),
                    _tool(Icons.format_italic_rounded, 'Italic',
                        () => _wrap('*', '*')),
                    _tool(Icons.format_underlined_rounded, 'Underline',
                        () => _wrap('__', '__')),
                    _tool(Icons.brush_rounded, 'Highlight', _highlight),
                    _tool(Icons.palette_rounded, 'Text colour',
                        () => _wrap('[r]', '[/]')),
                    _divider(),
                    _tool(Icons.format_list_bulleted_rounded, 'Bullet',
                        () => _prefixLine('- ')),
                    _tool(Icons.format_list_numbered_rounded, 'Numbered list',
                        _numbered),
                    _divider(),
                    _tool(Icons.format_align_left_rounded, 'Left', () => _align(0)),
                    _tool(Icons.format_align_center_rounded, 'Centre',
                        () => _align(1)),
                    _tool(Icons.format_align_right_rounded, 'Right', () => _align(2)),
                    _divider(),
                    _tool(Icons.sticky_note_2_outlined, 'Add a note',
                        () => _prefixLine('! ')),
                    _tool(Icons.table_chart_rounded, 'Insert a table', _insertTable),
                    _tool(Icons.image_rounded, 'Insert a picture', _picture),
                    _tool(Icons.upload_file_rounded, 'From a file', _fromFile),
                  ],
                ),
              ),
            ),
            if (note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(note,
                    style: TextStyle(fontSize: 11.5, color: T.muted)),
              ),
            Expanded(
              child: TextField(
                controller: ctrl,
                autofocus: true,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                style: const TextStyle(fontSize: 13.5, height: 1.6),
                decoration: const InputDecoration(
                  hintText:
                      'Write the chapter. Start a line with # for a heading or - for a bullet, and wrap words in ** for bold.',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------- pictures

class ChapterImagesCard extends StatelessWidget {
  final List<MaterialItem> images;
  final VoidCallback onAdd;
  final Future<void> Function(MaterialItem) onRemove;

  const ChapterImagesCard({
    super.key,
    required this.images,
    required this.onAdd,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      title: 'Images',
      subtitle: 'Pictures inside this chapter',
      stackTrailingWhenNarrow: true,
      trailing: TextButton.icon(
        onPressed: onAdd,
        icon: const Icon(Icons.add_photo_alternate_outlined, size: 15),
        label: const Text('Add image'),
      ),
      child: images.isEmpty
          ? EmptyState(
              icon: Icons.image_outlined,
              title: 'No pictures yet',
              message: 'Add a picture from the device; it is stored inside the app with the chapter.',
              action: TextButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_photo_alternate_outlined, size: 15),
                label: const Text('Add image'),
              ),
            )
          : Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final img in images)
                  _ChapterImageTile(
                      image: img, onRemove: () => onRemove(img)),
              ],
            ),
    );
  }
}

class _ChapterImageTile extends StatelessWidget {
  final MaterialItem image;
  final VoidCallback onRemove;

  const _ChapterImageTile({required this.image, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<int>?>(
      future: Dao.materialBytes(image.id),
      builder: (context, snap) {
        final bytes = snap.data;
        return SizedBox(
          width: 104,
          height: 104,
          child: Stack(
            children: [
              Positioned.fill(
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: bytes == null || bytes.isEmpty
                      ? null
                      : () => openChapterImage(
                          context, Uint8List.fromList(bytes), image.title),
                  child: Container(
                    decoration: BoxDecoration(
                      color: T.canvas,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: T.border),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: bytes == null || bytes.isEmpty
                        ? Center(
                            child: Icon(Icons.image_outlined,
                                size: 20, color: T.faint))
                        : Image.memory(Uint8List.fromList(bytes),
                            fit: BoxFit.cover),
                  ),
                ),
              ),
              Positioned(
                top: 2,
                right: 2,
                child: Material(
                  color: Colors.black54,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: onRemove,
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(Icons.close, size: 14, color: Colors.white),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// A picture opened full size, pinch to zoom, with the caption above it.
Future<void> openChapterImage(
    BuildContext context, Uint8List bytes, String title) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black87,
    builder: (ctx) => Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 6,
                child: Center(child: Image.memory(bytes, fit: BoxFit.contain)),
              ),
            ),
            Positioned(
              top: 8,
              left: 8,
              right: 8,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 13, height: 1.4),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close, color: Colors.white),
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

// ------------------------------------------------------------------- material

/// The files and links that belong to one chapter, at the end of the reader:
/// the slides of the lecture, a PDF saved from the phone, a link to a
/// guideline. Tapping one opens it the way every other material opens.
class ChapterMaterialsCard extends StatelessWidget {
  final List<MaterialItem> materials;
  final VoidCallback onAdd;
  final Future<void> Function(MaterialItem) onOpen;
  final Future<void> Function(MaterialItem) onRemove;

  const ChapterMaterialsCard({
    super.key,
    required this.materials,
    required this.onAdd,
    required this.onOpen,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final links = materials.where(materialIsLink).length;
    final files = materials.length - links;
    final counts = [
      '$files file${files == 1 ? '' : 's'}',
      '$links link${links == 1 ? '' : 's'}',
    ].join('  ·  ');
    return AppCard(
      title: 'Chapter materials',
      subtitle: materials.isEmpty
          ? 'Files and links saved with this chapter'
          : counts,
      stackTrailingWhenNarrow: true,
      trailing: TextButton.icon(
        onPressed: onAdd,
        icon: const Icon(Icons.add_rounded, size: 16),
        label: const Text('Add material'),
      ),
      child: materials.isEmpty
          ? EmptyState(
              icon: Icons.folder_open_outlined,
              title: 'Nothing here yet',
              message:
                  'Add a file from the phone or a link; it sits at the end of this chapter and opens inside the app.',
              action: TextButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Add material'),
              ),
            )
          : Column(
              children: [
                for (var i = 0; i < materials.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: T.borderSoft),
                  _ChapterMaterialRow(
                    material: materials[i],
                    onOpen: () => onOpen(materials[i]),
                    onRemove: () => onRemove(materials[i]),
                  ),
                ],
              ],
            ),
    );
  }
}

class _ChapterMaterialRow extends StatelessWidget {
  final MaterialItem material;
  final VoidCallback onOpen;
  final VoidCallback onRemove;

  const _ChapterMaterialRow({
    required this.material,
    required this.onOpen,
    required this.onRemove,
  });

  IconData get _icon {
    if (materialIsLink(material)) return Icons.link_rounded;
    final mime = (material.mimeType ?? '').toLowerCase();
    final name = (material.filename ?? material.title).toLowerCase();
    if (mime == 'application/pdf' || name.endsWith('.pdf')) {
      return Icons.picture_as_pdf_outlined;
    }
    if (mime.contains('presentation') || name.endsWith('.ppt') || name.endsWith('.pptx')) {
      return Icons.slideshow_outlined;
    }
    if (mime.contains('word') || name.endsWith('.doc') || name.endsWith('.docx')) {
      return Icons.description_outlined;
    }
    return Icons.insert_drive_file_outlined;
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Icon(_icon, size: 17, color: T.indigo),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    material.filename ?? material.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 12.8,
                        fontWeight: FontWeight.w600,
                        color: T.ink,
                        height: 1.3),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    materialIsLink(material)
                        ? 'Link'
                        : materialSizeLabel(material),
                    style: TextStyle(fontSize: 11, color: T.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            IconButton(
              tooltip: 'Remove from this chapter',
              visualDensity: VisualDensity.compact,
              onPressed: onRemove,
              icon: Icon(Icons.delete_outline, size: 16, color: T.faint),
            ),
          ],
        ),
      ),
    );
  }
}

// --------------------------------------------------------------------- tables

class ChapterTablesCard extends StatelessWidget {
  final List<ChapterTable> tables;
  final VoidCallback onAdd;
  final Future<void> Function(ChapterTable table,
      {String? title, List<String>? columns, List<List<String>>? rows}) onSave;
  final Future<void> Function(ChapterTable table) onDelete;

  const ChapterTablesCard({
    super.key,
    required this.tables,
    required this.onAdd,
    required this.onSave,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return AppCard(
      title: 'Tables',
      subtitle: 'Tables inside this chapter',
      stackTrailingWhenNarrow: true,
      trailing: TextButton.icon(
        onPressed: onAdd,
        icon: const Icon(Icons.table_chart_outlined, size: 15),
        label: const Text('Add table'),
      ),
      child: tables.isEmpty
          ? EmptyState(
              icon: Icons.table_chart_outlined,
              title: 'No tables yet',
              message: 'Add a table with its columns, then fill the cells one by one.',
              action: TextButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.table_chart_outlined, size: 15),
                label: const Text('Add table'),
              ),
            )
          : Column(
              children: [
                for (final t in tables)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: ChapterTableCard(
                        table: t, onSave: onSave, onDelete: () => onDelete(t)),
                  ),
              ],
            ),
    );
  }
}

/// One table of a chapter: a header row that reads differently, rows that open
/// for editing, and the controls to add a row or a column.
class ChapterTableCard extends StatelessWidget {
  final ChapterTable table;
  final Future<void> Function(ChapterTable table,
      {String? title, List<String>? columns, List<List<String>>? rows}) onSave;
  final Future<void> Function() onDelete;

  const ChapterTableCard({
    super.key,
    required this.table,
    required this.onSave,
    required this.onDelete,
  });

  Future<void> _editCell(BuildContext context, int rowIndex, int colIndex) async {
    final current = rowIndex < 0
        ? (colIndex < table.columns.length ? table.columns[colIndex] : '')
        : (rowIndex < table.rows.length && colIndex < table.rows[rowIndex].length
            ? table.rows[rowIndex][colIndex]
            : '');
    final ctrl = TextEditingController(text: current);
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: Text(rowIndex < 0 ? 'Column heading' : 'Cell text'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: null,
          decoration: const InputDecoration(hintText: 'Type the text'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text),
              child: const Text('Save')),
        ],
      ),
    );
    if (value == null) return;
    if (rowIndex < 0) {
      final cols = List<String>.from(table.columns);
      if (colIndex < cols.length) cols[colIndex] = value;
      await onSave(table, columns: cols);
      return;
    }
    final rows = [
      for (final r in table.rows) List<String>.from(r),
    ];
    while (rows.length <= rowIndex) {
      rows.add([for (final _ in table.columns) '']);
    }
    while (rows[rowIndex].length < table.columns.length) {
      rows[rowIndex].add('');
    }
    rows[rowIndex][colIndex] = value;
    await onSave(table, rows: rows);
  }

  Future<void> _addRow() async {
    final rows = [
      for (final r in table.rows) List<String>.from(r),
    ]..add([for (final _ in table.columns) '']);
    await onSave(table, rows: rows);
  }

  Future<void> _addColumn() async {
    final cols = List<String>.from(table.columns)
      ..add('Column ${table.columns.length + 1}');
    final rows = [
      for (final r in table.rows) [...List<String>.from(r), ''],
    ];
    await onSave(table, columns: cols, rows: rows);
  }

  Future<void> _removeColumn() async {
    if (table.columns.length <= 1) return;
    final cols = List<String>.from(table.columns)..removeLast();
    final rows = [
      for (final r in table.rows)
        List<String>.from(r.length > cols.length ? r.sublist(0, cols.length) : r),
    ];
    await onSave(table, columns: cols, rows: rows);
  }

  Future<void> _removeLastRow() async {
    if (table.rows.isEmpty) return;
    final rows = [
      for (final r in table.rows) List<String>.from(r),
    ]..removeLast();
    await onSave(table, rows: rows);
  }

  @override
  Widget build(BuildContext context) {
    final cols = table.columns;
    return Container(
      decoration: BoxDecoration(
        color: T.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: T.border),
      ),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  table.title.trim().isEmpty ? 'Table' : table.title,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: T.ink),
                ),
              ),
              Text('${cols.length} × ${table.rows.length}',
                  style: TextStyle(fontSize: 10.5, color: T.muted)),
            ],
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    for (var c = 0; c < cols.length; c++)
                      _cell(
                        context,
                        text: cols[c].isEmpty ? ' ' : cols[c],
                        header: true,
                        onTap: () => _editCell(context, -1, c),
                      ),
                  ],
                ),
                for (var r = 0; r < table.rows.length; r++)
                  Row(
                    children: [
                      for (var c = 0; c < cols.length; c++)
                        _cell(
                          context,
                          text: c < table.rows[r].length
                              ? table.rows[r][c]
                              : '',
                          header: false,
                          onTap: () => _editCell(context, r, c),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            runSpacing: 2,
            children: [
              TextButton.icon(
                onPressed: _addRow,
                icon: const Icon(Icons.add, size: 14),
                label: const Text('Row', style: TextStyle(fontSize: 11.5)),
              ),
              TextButton.icon(
                onPressed: _addColumn,
                icon: const Icon(Icons.add, size: 14),
                label: const Text('Column', style: TextStyle(fontSize: 11.5)),
              ),
              if (table.rows.isNotEmpty)
                TextButton(
                  onPressed: _removeLastRow,
                  child: const Text('Remove row',
                      style: TextStyle(fontSize: 11.5)),
                ),
              if (cols.length > 1)
                TextButton(
                  onPressed: _removeColumn,
                  child: const Text('Remove column',
                      style: TextStyle(fontSize: 11.5)),
                ),
              TextButton(
                onPressed: onDelete,
                child: Text('Delete table',
                    style: TextStyle(fontSize: 11.5, color: T.red)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _cell(BuildContext context,
      {required String text,
      required bool header,
      required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      child: Container(
        width: 132,
        constraints: const BoxConstraints(minHeight: 38),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
        decoration: BoxDecoration(
          color: header ? T.indigoSoft : T.card,
          border: Border(
            right: BorderSide(color: T.border),
            bottom: BorderSide(color: T.border),
          ),
        ),
        alignment: Alignment.centerLeft,
        child: Text(
          text.isEmpty ? ' ' : text,
          style: TextStyle(
            fontSize: 11.5,
            height: 1.35,
            color: header ? T.indigoDeep : T.ink,
            fontWeight: header ? FontWeight.w700 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

/// Asks how many columns the new table starts with.
Future<List<String>?> newTableColumns(BuildContext context) async {
  final ctrl = TextEditingController(text: '3');
  final name = TextEditingController();
  final result = await showDialog<List<String>>(
    context: context,
    builder: (ctx) => MedqDialog(
      title: 'New table',
      saveLabel: 'Create',
      onCancel: () => Navigator.pop(ctx),
      onSave: () {
        final n = int.tryParse(ctrl.text.trim()) ?? 3;
        final count = n.clamp(1, 8);
        _newTableTitle = name.text.trim();
        Navigator.pop(ctx, [
          for (var i = 1; i <= count; i++) 'Column $i',
        ]);
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Table title',
              style: TextStyle(
                  fontSize: 11.5, fontWeight: FontWeight.w600, color: T.muted)),
          const SizedBox(height: 6),
          TextField(
              controller: name,
              decoration: const InputDecoration(hintText: 'e.g. HRT regimens')),
          const SizedBox(height: 12),
          Text('Columns',
              style: TextStyle(
                  fontSize: 11.5, fontWeight: FontWeight.w600, color: T.muted)),
          const SizedBox(height: 6),
          TextField(
            controller: ctrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(hintText: '3'),
          ),
        ],
      ),
    ),
  );
  if (result == null) return null;
  return result;
}

/// The title typed in the new-table dialog, read right after it closes.
String _newTableTitle = '';
String takeNewTableTitle() {
  final t = _newTableTitle;
  _newTableTitle = '';
  return t;
}
