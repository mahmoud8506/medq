/// Reading a faculty timetable sheet into sessions. Kept free of Flutter so the
/// mapping can be checked on its own: day, time, module, topic and room out of
/// whatever column order the faculty used.
library;

/// The least a module has to be for a sheet row to find it.
class ModuleRef {
  final int id;
  final String code;
  final String name;
  const ModuleRef(this.id, this.code, this.name);
}

/// One session read out of a sheet, before anything is saved.
class TimetableRow {
  final int weekday; // DateTime.monday ... DateTime.sunday
  final int day; // 0 = Sunday, for the grid column
  final String start;
  final String end;
  final String topic;
  final String place;
  final int? moduleId;
  final String moduleLabel;
  final String? date; // yyyy-mm-dd, when the sheet says which day it falls on
  const TimetableRow({
    required this.weekday,
    required this.day,
    required this.start,
    required this.end,
    required this.topic,
    required this.place,
    required this.moduleId,
    required this.moduleLabel,
    required this.date,
  });
}

class TimetableParse {
  final List<TimetableRow> rows;
  final List<String> problems;
  const TimetableParse(this.rows, this.problems);
}

/// Reads the sheet. Day and time are the only columns it insists on; week,
/// date, module, topic and room are used when the sheet has them.
TimetableParse parseTimetableSheet(
  List<List<String>> grid,
  List<ModuleRef> modules, {
  required DateTime Function(int week) weekStart,
  int weeks = 16,
}) {
  final problems = <String>[];
  if (grid.isEmpty) return const TimetableParse([], []);
  var headerAt = -1;
  for (var i = 0; i < grid.length && i < 6; i++) {
    final cells = grid[i].map((c) => c.toLowerCase().trim()).toList();
    final hits = cells.where((c) => c.contains('day') || c.contains('time') || c.contains('module')).length;
    if (hits >= 2) {
      headerAt = i;
      break;
    }
  }
  if (headerAt < 0) {
    problems.add('No header row with Day, Time and Module was found.');
    return TimetableParse(const [], problems);
  }
  final header = grid[headerAt].map((c) => c.toLowerCase().trim()).toList();
  int? col(List<String> keys) {
    for (var i = 0; i < header.length; i++) {
      for (final k in keys) {
        if (header[i] == k || header[i].startsWith(k)) return i;
      }
    }
    return null;
  }

  final dayCol = col(['day', 'يوم']);
  final dateCol = col(['date', 'تاريخ']);
  final weekCol = col(['week', 'أسبوع']);
  final fromCol = col(['from', 'start', 'time', 'من', 'وقت']);
  final toCol = col(['to', 'end', 'إلى']);
  final moduleCol = col(['module', 'course', 'code', 'موديول', 'مقرر']);
  final topicCol = col(['topic', 'lecture', 'subject', 'title', 'توبيك', 'موضوع']);
  final roomCol = col(['room', 'place', 'hall', 'location', 'قاعة']);

  String cell(List<String> row, int? i) => i == null || i >= row.length ? '' : row[i].trim();

  final rows = <TimetableRow>[];
  for (var i = headerAt + 1; i < grid.length; i++) {
    final row = grid[i];
    if (row.every((c) => c.trim().isEmpty)) continue;
    final dayText = cell(row, dayCol);
    final weekday = weekdayFrom(dayText);
    if (weekday == null) {
      if (dayText.isNotEmpty) problems.add('Row ${i + 1}: "$dayText" is not a day I know, skipped.');
      continue;
    }
    var from = timeOf(cell(row, fromCol));
    var to = timeOf(cell(row, toCol));
    if (from == null && cell(row, fromCol).contains(RegExp(r'[-–]'))) {
      final parts = cell(row, fromCol).split(RegExp(r'[-–]'));
      if (parts.length > 1) {
        from = timeOf(parts.first);
        to ??= timeOf(parts[1]);
      }
    }
    if (from == null) {
      problems.add('Row ${i + 1}: no start time, skipped.');
      continue;
    }
    to ??= addHour(from);
    final moduleText = cell(row, moduleCol);
    final moduleId = moduleFor(moduleText, modules);
    if (moduleText.isNotEmpty && moduleId == null) {
      problems.add('Row ${i + 1}: module "$moduleText" is not in this semester, kept without a module.');
    }
    final weekNo = int.tryParse(cell(row, weekCol).replaceAll(RegExp(r'[^0-9]'), ''));
    var date = dateOf(cell(row, dateCol));
    if (date == null && weekNo != null) {
      final clamped = weekNo < 1 ? 1 : (weekNo > weeks ? weeks : weekNo);
      final start = weekStart(clamped);
      final d = start.add(Duration(days: (weekday - DateTime.sunday) % 7));
      date = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    }
    final topicText = cell(row, topicCol);
    rows.add(TimetableRow(
      weekday: weekday,
      day: (weekday - DateTime.sunday) % 7,
      start: from,
      end: to,
      topic: topicText.isEmpty ? (moduleText.isEmpty ? 'Session' : moduleText) : topicText,
      place: cell(row, roomCol),
      moduleId: moduleId,
      moduleLabel: moduleText,
      date: date,
    ));
  }
  return TimetableParse(rows, problems);
}

