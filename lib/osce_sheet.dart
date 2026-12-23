import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'db/dao.dart';
import 'docx.dart';
import 'models.dart';
import 'pdf.dart';
import 'theme.dart';
import 'ui/save_file.dart';
import 'ui/widgets.dart';
import 'xlsx.dart';

/// The station sheet the examiner gets: header, station details, instructions,
/// tasks and the checklist with its marks. Built once here so the PDF, the Word
/// file and the screen all say the same thing.
class OsceSheet {
  final OsceStation station;
  final String typeName;
  final String moduleLabel;
  final String topicName;
  final String semesterName;

  const OsceSheet({
    required this.station,
    this.typeName = '',
    this.moduleLabel = '',
    this.topicName = '',
    this.semesterName = '',
  });

  String get title => 'Station ${station.stationNo.isEmpty ? '' : station.stationNo}';
  String get fmtTotal => _fmt(station.totalMarks);
  String get fmtItems => _fmt(station.checklistMarks);

  static String _fmt(double n) => n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(1);

  Future<Uint8List> pdf() async {
    final doc = PdfDoc(title: 'MedQ OSCE station');
    doc.heading(semesterName.isEmpty ? 'OSCE station' : semesterName, size: 12);
    doc.heading('$title${typeName.isEmpty ? '' : ' · $typeName'}', size: 16);
    doc.text([
      if (moduleLabel.isNotEmpty) moduleLabel,
      if (topicName.isNotEmpty) topicName,
      if (station.venue.isNotEmpty) 'Venue: ${station.venue}',
      if (station.minutes > 0) 'Time: ${station.minutes} minutes',
      'Total marks: $fmtTotal',
    ].join('  ·  '), size: 9);
    doc.space(6);
    if (station.objective.isNotEmpty) {
      doc.heading('Objective', size: 11);
      doc.text(station.objective);
      doc.space(4);
    }
    if (station.opening.isNotEmpty) {
      doc.heading('Opening statement', size: 11);
      doc.text(station.opening);
      doc.space(4);
    }
    if (station.scenario.isNotEmpty) {
      doc.heading('Scenario', size: 11);
      doc.text(station.scenario);
      doc.space(4);
    }
    final patient = [
      if (station.patientName.isNotEmpty) 'Name: ${station.patientName}',
      if (station.patientAge.isNotEmpty) 'Age: ${station.patientAge}',
      if (station.complaint.isNotEmpty) 'Complaint: ${station.complaint}',
      if (station.setting.isNotEmpty) 'Setting: ${station.setting}',
    ];
    if (patient.isNotEmpty) {
      doc.heading('Patient', size: 11);
      doc.text(patient.join('  ·  '));
      doc.space(4);
    }
    if (station.resources.isNotEmpty) {
      doc.heading('Equipment and resources', size: 11);
      doc.text(station.resources);
      doc.space(4);
    }
    if (station.studentInstructions.isNotEmpty) {
      doc.heading('Instructions to the student', size: 11);
      doc.text(station.studentInstructions);
      doc.space(4);
    }
    if (station.examinerInstructions.isNotEmpty) {
      doc.heading('Instructions to the examiner', size: 11);
      doc.text(station.examinerInstructions);
      doc.space(4);
    }
    if (station.checklist.isNotEmpty) {
      doc.heading('Checklist', size: 11);
      doc.table(
        const ['Item', 'Marks', 'Given'],
        [
          for (final item in station.checklist) [item.text, _fmt(item.marks), ''],
        ],
        flex: const [8, 2, 2],
      );
      doc.space(4);
      doc.entry('Items total', '$fmtItems of $fmtTotal');
    }
    return doc.build();
  }

