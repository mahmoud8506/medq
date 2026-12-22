import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class FetchedFile {
  final Uint8List bytes;
  final String filename;
  final String mimeType;
  const FetchedFile({required this.bytes, required this.filename, required this.mimeType});
}

class FetchError implements Exception {
  final String message;
  const FetchError(this.message);
  @override
  String toString() => message;
}

/// Google Drive, Dropbox and similar share links point at a page, not the
/// file. This turns them into the link that serves the bytes.
String directLink(String raw) {
  var url = raw.trim();
  if (!url.startsWith('http://') && !url.startsWith('https://')) url = 'https://$url';
  final uri = Uri.tryParse(url);
  if (uri == null) return url;
  final host = uri.host.toLowerCase();
  if (host.contains('drive.google.com') || host.contains('docs.google.com')) {
    final parts = uri.pathSegments;
    for (var i = 0; i < parts.length - 1; i++) {
      if (parts[i] == 'd') return 'https://drive.google.com/uc?export=download&id=${parts[i + 1]}';
    }
    final id = uri.queryParameters['id'];
    if (id != null && id.isNotEmpty) return 'https://drive.google.com/uc?export=download&id=$id';
  }
  if (host.contains('dropbox.com')) {
    final q = Map<String, String>.from(uri.queryParameters)..['dl'] = '1';
    return uri.replace(queryParameters: q).toString();
  }
  return url;
}

String _nameFromUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null) return '';
  if (uri.pathSegments.isEmpty) return '';
  return uri.pathSegments.last;
}

String _mimeFor(String name) {
  final ext = name.toLowerCase().split('.').last;
  return switch (ext) {
    'pdf' => 'application/pdf',
    'png' => 'image/png',
    'jpg' || 'jpeg' => 'image/jpeg',
    'gif' => 'image/gif',
    'webp' => 'image/webp',
    'pptx' => 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'ppt' => 'application/vnd.ms-powerpoint',
    'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'doc' => 'application/msword',
    'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'txt' => 'text/plain',
    'mp4' => 'video/mp4',
    _ => 'application/octet-stream',
  };
}

const _fileExtensions = {
  'pdf', 'png', 'jpg', 'jpeg', 'gif', 'webp', 'pptx', 'ppt', 'docx', 'doc', 'xlsx', 'xls', 'txt', 'mp4', 'zip',
};

/// Downloads the file behind a link. On the web build the local bridge does
/// the download, because the browser blocks reading other sites.
Future<FetchedFile> fetchLink(String raw) async {
  final url = directLink(raw);
  if (kIsWeb) {
    try {
      final res = await http.post(
        Uri.parse('/api/fetch'),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({'url': url}),
      );
      if (res.statusCode == 200) {
        final body = jsonDecode(res.body) as Map<String, dynamic>;
        if (body['ok'] == true) {
          return FetchedFile(
            bytes: base64Decode(body['data'] as String),
            filename: (body['filename'] as String?) ?? _nameFromUrl(url),
            mimeType: (body['mimeType'] as String?) ?? _mimeFor((body['filename'] as String?) ?? ''),
          );
        }
        throw FetchError((body['error'] as String?) ?? 'That link could not be downloaded.');
      }
    } on FetchError {
      rethrow;
    } catch (_) {
      // No bridge (for example the plain web build): try the link directly.
    }
  }

  http.Response res;
  try {
    res = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 60));
  } catch (e) {
    throw const FetchError('Could not reach that link. Check the address and your connection.');
  }
  if (res.statusCode >= 400) {
    throw FetchError('The link answered ${res.statusCode}.');
  }
  final bytes = res.bodyBytes;
  if (bytes.isEmpty) throw const FetchError('The link returned an empty file.');
  final disp = res.headers['content-disposition'] ?? '';
  var name = _nameFromUrl(url);
  final m = RegExp(r'filename="?([^";]+)"?').firstMatch(disp);
  if (m != null) name = m.group(1)!;
  final ctype = (res.headers['content-type'] ?? '').split(';').first.trim();
  final head = bytes.length > 256 ? bytes.sublist(0, 256) : bytes;
  final text = latin1.decode(head, allowInvalid: true).toLowerCase();
  final known = _fileExtensions.contains(name.toLowerCase().split('.').last);
  if (!known && (text.contains('<!doctype html') || text.trimLeft().startsWith('<html'))) {
    throw const FetchError(
        'That link opens a web page, not a file. Use a direct download link (Drive: Share, then Copy link on the file itself).');
  }
  if (name.isEmpty) name = 'download';
  return FetchedFile(bytes: bytes, filename: name, mimeType: ctype.isEmpty ? _mimeFor(name) : ctype);
}
