import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:xml/xml.dart';

import '../theme.dart';
import 'save_file.dart';
import 'widgets.dart';

/// Full-screen reader for the files stored with a module: PDF, PowerPoint
/// slides, images and plain text all open inside the app.
class MaterialViewerPage extends StatelessWidget {
  final String title;
  final String? filename;
  final String? mimeType;
  final Uint8List bytes;

  const MaterialViewerPage({
    super.key,
    required this.title,
    this.filename,
    this.mimeType,
    required this.bytes,
  });

  String get _ext {
    final name = (filename ?? '').toLowerCase();
    final dot = name.lastIndexOf('.');
    return dot == -1 ? '' : name.substring(dot + 1);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF20222B),
      body: SafeArea(
        child: Column(
          children: [
            Container(
              height: 54,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              color: const Color(0xFF171922),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.close, color: Colors.white70, size: 20),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600)),
                        Text('${filename ?? ''} · ${_kb(bytes.length)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white38, fontSize: 10.5)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: () => downloadMaterial(context, filename ?? title, bytes),
                    icon: const Icon(Icons.download_outlined, size: 16, color: Colors.white70),
                    label: const Text('Download', style: TextStyle(color: Colors.white70, fontSize: 12)),
                  ),
                ],
              ),
            ),
            Expanded(child: _body(context)),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    switch (_ext) {
      case 'pdf':
        return _PdfBody(bytes: bytes, filename: filename ?? title);
      case 'pptx':
      case 'ppt':
        return _SlidesBody(bytes: bytes);
      case 'png':
      case 'jpg':
      case 'jpeg':
      case 'gif':
      case 'webp':
        return InteractiveViewer(
          maxScale: 5,
          child: Center(child: Image.memory(bytes, fit: BoxFit.contain)),
        );
      case 'txt':
      case 'md':
      case 'csv':
        return Container(
          color: Colors.white,
          padding: const EdgeInsets.all(24),
          child: SingleChildScrollView(
            child: SelectableText(
              utf8.decode(bytes, allowMalformed: true),
              style: const TextStyle(fontSize: 13, height: 1.7, fontFamily: 'monospace', color: T.ink),
            ),
          ),
        );
      default:
        return _Unsupported(ext: _ext, filename: filename ?? title, bytes: bytes);
    }
  }
}

Future<void> downloadMaterial(BuildContext context, String name, Uint8List bytes) async {
  try {
    final where = await saveBytes(name, bytes);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Saved to $where')));
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not save the file.')));
  }
}

String _kb(int n) => n < 1024 * 1024 ? '${(n / 1024).toStringAsFixed(0)} KB' : '${(n / (1024 * 1024)).toStringAsFixed(1)} MB';