  List<Object> docxBlocks() {
    final blocks = <Object>[
      DocBlock(semesterName.isEmpty ? 'OSCE station' : semesterName, size: 18),
      DocBlock('$title${typeName.isEmpty ? '' : ' · $typeName'}', bold: true, size: 32),
      DocBlock([
        if (moduleLabel.isNotEmpty) moduleLabel,
        if (topicName.isNotEmpty) topicName,
        if (station.venue.isNotEmpty) 'Venue: ${station.venue}',
        if (station.minutes > 0) 'Time: ${station.minutes} minutes',
        'Total marks: $fmtTotal',
      ].join('  ·  '), size: 18),
    ];
    void section(String title, String body) {
      if (body.trim().isEmpty) return;
      blocks.add(DocBlock(title, bold: true, size: 24));
      blocks.add(DocBlock(body, size: 20));
    }

    section('Objective', station.objective);
    section('Opening statement', station.opening);
    section('Scenario', station.scenario);
    section(
        'Patient',
        [
          if (station.patientName.isNotEmpty) 'Name: ${station.patientName}',
          if (station.patientAge.isNotEmpty) 'Age: ${station.patientAge}',
          if (station.complaint.isNotEmpty) 'Complaint: ${station.complaint}',
          if (station.setting.isNotEmpty) 'Setting: ${station.setting}',
        ].join('  ·  '));
    section('Equipment and resources', station.resources);
    section('Instructions to the student', station.studentInstructions);
    section('Instructions to the examiner', station.examinerInstructions);
    if (station.checklist.isNotEmpty) {
      blocks.add(const DocBlock('Checklist', bold: true, size: 24));
      blocks.add(DocTable(
        const ['Item / step', 'Marks', 'Tick'],
        [
          for (final item in station.checklist) [item.text, _fmt(item.marks), ''],
          ['Total', '$fmtItems of $fmtTotal', ''],
        ],
        widths: const [6200, 1200, 1200],
      ));
    }
    return blocks;
  }

  Future<Uint8List> docx() async => buildDocx(docxBlocks());
}

/// Reads the station fields out of the import sheet: one row per station, with
/// the checklist written as "item = marks" separated by bars.
class OsceSheetRow {
  final String stationNo;
  final String typeName;
  final String objective;
  final String venue;
  final int minutes;
  final double totalMarks;
  final String resources;
  final String opening;
  final String scenario;
  final String patientName;
  final String patientAge;
  final String complaint;
  final String setting;
  final String examiner;
  final String student;
  final List<OsceItem> checklist;
  final String moduleCode;
  final String topicName;

  const OsceSheetRow({
    required this.stationNo,
    required this.typeName,
    required this.objective,
    required this.venue,
    required this.minutes,
    required this.totalMarks,
    required this.resources,
    required this.opening,
    required this.scenario,
    required this.patientName,
    required this.patientAge,
    required this.complaint,
    required this.setting,
    required this.examiner,
    required this.student,
    required this.checklist,
    required this.moduleCode,
    required this.topicName,
  });
}

const osceSheetHeaders = [
  'Station',
  'Type',
  'Module',
  'Topic',
  'Objective',
  'Venue',
  'Minutes',
  'Total marks',
  'Resources',
  'Opening statement',
  'Scenario',
  'Patient name',
  'Age',
  'Complaint',
  'Setting',
  'Instructions to student',
  'Instructions to examiner',
  'Checklist',
];

/// One row of the template, so the shape is obvious before anything is typed.
List<List<Object?>> osceTemplateRows() => [
      osceSheetHeaders,
      [
        '1',
        'Consultation / history',
        'ANC',
        'Booking visit',
        'Take a focused history from a woman at 34 weeks with a headache',
        'Hall B',
        8,
        20,
        'Blood pressure machine, urine dipsticks',
        'Good morning, I have had a headache since yesterday.',
        'A 34 week pregnant woman in the antenatal clinic',
        'Mariam Hassan',
        29,
        'Headache and blurred vision for one day',
        'Antenatal clinic',
        'Introduce yourself and take a focused history in 6 minutes',
        'Mark each item when you see it; do not prompt',
        'Washes hands = 2 | Introduces self = 1 | Asks about visual disturbance = 2',
      ],
    ];

