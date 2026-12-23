import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../osce_sheet.dart';
import '../state.dart';
import '../theme.dart';
import 'widgets.dart';

/// One checklist row while it is being typed.
class OsceItemRow {
  final TextEditingController text;
  final TextEditingController marks;
  OsceItemRow({String text = '', String marks = ''})
      : text = TextEditingController(text: text),
        marks = TextEditingController(text: marks);

  void dispose() {
    text.dispose();
    marks.dispose();
  }
}

/// The OSCE station being edited: the profile the examiner reads, the stem the
/// student meets, and the checklist the station is marked against. Kept apart
/// from the question editor so both the bank and the semester page can open it.
class OsceDraft {
  final TextEditingController stationNo = TextEditingController();
  final TextEditingController objective = TextEditingController();
  final TextEditingController venue = TextEditingController();
  final TextEditingController minutes = TextEditingController();
  final TextEditingController totalMarks = TextEditingController();
  final TextEditingController resources = TextEditingController();
  final TextEditingController opening = TextEditingController();
  final TextEditingController scenario = TextEditingController();
  final TextEditingController patientName = TextEditingController();
  final TextEditingController patientAge = TextEditingController();
  final TextEditingController complaint = TextEditingController();
  final TextEditingController setting = TextEditingController();
  final TextEditingController examiner = TextEditingController();
  final TextEditingController student = TextEditingController();
  final List<OsceItemRow> items = [];
  int? typeId;
  String attachmentName = '';
  Uint8List? attachment;

  double get itemMarks => items.fold<double>(0, (a, b) => a + (double.tryParse(b.marks.text.trim()) ?? 0));

  double get total => double.tryParse(totalMarks.text.trim()) ?? 0;

  bool get matches => total <= 0 ? itemMarks == 0 : (itemMarks - total).abs() < 0.001;

  Future<void> load(int questionId) async {
    final station = await Dao.osceStation(questionId);
    if (station == null) {
      if (items.isEmpty) items.add(OsceItemRow());
      return;
    }
    typeId = station.typeId;
    stationNo.text = station.stationNo;
    objective.text = station.objective;
    venue.text = station.venue;
    minutes.text = station.minutes == 0 ? '' : '${station.minutes}';
    totalMarks.text = station.totalMarks == 0 ? '' : _fmt(station.totalMarks);
    resources.text = station.resources;
    opening.text = station.opening;
    scenario.text = station.scenario;
    patientName.text = station.patientName;
    patientAge.text = station.patientAge;
    complaint.text = station.complaint;
    setting.text = station.setting;
    examiner.text = station.examinerInstructions;
    student.text = station.studentInstructions;
    attachmentName = station.attachmentName;
    attachment = station.attachment;
    items.clear();
    for (final item in station.checklist) {
      items.add(OsceItemRow(text: item.text, marks: _fmt(item.marks)));
    }
    if (items.isEmpty) items.add(OsceItemRow());
  }

  static String _fmt(double n) => n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(1);

  OsceStation stationFor(int questionId) {
    return OsceStation(
      questionId: questionId,
      stationNo: stationNo.text.trim(),
      typeId: typeId,
      objective: objective.text.trim(),
      venue: venue.text.trim(),
      minutes: int.tryParse(minutes.text.trim()) ?? 0,
      totalMarks: double.tryParse(totalMarks.text.trim()) ?? 0,
      resources: resources.text.trim(),
      opening: opening.text.trim(),
      scenario: scenario.text.trim(),
      patientName: patientName.text.trim(),
      patientAge: patientAge.text.trim(),
      complaint: complaint.text.trim(),
      setting: setting.text.trim(),
      examinerInstructions: examiner.text.trim(),
      studentInstructions: student.text.trim(),
      attachmentName: attachmentName,
      attachment: attachment,
      checklist: [
        for (final row in items)
          if (row.text.text.trim().isNotEmpty)
            OsceItem(text: row.text.text.trim(), marks: double.tryParse(row.marks.text.trim()) ?? 0),
      ],
    );
  }

  void dispose() {
    for (final c in [
      stationNo,
      objective,
      venue,
      minutes,
      totalMarks,
      resources,
      opening,
      scenario,
      patientName,
      patientAge,
      complaint,
      setting,
      examiner,
      student,
    ]) {
      c.dispose();
    }
    for (final row in items) {
      row.dispose();
    }
  }
}

/// The station form. Everything the examiner sheet prints is typed here.
class OsceEditorBlock extends StatefulWidget {
  final OsceDraft draft;
  final List<StationType> types;
  final VoidCallback onChanged;
  /// The question this station belongs to, so the sheet can be printed before
  /// the station is saved for the first time.
  final int questionId;
  final String moduleLabel;
  final String topicName;
  const OsceEditorBlock({
    super.key,
    required this.draft,
    required this.types,
    required this.onChanged,
    this.questionId = 0,
    this.moduleLabel = '',
    this.topicName = '',
  });

  @override
  State<OsceEditorBlock> createState() => _OsceEditorBlockState();
}

class _OsceEditorBlockState extends State<OsceEditorBlock> {
  OsceDraft get d => widget.draft;

  StationType? get _type {
    for (final t in widget.types) {
      if (t.id == d.typeId) return t;
    }
    return null;
  }

  bool get _patient => _type?.showsPatient ?? true;
  bool get _equipment => _type?.showsEquipment ?? false;
  bool get _attachment => _type?.showsAttachment ?? false;

