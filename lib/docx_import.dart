/// Reads questions out of a Word .docx, for the import review screen.
///
/// A .docx is a zip of XML parts, so this walks word/document.xml paragraph by
/// paragraph and turns the usual exam layout (numbered stem, lettered options,
/// an answer line) into drafts the teacher reviews before anything is saved.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

class ImportedQuestion {
  final int number;
  String text;
  final List<String> options;
  int? correct;
  String? explanation;
  bool keep;

  ImportedQuestion(this.number, this.text,
      {List<String>? options, this.correct, this.explanation, this.keep = true})
      : options = options ?? <String>[];

  bool get complete => text.trim().isNotEmpty && (options.isEmpty || correct != null);
  String? get warning {
    if (text.trim().isEmpty) return 'No question text';
    if (options.isNotEmpty && correct == null) return 'No correct answer marked';
    return null;
  }
}

final _questionStart = RegExp(r'^\s*(\d{1,3})\s*[.)\-]\s+(.*)$');
final _optionLine = RegExp(r'^\s*[\(\[]?([A-Ea-e])[\)\].\-:]\s*(.*)$');
final _answerLine = RegExp(r'^\s*(?:correct\s+)?answer(?:\s+key)?\s*[:=\-]\s*([A-Ea-e])\b\s*(.*)$', caseSensitive: false);
final _explLine = RegExp(r'^\s*(?:explanation|rationale|comment|note)\s*[:=\-]\s*(.*)$', caseSensitive: false);
final _marksLine = RegExp(r'^\s*[\(\[]?\s*(\d+(?:\.\d+)?)\s*(?:marks?|درجات?)\s*[\)\]]?\s*$', caseSensitive: false);

/// Parses the document into question drafts, in document order.
List<ImportedQuestion> parseDocxQuestions(Uint8List bytes) {
  final xmlText = _documentXml(bytes);
  if (xmlText == null) return const [];
  final doc = XmlDocument.parse(xmlText);
  final paras = <_Para>[];
  for (final p in doc.findAllElements('w:p')) {
    final runs = <_Run>[];
    for (final r in p.findAllElements('w:r')) {
      final buf = StringBuffer();
      for (final t in r.findElements('w:t')) {
        buf.write(t.innerText);
      }
      if (buf.isEmpty) continue;
      final rPr = r.findElements('w:rPr').firstOrNull;
      final bold = rPr?.findElements('w:b').isNotEmpty ?? false;
      runs.add(_Run(buf.toString(), bold));
    }
    if (runs.isEmpty) continue;
    paras.add(_Para(runs));
  }
  return _questionsFromParas(paras);
}

/// The same parser over plain text, for a PDF that was read page by page or a
/// text file: one line is one paragraph, with no bold to lean on.
List<ImportedQuestion> parsePlainTextQuestions(String text) {
  final paras = <_Para>[
    for (final line in text.split(RegExp(r'\r?\n')))
      if (line.trim().isNotEmpty) _Para([_Run(line.trim(), false)]),
  ];
  return _questionsFromParas(paras);
}

String? _documentXml(Uint8List bytes) {
  try {
    final archive = ZipDecoder().decodeBytes(bytes);
    for (final f in archive.files) {
      if (f.name == 'word/document.xml') {
        final data = f.content;
        return utf8.decode(data is List<int> ? data : (data as dynamic));
      }
    }
  } catch (_) {
    return null;
  }
  return null;
}

class _Run {
  final String text;
  final bool bold;
  const _Run(this.text, this.bold);
}

class _Para {
  final List<_Run> runs;
  const _Para(this.runs);
  String get text => runs.map((r) => r.text).join().trim();
  bool get anyBold => runs.any((r) => r.bold && r.text.trim().isNotEmpty);
  String get boldText => runs.where((r) => r.bold).map((r) => r.text).join().trim();
}

List<ImportedQuestion> _questionsFromParas(List<_Para> paras) {
  final out = <ImportedQuestion>[];
  ImportedQuestion? current;
  var lastWasOption = false;
  var counter = 0;

  void close() {
    if (current == null) return;
    final q = current!;
    if (q.text.trim().isNotEmpty || q.options.isNotEmpty) out.add(q);
    current = null;
    lastWasOption = false;
  }

  for (final p in paras) {
    final raw = p.text;
    if (raw.isEmpty) continue;

    // A bold-only line is a section heading ("Section A", module name); it ends
    // the current question but is not a question itself.
    if (p.anyBold &&
        p.boldText == raw &&
        !_questionStart.hasMatch(raw) &&
        !_optionLine.hasMatch(raw) &&
        !_answerLine.hasMatch(raw) &&
        !_explLine.hasMatch(raw)) {
      close();
      continue;
    }

    final qs = _questionStart.firstMatch(raw);
    if (qs != null) {
      close();
      counter = int.tryParse(qs.group(1)!) ?? (counter + 1);
      current = ImportedQuestion(counter, qs.group(2)!.trim());
      continue;
    }

    final q = current;
    if (q == null) continue;

    final ans = _answerLine.firstMatch(raw);
    if (ans != null) {
      q.correct = ans.group(1)!.toUpperCase().codeUnitAt(0) - 65;
      final extra = ans.group(2)!.trim();
      if (extra.isNotEmpty) q.explanation = extra;
      continue;
    }

    final ex = _explLine.firstMatch(raw);
    if (ex != null) {
      q.explanation = ex.group(1)!.trim();
      continue;
    }

    final opt = _optionLine.firstMatch(raw);
    if (opt != null) {
      final letter = opt.group(1)!.toUpperCase().codeUnitAt(0) - 65;
      var body = opt.group(2)!.trim();
      var marked = false;
      if (body.startsWith('*') || body.startsWith('✓')) {
        marked = true;
        body = body.replaceFirst(RegExp(r'^[*✓]\s*'), '');
      }
      if (p.anyBold) marked = true;
      // Keep the letter slot aligned with the letter on the page.
      while (q.options.length < letter) {
        q.options.add('');
      }
      q.options.add(body);
      if (marked) q.correct = letter;
      lastWasOption = true;
      continue;
    }

    if (_marksLine.hasMatch(raw)) continue;

    // Continuation text belongs to the option above it, or to the stem.
    if (lastWasOption && q.options.isNotEmpty) {
      q.options[q.options.length - 1] = '${q.options.last} $raw'.trim();
    } else {
      q.text = '${q.text} $raw'.trim();
    }
  }
  close();
  return out;
}