List<List<String>> osceGrid(List<OsceStation> stations, {List<String> moduleCodes = const [], List<String> topicNames = const [], List<String> typeNames = const []}) {
  final rows = <List<String>>[osceSheetHeaders];
  for (var i = 0; i < stations.length; i++) {
    final s = stations[i];
    rows.add([
      s.stationNo,
      i < typeNames.length ? typeNames[i] : '',
      i < moduleCodes.length ? moduleCodes[i] : '',
      i < topicNames.length ? topicNames[i] : '',
      s.objective,
      s.venue,
      s.minutes == 0 ? '' : '${s.minutes}',
      OsceSheet._fmt(s.totalMarks),
      s.resources,
      s.opening,
      s.scenario,
      s.patientName,
      s.patientAge,
      s.complaint,
      s.setting,
      s.studentInstructions,
      s.examinerInstructions,
      [for (final item in s.checklist) '${item.text} = ${OsceSheet._fmt(item.marks)}'].join(' | '),
    ]);
  }
  return rows;
}

/// Parses the checklist cell: "Washes hands = 2 | Introduces self = 1".
List<OsceItem> parseOsceChecklist(String raw) {
  final items = <OsceItem>[];
  for (final part in raw.split(RegExp(r'[|\n]'))) {
    final text = part.trim();
    if (text.isEmpty) continue;
    final m = RegExp(r'^(.*?)[\s=:-]*([0-9]+(?:\.[0-9]+)?)\s*$').firstMatch(text);
    if (m == null) {
      items.add(OsceItem(text: text));
      continue;
    }
    final label = m.group(1)!.trim();
    items.add(OsceItem(text: label.isEmpty ? text : label, marks: double.tryParse(m.group(2)!) ?? 0));
  }
  return items;
}

