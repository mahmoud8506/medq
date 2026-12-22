import 'dart:typed_data';

import 'xlsx.dart';

/// One student's row from an answers spreadsheet.
class StudentAnswers {
  final String name;
  final String? studentId;

  /// Question number (1-based, as printed on the paper) to the letters the
  /// student chose: `{'1': {'A'}, '2': {'B', 'D'}}`.
  final Map<int, Set<String>> answers;

  const StudentAnswers({required this.name, this.studentId, required this.answers});

  String answerFor(int number) => (answers[number] ?? const <String>{}).toList().join(',');
}

/// Reads a spreadsheet of student answers: a header row with a name column, an
/// optional id column, and one column per question number (1, 2, 3 ... or Q1,
/// Q2 ...). Everything else is ignored, so a teacher can keep their own layout.
List<StudentAnswers> parseAnswerSheet(Uint8List bytes) {
  final rows = readXlsx(bytes);
  if (rows.isEmpty) return const [];
  final header = rows.first.map((h) => h.trim().toLowerCase()).toList();
  var nameCol = header.indexWhere((h) => h == 'name' || h.contains('name') || h == 'اسم' || h.contains('student'));
  if (nameCol < 0) nameCol = 0;
  final idCol = header.indexWhere((h) => h == 'id' || h == 'code' || h.contains('id') || h.contains('رقم'));

  final questionCols = <int, int>{}; // column index -> question number
  for (var i = 0; i < header.length; i++) {
    final h = header[i].replaceAll(RegExp(r'[^0-9qQ]'), '');
    final n = int.tryParse(h.replaceAll(RegExp(r'[qQ]'), ''));
    if (n != null && n > 0) questionCols[i] = n;
  }
  if (questionCols.isEmpty) return const [];

  final out = <StudentAnswers>[];
  for (var r = 1; r < rows.length; r++) {
    final row = rows[r];
    if (row.every((c) => c.trim().isEmpty)) continue;
    final name = nameCol < row.length ? row[nameCol].trim() : '';
    final answers = <int, Set<String>>{};
    questionCols.forEach((col, number) {
      if (col >= row.length) return;
      final letters = normaliseAnswer(row[col]);
      if (letters.isNotEmpty) answers[number] = letters;
    });
    if (name.isEmpty && answers.isEmpty) continue;
    out.add(StudentAnswers(
      name: name.isEmpty ? 'Student ${out.length + 1}' : name,
      studentId: idCol >= 0 && idCol < row.length && row[idCol].trim().isNotEmpty ? row[idCol].trim() : null,
      answers: answers,
    ));
  }
  return out;
}

/// "b" / "B, d" / "BD" all become the same set of letters.
Set<String> normaliseAnswer(String raw) {
  final up = raw.toUpperCase();
  final out = <String>{};
  for (final ch in up.split('')) {
    if (ch.codeUnitAt(0) >= 65 && ch.codeUnitAt(0) <= 90) out.add(ch);
  }
  return out;
}

/// One question's numbers across the whole group.
class ItemStat {
  final int number;
  final String text;
  final int answered;
  final int correct;
  final double facility; // share who got it right
  final double discrimination; // upper third minus lower third
  final Map<String, int> chosen; // letter -> how many picked it
  final Set<String> key;

  const ItemStat({
    required this.number,
    required this.text,
    required this.answered,
    required this.correct,
    required this.facility,
    required this.discrimination,
    required this.chosen,
    required this.key,
  });

  String get verdict {
    if (answered == 0) return 'No answers';
    if (facility >= 0.9) return 'Too easy';
    if (facility <= 0.3) return 'Too hard';
    if (discrimination < 0.1) return 'Weak discrimination';
    return 'Good';
  }
}

/// A student's mark on the paper.
class StudentMark {
  final String name;
  final String? studentId;
  final double score;
  final double total;
  final int correct;
  final int answered;

  const StudentMark({
    required this.name,
    this.studentId,
    required this.score,
    required this.total,
    required this.correct,
    required this.answered,
  });

  double get percent => total == 0 ? 0 : score / total;
}

/// Marks a whole group against one paper and works out the item analysis.
class MarkingResult {
  final List<StudentMark> students;
  final List<ItemStat> items;

  const MarkingResult({required this.students, required this.items});

  double get average {
    if (students.isEmpty) return 0;
    return students.fold<double>(0, (s, m) => s + m.percent) / students.length;
  }

  int get passed => students.where((s) => s.percent >= 0.5).length;
}

/// `keys` maps the printed question number to the set of correct letters.
MarkingResult markGroup({
  required List<StudentAnswers> rows,
  required Map<int, Set<String>> keys,
  required Map<int, double> marks,
  required Map<int, String> texts,
}) {
  final numbers = keys.keys.toList()..sort();
  final students = <StudentMark>[];
  for (final row in rows) {
    var score = 0.0;
    var total = 0.0;
    var correct = 0;
    var answered = 0;
    for (final n in numbers) {
      final worth = marks[n] ?? 1;
      total += worth;
      final given = row.answers[n] ?? const <String>{};
      if (given.isEmpty) continue;
      answered++;
      final key = keys[n] ?? const <String>{};
      if (key.isNotEmpty && given.length == key.length && given.containsAll(key)) {
        correct++;
        score += worth;
      }
    }
    students.add(StudentMark(
      name: row.name,
      studentId: row.studentId,
      score: score,
      total: total,
      correct: correct,
      answered: answered,
    ));
  }

  // Upper and lower thirds, for discrimination.
  final ranked = [...students]..sort((a, b) => b.percent.compareTo(a.percent));
  final third = (ranked.length / 3).ceil();
  final upper = ranked.take(third).map((s) => s.name).toSet();
  final lower = ranked.reversed.take(third).map((s) => s.name).toSet();

  final items = <ItemStat>[];
  for (final n in numbers) {
    final key = keys[n] ?? const <String>{};
    final chosen = <String, int>{};
    var correct = 0;
    var answered = 0;
    var upperCorrect = 0;
    var lowerCorrect = 0;
    for (final row in rows) {
      final given = row.answers[n] ?? const <String>{};
      if (given.isEmpty) continue;
      answered++;
      for (final letter in given) {
        chosen[letter] = (chosen[letter] ?? 0) + 1;
      }
      final got = key.isNotEmpty && given.length == key.length && given.containsAll(key);
      if (got) {
        correct++;
        if (upper.contains(row.name)) upperCorrect++;
        if (lower.contains(row.name)) lowerCorrect++;
      }
    }
    final upShare = upper.isEmpty ? 0.0 : upperCorrect / upper.length;
    final lowShare = lower.isEmpty ? 0.0 : lowerCorrect / lower.length;
    items.add(ItemStat(
      number: n,
      text: texts[n] ?? '',
      answered: answered,
      correct: correct,
      facility: answered == 0 ? 0 : correct / answered,
      discrimination: upShare - lowShare,
      chosen: chosen,
      key: key,
    ));
  }
  return MarkingResult(students: students, items: items);
}
