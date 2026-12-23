// Checks the timetable sheet reader against a real .xlsx without the app.
// Run: dart run tool/timetable_check.dart <file.xlsx>
import 'dart:io';

import 'package:medq/timetable_import.dart';
import 'package:medq/xlsx.dart';

void main(List<String> args) {
  final path = args.isEmpty ? '/tmp/faculty.xlsx' : args.first;
  final grid = readXlsx(File(path).readAsBytesSync());
  print('rows in sheet: ${grid.length}');
  final start = DateTime(2026, 9, 13);
  DateTime weekStart(int w) => start.add(Duration(days: (w - 1) * 7));
  final modules = const [ModuleRef(1, 'ANC', 'Antenatal Care'), ModuleRef(2, 'L&D', 'Labour & Delivery')];
  final parsed = parseTimetableSheet(grid, modules, weekStart: weekStart, weeks: 18);
  print('sessions: ${parsed.rows.length}  problems: ${parsed.problems.length}');
  for (final p in parsed.problems) {
    print('  ! $p');
  }
  for (final r in parsed.rows) {
    print('  day=${r.weekday} ${r.start}-${r.end} module=${r.moduleId} "${r.topic}" room="${r.place}" date=${r.date}');
  }
  // time and date handling on their own
  print('times: ${[timeOf('0.375'), timeOf('9:00'), timeOf('09:00-10:00'), timeOf('9'), timeOf('2:00 pm'), timeOf('bad')]}');
  print('dates: ${[dateOf('2026-09-21'), dateOf('21/09/2026'), dateOf('x')]}');
  print('days: ${[weekdayFrom('Sun'), weekdayFrom('Tuesday'), weekdayFrom('الأحد'), weekdayFrom('nope')]}');
}