/// Reads the imported grid into station rows, skipping the header row.
List<OsceSheetRow> parseOsceSheet(List<List<String>> grid) {
  if (grid.isEmpty) return const [];
  var headerAt = 0;
  for (var i = 0; i < grid.length && i < 4; i++) {
    final cells = grid[i].map((c) => c.toLowerCase()).toList();
    if (cells.any((c) => c.contains('station'))) {
      headerAt = i;
      break;
    }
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

  final iStation = col(['station']);
  final iType = col(['type']);
  final iModule = col(['module']);
  final iTopic = col(['topic']);
  final iObjective = col(['objective']);
  final iVenue = col(['venue']);
  final iMinutes = col(['minute']);
  final iTotal = col(['total']);
  final iResources = col(['resource', 'equipment']);
  final iOpening = col(['opening']);
  final iScenario = col(['scenario']);
  final iName = col(['patient name', 'name']);
  final iAge = col(['age']);
  final iComplaint = col(['complaint']);
  final iSetting = col(['setting']);
  final iStudent = col(['instructions to student', 'student']);
  final iExaminer = col(['instructions to examiner', 'examiner']);
  final iChecklist = col(['checklist', 'items']);

  String cell(List<String> row, int? i) => i == null || i >= row.length ? '' : row[i].trim();
  final out = <OsceSheetRow>[];
  for (var r = headerAt + 1; r < grid.length; r++) {
    final row = grid[r];
    if (row.every((c) => c.trim().isEmpty)) continue;
    out.add(OsceSheetRow(
      stationNo: cell(row, iStation),
      typeName: cell(row, iType),
      objective: cell(row, iObjective),
      venue: cell(row, iVenue),
      minutes: int.tryParse(cell(row, iMinutes)) ?? 0,
      totalMarks: double.tryParse(cell(row, iTotal)) ?? 0,
      resources: cell(row, iResources),
      opening: cell(row, iOpening),
      scenario: cell(row, iScenario),
      patientName: cell(row, iName),
      patientAge: cell(row, iAge),
      complaint: cell(row, iComplaint),
      setting: cell(row, iSetting),
      examiner: cell(row, iExaminer),
      student: cell(row, iStudent),
      checklist: parseOsceChecklist(cell(row, iChecklist)),
      moduleCode: cell(row, iModule),
      topicName: cell(row, iTopic),
    ));
  }
  return out;
}

/// Every station in one Word file: each station followed by its examiner
/// instructions and marked checklist, then a rule before the next station.
Future<String> saveOsceAllWord(List<OsceSheet> sheets, {required String fileName, required String subtitle}) async {
  final blocks = <Object>[
    DocBlock('OSCE stations', bold: true, size: 34, spaceAfter: 60),
    DocBlock(subtitle, size: 20, spaceAfter: 40),
    DocBlock('${sheets.length} stations', size: 18, spaceAfter: 200),
  ];
  for (var i = 0; i < sheets.length; i++) {
    blocks.add(DocBlock('Station ${i + 1}', bold: true, size: 22, spaceAfter: 60));
    blocks.addAll(sheets[i].docxBlocks());
    blocks.add(const DocBlock('', rule: true, spaceAfter: 200));
  }
  return saveBytes(fileName, buildDocx(blocks));
}

/// Saves the station sheet as PDF or Word, and the list as Excel.
Future<String> saveOsceSheet(OsceSheet sheet, {required bool word}) async {
  final name = 'OSCE station ${sheet.station.stationNo.isEmpty ? '' : sheet.station.stationNo}'
          .trim()
          .replaceAll(RegExp(r'[^A-Za-z0-9 ]+'), '') +
      (word ? '.docx' : '.pdf');
  final bytes = word ? await sheet.docx() : await sheet.pdf();
  return saveBytes(name, bytes);
}

Future<String> saveOsceTemplate() async {
  final bytes = buildXlsx([XlsxSheet('OSCE stations', osceTemplateRows())]);
  return saveBytes('MedQ OSCE template.xlsx', bytes);
}

Future<String> saveOsceList(List<OsceStation> stations,
    {List<String> moduleCodes = const [], List<String> topicNames = const [], List<String> typeNames = const []}) async {
  final bytes = buildXlsx([
    XlsxSheet('OSCE stations', osceGrid(stations, moduleCodes: moduleCodes, topicNames: topicNames, typeNames: typeNames))
  ]);
  return saveBytes('MedQ OSCE stations.xlsx', bytes);
}

/// The station sheet as a widget, for the station's own page.
class OsceSheetView extends StatelessWidget {
  final OsceSheet sheet;
  const OsceSheetView({super.key, required this.sheet});

  @override
  Widget build(BuildContext context) {
    final s = sheet.station;
    Widget section(String title, String body) {
      if (body.trim().isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: T.muted)),
            const SizedBox(height: 2),
            Text(body, style: TextStyle(fontSize: 12.5, color: T.ink, height: 1.45)),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        section('Objective', s.objective),
        section('Opening statement', s.opening),
        section('Scenario', s.scenario),
        section('Patient', [
          if (s.patientName.isNotEmpty) 'Name: ${s.patientName}',
          if (s.patientAge.isNotEmpty) 'Age: ${s.patientAge}',
          if (s.complaint.isNotEmpty) 'Complaint: ${s.complaint}',
          if (s.setting.isNotEmpty) 'Setting: ${s.setting}',
        ].join('  ·  ')),
        section('Equipment and resources', s.resources),
        section('Instructions to the student', s.studentInstructions),
        section('Instructions to the examiner', s.examinerInstructions),
        if (s.checklist.isNotEmpty) ...[
          Text('Checklist', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: T.muted)),
          const SizedBox(height: 4),
          for (final item in s.checklist)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Row(
                children: [
                  Expanded(child: Text(item.text, style: TextStyle(fontSize: 12, color: T.inkSoft))),
                  Text(OsceSheet._fmt(item.marks), style: TextStyle(fontSize: 11.5, color: T.muted)),
                ],
              ),
            ),
          const SizedBox(height: 4),
          Text('Items total ${sheet.fmtItems} of ${sheet.fmtTotal}',
              style: TextStyle(fontSize: 11.5, color: (s.totalMarks - s.checklistMarks).abs() < 0.001 ? T.green : T.red)),
        ],
      ],
    );
  }
}
