import 'package:flutter/material.dart';

import 'system.dart';

/// The one action row shape the app uses for exports: a single Excel icon that
/// opens a menu (template · import · export), then a PDF icon and a PowerPoint
/// icon where those exports exist. Text stays inside the menus so a phone row
/// never overflows.
class ExcelActions extends StatelessWidget {
  const ExcelActions(
      {super.key,
      this.onTemplate,
      this.onImport,
      this.onExport,
      this.tooltip = 'Excel'});

  final VoidCallback? onTemplate;
  final VoidCallback? onImport;
  final VoidCallback? onExport;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    if (onTemplate == null && onImport == null && onExport == null)
      return const SizedBox.shrink();
    return PopupMenuButton<String>(
      tooltip: tooltip,
      child: tileVisual(Icons.grid_on_outlined),
      onSelected: (v) {
        if (v == 'template') onTemplate?.call();
        if (v == 'import') onImport?.call();
        if (v == 'export') onExport?.call();
      },
      itemBuilder: (ctx) => [
        if (onTemplate != null)
          const PopupMenuItem(
              value: 'template', child: Text('Download template')),
        if (onImport != null)
          const PopupMenuItem(
              value: 'import', child: Text('Import from Excel')),
        if (onExport != null)
          const PopupMenuItem(value: 'export', child: Text('Export to Excel')),
      ],
    );
  }
}

/// A PDF export behind one icon. Several PDF exports become a menu.
class PdfAction extends StatelessWidget {
  const PdfAction({super.key, this.onPressed, this.items});

  final VoidCallback? onPressed;

  /// When given, the icon opens a menu of these instead of running [onPressed].
  final List<({String label, VoidCallback onSelected})>? items;

  @override
  Widget build(BuildContext context) {
    if (items != null && items!.isNotEmpty) {
      return PopupMenuButton<int>(
        tooltip: 'PDF',
        child: tileVisual(Icons.picture_as_pdf_outlined),
        onSelected: (i) => items![i].onSelected(),
        itemBuilder: (ctx) => [
          for (var i = 0; i < items!.length; i++)
            PopupMenuItem(value: i, child: Text(items![i].label)),
        ],
      );
    }
    return Tooltip(
      message: 'PDF',
      child: InkResponse(
          onTap: onPressed,
          radius: 22,
          child: tileVisual(Icons.picture_as_pdf_outlined)),
    );
  }
}

/// A PowerPoint export behind one icon.
class PptAction extends StatelessWidget {
  const PptAction({super.key, this.onPressed, this.tooltip = 'PowerPoint'});

  final VoidCallback? onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkResponse(
          onTap: onPressed,
          radius: 22,
          child: tileVisual(Icons.slideshow_outlined)),
    );
  }
}

/// Secondary actions behind one overflow icon, so a phone row keeps only its
/// primary buttons. Items stay labelled in words inside the menu.
class OverflowActions extends StatelessWidget {
  const OverflowActions(
      {super.key, required this.items, this.tooltip = 'More'});

  final List<({String label, VoidCallback? onSelected})> items;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final usable = items.where((i) => i.onSelected != null).toList();
    if (usable.isEmpty) return const SizedBox.shrink();
    return PopupMenuButton<int>(
      tooltip: tooltip,
      child: tileVisual(Icons.more_horiz_rounded),
      onSelected: (i) => usable[i].onSelected?.call(),
      itemBuilder: (ctx) => [
        for (var i = 0; i < usable.length; i++)
          PopupMenuItem(value: i, child: Text(usable[i].label)),
      ],
    );
  }
}

/// A Word export behind one icon.
class WordAction extends StatelessWidget {
  const WordAction({super.key, this.onPressed, this.tooltip = 'Word'});

  final VoidCallback? onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkResponse(
          onTap: onPressed,
          radius: 22,
          child: tileVisual(Icons.description_outlined)),
    );
  }
}