class _Unsupported extends StatelessWidget {
  final String ext;
  final String filename;
  final Uint8List bytes;
  const _Unsupported({required this.ext, required this.filename, required this.bytes});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.insert_drive_file_outlined, size: 34, color: T.muted),
            const SizedBox(height: 12),
            Text(ext.isEmpty ? 'This file cannot be previewed' : '.$ext files cannot be previewed inside MedQ',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: T.ink)),
            const SizedBox(height: 6),
            const Text('Download it and open it with the program that made it.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.5)),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => downloadMaterial(context, filename, bytes),
              icon: const Icon(Icons.download_outlined, size: 16),
              label: const Text('Download'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PdfBody extends StatelessWidget {
  final Uint8List bytes;
  final String filename;
  const _PdfBody({required this.bytes, required this.filename});

  @override
  Widget build(BuildContext context) {
    return PdfViewer.data(
      bytes,
      sourceName: filename,
      params: const PdfViewerParams(backgroundColor: Color(0xFF20222B)),
    );
  }
}

/// One slide of a PowerPoint deck, read straight from the .pptx package.
class SlideContent {
  final int number;
  final List<String> lines;
  final List<Uint8List> images;
  const SlideContent({required this.number, required this.lines, required this.images});
}

/// Reads slide text and pictures out of a .pptx without any converter.
List<SlideContent> parsePptx(Uint8List bytes) {
  final archive = ZipDecoder().decodeBytes(bytes, verify: false);
  final files = <String, ArchiveFile>{};
  for (final f in archive.files) {
    if (f.isFile) files[f.name] = f;
  }
  final slideNames = files.keys.where((n) => RegExp(r'^ppt/slides/slide\d+\.xml$').hasMatch(n)).toList()
    ..sort((a, b) {
      int num(String s) => int.tryParse(RegExp(r'slide(\d+)\.xml').firstMatch(s)!.group(1)!) ?? 0;
      return num(a).compareTo(num(b));
    });

  final out = <SlideContent>[];
  for (var i = 0; i < slideNames.length; i++) {
    final name = slideNames[i];
    final xmlText = utf8.decode(files[name]!.content as List<int>, allowMalformed: true);
    final lines = <String>[];
    try {
      final doc = XmlDocument.parse(xmlText);
      for (final t in doc.findAllElements('a:t')) {
        final v = t.innerText.trim();
        if (v.isNotEmpty) lines.add(v);
      }
    } catch (_) {}

    final images = <Uint8List>[];
    final relsName = name.replaceFirst('slides/', 'slides/_rels/') + '.rels';
    final relsFile = files[relsName];
    if (relsFile != null) {
      final rels = <String, String>{};
      try {
        final doc = XmlDocument.parse(utf8.decode(relsFile.content as List<int>, allowMalformed: true));
        for (final rel in doc.findAllElements('Relationship')) {
          final id = rel.getAttribute('Id');
          final target = rel.getAttribute('Target');
          if (id != null && target != null) rels[id] = target;
        }
      } catch (_) {}
      final usedIds = <String>{};
      try {
        final doc = XmlDocument.parse(xmlText);
        for (final blip in doc.findAllElements('a:blip')) {
          final id = blip.getAttribute('r:embed') ?? blip.getAttribute('embed');
          if (id != null) usedIds.add(id);
        }
      } catch (_) {}
      for (final id in usedIds) {
        var target = rels[id];
        if (target == null) continue;
        target = target.replaceFirst('../', 'ppt/');
        if (!target.startsWith('ppt/')) target = 'ppt/$target';
        final media = files[target];
        if (media != null) images.add(Uint8List.fromList(media.content as List<int>));
      }
    }
    out.add(SlideContent(number: i + 1, lines: lines, images: images));
  }
  return out;
}

class _SlidesBody extends StatefulWidget {
  final Uint8List bytes;
  const _SlidesBody({required this.bytes});

  @override
  State<_SlidesBody> createState() => _SlidesBodyState();
}

class _SlidesBodyState extends State<_SlidesBody> {
  late List<SlideContent> slides;
  String? error;
  int page = 1;
  final PageController controller = PageController();
  double zoom = 1;

  @override
  void initState() {
    super.initState();
    try {
      slides = parsePptx(widget.bytes);
      if (slides.isEmpty) error = 'This deck has no slides MedQ can read.';
    } catch (e) {
      error = 'This .pptx could not be read.';
      slides = [];
    }
  }

  void _go(int p) {
    final target = p.clamp(1, slides.length);
    controller.animateToPage(target - 1, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    if (error != null) {
      return Center(child: Text(error!, style: const TextStyle(color: Colors.white70, fontSize: 13)));
    }
    return Column(
      children: [
        Expanded(
          child: PageView.builder(
            controller: controller,
            itemCount: slides.length,
            onPageChanged: (i) => setState(() => page = i + 1),
            itemBuilder: (ctx, i) => InteractiveViewer(
              maxScale: 4,
              child: Center(child: _SlideCard(slide: slides[i], zoom: zoom)),
            ),
          ),
        ),
        Container(
          height: 46,
          color: const Color(0xFF171922),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Previous slide',
                onPressed: page > 1 ? () => _go(page - 1) : null,
                icon: const Icon(Icons.chevron_left, color: Colors.white70),
              ),
              Text('Slide $page of ${slides.length}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
              IconButton(
                tooltip: 'Next slide',
                onPressed: page < slides.length ? () => _go(page + 1) : null,
                icon: const Icon(Icons.chevron_right, color: Colors.white70),
              ),
              const SizedBox(width: 16),
              IconButton(
                tooltip: 'Smaller',
                onPressed: () => setState(() => zoom = (zoom - 0.15).clamp(0.6, 2.5)),
                icon: const Icon(Icons.zoom_out, color: Colors.white70),
              ),
              IconButton(
                tooltip: 'Bigger',
                onPressed: () => setState(() => zoom = (zoom + 0.15).clamp(0.6, 2.5)),
                icon: const Icon(Icons.zoom_in, color: Colors.white70),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SlideCard extends StatelessWidget {
  final SlideContent slide;
  final double zoom;
  const _SlideCard({required this.slide, required this.zoom});

  @override
  Widget build(BuildContext context) {
    final title = slide.lines.isNotEmpty ? slide.lines.first : 'Slide ${slide.number}';
    final body = slide.lines.length > 1 ? slide.lines.sublist(1) : const <String>[];
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        margin: const EdgeInsets.all(16),
        padding: EdgeInsets.all(24 * zoom),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(6),
          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 12)],
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: TextStyle(fontSize: 20 * zoom, fontWeight: FontWeight.w700, color: T.ink, height: 1.25)),
              const SizedBox(height: 12),
              for (final line in body)
                Padding(
                  padding: EdgeInsets.only(bottom: 6 * zoom),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('•  ', style: TextStyle(fontSize: 13 * zoom, color: T.indigo, height: 1.5)),
                      Expanded(
                        child: Text(line, style: TextStyle(fontSize: 13 * zoom, color: T.ink, height: 1.5)),
                      ),
                    ],
                  ),
                ),
              for (final img in slide.images)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Image.memory(img, fit: BoxFit.contain, height: 120 * zoom),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
