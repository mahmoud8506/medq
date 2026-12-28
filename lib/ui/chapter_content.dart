import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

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
Future<String?> editChapterText(BuildContext context, String? current) {
  final ctrl = TextEditingController(text: current ?? '');
  return showDialog<String>(
    context: context,
    builder: (ctx) => MedqDialog(
      title: 'Chapter text',
      saveLabel: 'Save text',
      onCancel: () => Navigator.pop(ctx),
      onSave: () => Navigator.pop(ctx, ctrl.text),
      child: SizedBox(
        height: 320,
        child: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: null,
          expands: true,
          textAlignVertical: TextAlignVertical.top,
          style: const TextStyle(fontSize: 13.5, height: 1.6),
          decoration: const InputDecoration(
            hintText: 'Write the chapter: definitions, headings, lists…',
          ),
        ),
      ),
    ),
  );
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