  Widget _field(String label, TextEditingController c, {String? hint, int lines = 1, bool number = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: c,
        minLines: lines,
        maxLines: lines > 1 ? null : 1,
        keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : null,
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(labelText: label, hintText: hint, alignLabelWithHint: true, isDense: true),
        onChanged: (_) => widget.onChanged(),
      ),
    );
  }

  Future<void> _export({required bool word}) async {
    final type = _type;
    final sheet = OsceSheet(
      station: d.stationFor(widget.questionId),
      typeName: type?.name ?? '',
      moduleLabel: widget.moduleLabel,
      topicName: widget.topicName,
      semesterName: AppState.I.currentTerm?.name ?? '',
    );
    try {
      final saved = await saveOsceSheet(sheet, word: word);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Saved to $saved')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not build the sheet: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final mismatch = !d.matches;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: () => _export(word: false),
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 15),
              label: const Text('Station PDF'),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: () => _export(word: true),
              icon: const Icon(Icons.description_outlined, size: 15),
              label: const Text('Station Word'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        AppCard(
          title: 'Station profile',
          subtitle: 'What the examiner reads before the station starts',
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: _field('Station number', d.stationNo, hint: '1')),
                  const SizedBox(width: 10),
                  Expanded(child: _field('Minutes', d.minutes, hint: '8', number: true)),
                ],
              ),
              DropdownButtonFormField<int>(
                initialValue: d.typeId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Type of station', isDense: true),
                items: [
                  for (final t in widget.types)
                    if (!t.hidden) DropdownMenuItem(value: t.id, child: Text(t.name, style: const TextStyle(fontSize: 13))),
                ],
                onChanged: (v) {
                  setState(() => d.typeId = v);
                  widget.onChanged();
                },
              ),
              const SizedBox(height: 10),
              _field('Objective of the station', d.objective, hint: 'By the end of this station the student should...', lines: 2),
              Row(
                children: [
                  Expanded(child: _field('Venue', d.venue, hint: 'Skills lab 2')),
                  const SizedBox(width: 10),
                  Expanded(child: _field('Total marks', d.totalMarks, hint: '20', number: true)),
                ],
              ),
              if (_equipment) _field('Equipment and resources', d.resources, hint: 'One per line', lines: 3),
            ],
          ),
        ),
        const SizedBox(height: 10),
        AppCard(
          title: 'The station',
          subtitle: 'What the student meets',
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _field('Opening statement', d.opening, hint: 'Good morning, my name is... I am here because...', lines: 2),
              _field('Scenario / setting', d.scenario, hint: 'Where the student walks in and what is in front of them', lines: 3),
              if (_patient) ...[
                Row(
                  children: [
                    Expanded(child: _field('Patient name', d.patientName)),
                    const SizedBox(width: 10),
                    Expanded(child: _field('Age', d.patientAge, number: true)),
                  ],
                ),
                _field('Presenting complaint', d.complaint, lines: 2),
                _field('Setting', d.setting, hint: 'Emergency department, outpatient clinic...'),
              ],
              if (_attachment) ...[
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await FilePicker.pickFiles();
                        final file = picked.firstOrNull;
                        if (file == null) return;
                        try {
                          final bytes = await file.readAsBytes();
                          setState(() {
                            d.attachment = bytes;
                            d.attachmentName = file.name;
                          });
                          widget.onChanged();
                        } catch (_) {
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context)
                              .showSnackBar(const SnackBar(content: Text('Could not read that file.')));
                        }
                      },
                      icon: const Icon(Icons.attach_file, size: 16),
                      label: Text(d.attachmentName.isEmpty ? 'Attach the image or report' : d.attachmentName),
                    ),
                    if (d.attachment != null) ...[
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Remove',
                        onPressed: () {
                          setState(() {
                            d.attachment = null;
                            d.attachmentName = '';
                          });
                          widget.onChanged();
                        },
                        icon: Icon(Icons.close, size: 16, color: T.muted),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
              ],
              _field('Instructions to the student', d.student, lines: 3),
              _field('Instructions to the examiner', d.examiner, lines: 3),
            ],
          ),
        ),
        const SizedBox(height: 10),
        AppCard(
          title: 'Checklist',
          subtitle: 'What the examiner ticks, and what each item is worth',
          trailing: Text(
            '${_OsceFmt(d.itemMarks)} / ${_OsceFmt(d.total)}',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: mismatch ? T.red : T.green),
          ),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < d.items.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: d.items[i].text,
                          style: const TextStyle(fontSize: 13),
                          decoration: InputDecoration(
                            hintText: 'Observable action ${i + 1}',
                            isDense: true,
                          ),
                          onChanged: (_) => widget.onChanged(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 62,
                        child: TextField(
                          controller: d.items[i].marks,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          style: const TextStyle(fontSize: 13),
                          decoration: const InputDecoration(hintText: '0', isDense: true),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove',
                        onPressed: d.items.length == 1
                            ? null
                            : () {
                                setState(() => d.items.removeAt(i).dispose());
                                widget.onChanged();
                              },
                        icon: Icon(Icons.close, size: 15, color: T.faint),
                        visualDensity: VisualDensity.compact,
                        constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 4),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: () {
                      setState(() => d.items.add(OsceItemRow()));
                      widget.onChanged();
                    },
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Item'),
                  ),
                  const Spacer(),
                  if (mismatch)
                    Text('The items do not add up to the total marks',
                        style: TextStyle(fontSize: 11, color: T.red)),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

String _OsceFmt(double n) => n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(1);
