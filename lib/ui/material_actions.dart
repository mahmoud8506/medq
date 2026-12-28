import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../db/dao.dart';
import '../material_fetch.dart';
import '../material_store.dart';
import '../models.dart';
import 'material_viewer.dart';
import 'medq_dialog.dart';

/// Shared material actions, so the module page and the topic page add, open and
/// describe files and links in exactly the same way.

String materialMimeFor(String name) {
  final ext = name.toLowerCase().split('.').last;
  return switch (ext) {
    'pdf' => 'application/pdf',
    'png' => 'image/png',
    'jpg' || 'jpeg' => 'image/jpeg',
    'ppt' => 'application/vnd.ms-powerpoint',
    'pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'doc' => 'application/msword',
    'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'txt' => 'text/plain',
    _ => 'application/octet-stream',
  };
}

String materialSizeLabel(MaterialItem m) {
  if (m.sizeBytes <= 0) return m.link != null ? 'link' : 'no file';
  if (m.sizeBytes < 1024) return '${m.sizeBytes} B';
  if (m.sizeBytes < 1024 * 1024) return '${(m.sizeBytes / 1024).toStringAsFixed(1)} KB';
  return '${(m.sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

bool materialIsLink(MaterialItem m) => m.link != null && m.sizeBytes == 0;

/// Pick files from the device and store them against the module or the topic.
/// Returns true when at least one file was added.
Future<bool> addMaterialFiles(
  BuildContext context, {
  required int moduleId,
  int? topicId,
  required String folderName,
  String? topicName,
}) async {
  final files = await FilePicker.pickFiles(type: FileType.any);
  var added = false;
  for (final f in files) {
    final Uint8List bytes = await f.readAsBytes();
    if (bytes.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not read ${f.name}. Pick the file again from storage.')),
        );
      }
      continue;
    }
    final path = await storeMaterialFile(f.name, bytes, moduleName: folderName, topicName: topicName);
    await Dao.addMaterial(
      moduleId: moduleId,
      topicId: topicId,
      title: f.name.replaceAll(RegExp(r'\.[^.]+$'), ''),
      filename: f.name,
      mimeType: materialMimeFor(f.name),
      bytes: bytes,
      filePath: path,
    );
    added = true;
  }
  return added;
}

/// Ask for a link, then either download it into the module or keep it as a
/// reference. Returns true when something was saved.
Future<bool> addMaterialLink(
  BuildContext context, {
  required int moduleId,
  int? topicId,
  required String folderName,
  String? topicName,
}) async {
  final ctrl = TextEditingController();
  final choice = await showDialog<String>(
    context: context,
    builder: (ctx) => MedqAlertDialog(
      title: const Text('Add a link'),
      content: SizedBox(
        width: 470,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Paste a link to a file (PDF, slides, an image) and MedQ downloads it into the module, or keep the link as a reference for the topic.',
              style: TextStyle(fontSize: 12.5, height: 1.5),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'https://drive.google.com/... or any link'),
              onSubmitted: (_) => Navigator.pop(ctx, 'download'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, 'link'), child: const Text('Save link only')),
        FilledButton(onPressed: () => Navigator.pop(ctx, 'download'), child: const Text('Download file')),
      ],
    ),
  );
  final raw = ctrl.text.trim();
  if (choice == null || raw.isEmpty) return false;

  if (choice == 'link') {
    final uri = Uri.tryParse(directLink(raw));
    final label = (uri != null && uri.host.isNotEmpty) ? uri.host : raw;
    await Dao.addMaterial(
      moduleId: moduleId,
      topicId: topicId,
      title: label,
      link: directLink(raw),
      mimeType: 'text/uri-list',
    );
    return true;
  }

  try {
    final fetched = await fetchLink(raw);
    final path = await storeMaterialFile(fetched.filename, fetched.bytes, moduleName: folderName, topicName: topicName);
    await Dao.addMaterial(
      moduleId: moduleId,
      topicId: topicId,
      title: fetched.filename.replaceAll(RegExp(r'\.[^.]+$'), ''),
      filename: fetched.filename,
      mimeType: fetched.mimeType,
      bytes: fetched.bytes,
      link: directLink(raw),
      filePath: path,
    );
    return true;
  } on FetchError catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
    return false;
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('That link could not be downloaded.')));
    }
    return false;
  }
}

/// Open a stored file in the viewer, or a saved link in the browser.
Future<void> openMaterialItem(BuildContext context, MaterialItem m) async {
  final bytes = await Dao.materialBytes(m.id);
  if (!context.mounted) return;
  if (bytes != null && bytes.isNotEmpty) {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => MaterialViewerPage(
        title: m.title,
        filename: m.filename,
        mimeType: m.mimeType,
        bytes: Uint8List.fromList(bytes),
      ),
    ));
    return;
  }
  if (m.link != null && m.link!.isNotEmpty) {
    final uri = Uri.tryParse(m.link!);
    if (uri != null) {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open that link.')));
      }
    }
    return;
  }
  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('This material has no file or link.')));
}