int? moduleFor(String text, List<ModuleRef> modules) {
  final t = text.trim().toLowerCase();
  if (t.isEmpty) return null;
  for (final m in modules) {
    if (m.code.toLowerCase() == t || m.name.toLowerCase() == t) return m.id;
  }
  for (final m in modules) {
    if (t.contains(m.code.toLowerCase()) || m.name.toLowerCase().contains(t)) return m.id;
  }
  return null;
}

int? weekdayFrom(String text) {
  final t = text.trim().toLowerCase();
  if (t.isEmpty) return null;
  const map = {
    'sun': DateTime.sunday, 'sunday': DateTime.sunday, 'الأحد': DateTime.sunday, 'الاحد': DateTime.sunday,
    'mon': DateTime.monday, 'monday': DateTime.monday, 'الإثنين': DateTime.monday, 'الاثنين': DateTime.monday,
    'tue': DateTime.tuesday, 'tuesday': DateTime.tuesday, 'الثلاثاء': DateTime.tuesday,
    'wed': DateTime.wednesday, 'wednesday': DateTime.wednesday, 'الأربعاء': DateTime.wednesday,
    'الاربعاء': DateTime.wednesday,
    'thu': DateTime.thursday, 'thursday': DateTime.thursday, 'الخميس': DateTime.thursday,
    'fri': DateTime.friday, 'friday': DateTime.friday, 'الجمعة': DateTime.friday,
    'sat': DateTime.saturday, 'saturday': DateTime.saturday, 'السبت': DateTime.saturday,
  };
  for (final e in map.entries) {
    if (t == e.key || t.startsWith(e.key)) return e.value;
  }
  return null;
}

/// Excel keeps a time as a fraction of a day, so 0.375 is 09:00. A plain "9" is
/// nine in the morning and "09:30" is itself.
String? timeOf(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return null;
  final frac = double.tryParse(t);
  if (frac != null) {
    if (frac >= 0 && frac < 1) {
      final minutes = (frac * 24 * 60).round();
      return '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';
    }
    if (frac >= 1 && frac < 24) return '${frac.toInt().toString().padLeft(2, '0')}:00';
    return null;
  }
  final ampm = RegExp(r'^(\d{1,2})(?:[:.](\d{2}))?\s*(am|pm)$', caseSensitive: false).firstMatch(t);
  if (ampm != null) {
    var h = int.parse(ampm.group(1)!);
    final mm = int.tryParse(ampm.group(2) ?? '') ?? 0;
    final pm = ampm.group(3)!.toLowerCase() == 'pm';
    if (pm && h < 12) h += 12;
    if (!pm && h == 12) h = 0;
    return '${h.toString().padLeft(2, '0')}:${mm.toString().padLeft(2, '0')}';
  }
  final m = RegExp(r'^(\d{1,2})[:.](\d{2})').firstMatch(t);
  if (m != null) {
    final h = int.parse(m.group(1)!);
    final mm = int.parse(m.group(2)!);
    if (h <= 23 && mm <= 59) {
      return '${h.toString().padLeft(2, '0')}:${mm.toString().padLeft(2, '0')}';
    }
    return null;
  }
  final hourOnly = int.tryParse(t);
  if (hourOnly != null && hourOnly >= 0 && hourOnly <= 23) {
    return '${hourOnly.toString().padLeft(2, '0')}:00';
  }
  return null;
}

String addHour(String hhmm) {
  final parts = hhmm.split(':');
  final h = (int.tryParse(parts.first) ?? 9) + 1;
  final m = parts.length > 1 ? parts[1] : '00';
  return '${h.toString().padLeft(2, '0')}:$m';
}

String? dateOf(String raw) {
  final t = raw.trim();
  if (t.isEmpty) return null;
  final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(t);
  if (iso != null) {
    final d = DateTime(int.parse(iso.group(1)!), int.parse(iso.group(2)!), int.parse(iso.group(3)!));
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }
  final dmy = RegExp(r'^(\d{1,2})[/.-](\d{1,2})[/.-](\d{2,4})$').firstMatch(t);
  if (dmy != null) {
    var y = int.parse(dmy.group(3)!);
    if (y < 100) y += 2000;
    final d = DateTime(y, int.parse(dmy.group(2)!), int.parse(dmy.group(1)!));
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }
  return null;
}
