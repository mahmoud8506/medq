// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:html' as html;
import 'ui/js_log.dart';

/// The browser's own print view of the same table, so the user saves it as a
/// PDF from the print dialog.
Future<String> openPrintView(
    String title, String subtitle, List<String> headers, List<List<String>> rows) async {
  jsLog('pv: building html');
  final buf = StringBuffer()
    ..write('<!doctype html><html><head><meta charset="utf-8"><title>$title</title>')
    ..write('<style>@page{size:A4 landscape;margin:12mm}'
        'body{font-family:Georgia,serif;color:#2b2a26;margin:0}'
        'h1{font-size:18px;margin:0 0 2px;color:#8c5a2b}'
        'p.sub{font-size:11px;color:#7a7367;margin:0 0 10px}'
        'table{border-collapse:collapse;width:100%;font-size:9px}'
        'th{background:#8c5a2b;color:#fff;text-align:left;padding:4px;border:1px solid #d9c9b4}'
        'td{padding:4px;border:1px solid #d9c9b4;vertical-align:top}'
        'tr:nth-child(even) td{background:#fbf5ec}thead{display:table-header-group}'
        '</style></head><body><h1>$title</h1><p class="sub">$subtitle</p><table><thead><tr>');
  for (final h in headers) {
    buf.write('<th>$h</th>');
  }
  buf.write('</tr></thead><tbody>');
  for (final r in rows) {
    buf.write('<tr>');
    for (final c in r) {
      buf.write('<td>$c</td>');
    }
    buf.write('</tr>');
  }
  buf.write('</tbody></table></body></html>');
  jsLog('pv: html ${buf.length} chars');
  final blob = html.Blob([buf.toString()], 'text/html');
  final url = html.Url.createObjectUrlFromBlob(blob);
  jsLog('pv: opening');
  html.window.open(url, '_blank');
  jsLog('pv: opened');
  return 'a new tab';
}

/// Opens a print view from a whole HTML document.
Future<String> openPrintHtml(String title, String bodyHtml) async {
  jsLog('pv: raw html ${bodyHtml.length} chars');
  final blob = html.Blob([bodyHtml], 'text/html');
  final url = html.Url.createObjectUrlFromBlob(blob);
  html.window.open(url, '_blank');
  jsLog('pv: raw opened');
  return 'a new tab';
}
