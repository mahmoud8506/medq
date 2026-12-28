/// How a chapter's prose is broken up and set: one sentence per line, as the
/// teacher asked, with the line justified only when it fills the measure.
library;

/// Splits a paragraph into sentences at a full stop, question mark or
/// exclamation mark that is followed by a space. Decimal numbers such as
/// «12.5» and abbreviations inside a word are left alone.
List<String> splitSentences(String text) {
  final out = <String>[];
  final buffer = StringBuffer();
  final chars = text.runes.toList();
  for (var i = 0; i < chars.length; i++) {
    final ch = String.fromCharCode(chars[i]);
    buffer.write(ch);
    final end = ch == '.' || ch == '?' || ch == '!' || ch == '؛' || ch == '؟';
    if (!end) continue;
    final next = i + 1 < chars.length ? String.fromCharCode(chars[i + 1]) : ' ';
    final afterNext = i + 2 < chars.length ? String.fromCharCode(chars[i + 2]) : ' ';
    final digitBefore = i > 0 && RegExp(r'\d').hasMatch(String.fromCharCode(chars[i - 1]));
    final digitAfter = RegExp(r'\d').hasMatch(next);
    if (digitBefore && digitAfter) continue; // 12.5 stays whole
    if (next == ' ' || next == '\n') {
      final s = buffer.toString().trim();
      if (s.isNotEmpty) out.add(s);
      buffer.clear();
      if (next == ' ' && afterNext == ' ') i++; // skip the second space
    }
  }
  final rest = buffer.toString().trim();
  if (rest.isNotEmpty) out.add(rest);
  return out;
}

/// A line is justified only when it is long enough to fill most of the
/// measure; a short sentence set justified would open a wide gap.
bool sentenceFillsLine(String sentence, {int measure = 72}) =>
    sentence.trim().length >= measure;
