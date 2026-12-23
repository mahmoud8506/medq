// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'dart:typed_data';

Future<String> saveBytes(String name, Uint8List bytes, {List<String> folders = const []}) async {
  // The browser always downloads to its own folder; folders are a phone and
  // desktop idea, so the name alone is used here.
  final blob = html.Blob([bytes], 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
  final url = html.Url.createObjectUrlFromBlob(blob);
  final a = html.AnchorElement(href: url)
    ..download = name
    ..style.display = 'none';
  html.document.body?.children.add(a);
  a.click();
  a.remove();
  html.Url.revokeObjectUrl(url);
  return 'your Downloads folder';
}

const medqRootFolder = '';

Future<String> exportFolderPath() async => '';

Future<void> setExportFolderPath(String? path) async {}

Future<void> allowAllFilesAgain() async {}
