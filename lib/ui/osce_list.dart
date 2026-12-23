import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../osce_sheet.dart';
import '../xlsx.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'widgets.dart';
import 'export_actions.dart';

/// One OSCE station as the list shows it.
class OsceRow {
  final Question question;
  final OsceStation? station;
  final String moduleCode;
  final String moduleName;
  final String topicName;
  const OsceRow({
    required this.question,
    this.station,
    this.moduleCode = '',
    this.moduleName = '',
    this.topicName = '',
  });

  String get number {
    final n = station?.stationNo ?? '';
    if (n.trim().isNotEmpty) return n.trim();
    return question.code ?? '#${question.id}';
  }

  double get marks => station?.totalMarks ?? question.marks;
}

/// The OSCE stations of the semester, grouped by module and topic, sorted by
/// station number and filtered by station type. The same widget is used on the
/// semester page and inside the bank, so both always show the same records.
class OsceStationList extends StatefulWidget {
  final bool compact;
  const OsceStationList({super.key, this.compact = false});

  @override
  State<OsceStationList> createState() => OsceStationListState();
}

class OsceStationListState extends State<OsceStationList> {
  bool loading = true;
  List<OsceRow> rows = const [];
  List<StationType> types = const [];
  int? typeFilter;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    final mods = await Dao.modules_();
    final byId = {for (final m in mods) m.id: m};
    final topics = <int, Topic>{};
    for (final m in mods) {
      for (final t in await Dao.topics(m.id)) {
        topics[t.id] = t;
      }
    }
    final questions = await Dao.questions(const QuestionFilter(type: 'osce', limit: 500));
    final stationTypes = await Dao.stationTypes();
    final list = <OsceRow>[];
    for (final q in questions) {
      final station = await Dao.osceStation(q.id);
      final module = q.moduleId == null ? null : byId[q.moduleId];
      list.add(OsceRow(
        question: q,
        station: station,
        moduleCode: module?.code ?? q.moduleCode ?? '',
        moduleName: module?.name ?? q.moduleName ?? '',
        topicName: q.topicId == null ? (q.topicName ?? '') : (topics[q.topicId]?.name ?? q.topicName ?? ''),
      ));
    }
    list.sort((a, b) {
      final c = _num(a.number).compareTo(_num(b.number));
      return c != 0 ? c : a.number.compareTo(b.number);
    });
    if (!mounted) return;
    setState(() {
      rows = list;
      types = stationTypes;
      loading = false;
    });
  }

  static int _num(String s) {
    final m = RegExp(r'\d+').firstMatch(s);
    return m == null ? 9999 : (int.tryParse(m.group(0)!) ?? 9999);
  }

  Future<void> _template() async {
    final saved = await saveOsceTemplate();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Template saved to $saved')));
  }

  Future<void> _exportWord() async {
    final sheets = <OsceSheet>[];
    final typeById = {for (final t in types) t.id: t.name};
    for (final r in rows) {
      final station = r.station;
      if (station == null) continue;
      final typeName = station.typeId == null ? '' : (typeById[station.typeId] ?? '');
      sheets.add(OsceSheet(
        station: station,
        typeName: typeName,
        moduleLabel: r.moduleCode.isEmpty ? r.moduleName : '${r.moduleCode} · ${r.moduleName}',
        topicName: r.topicName,
      ));
    }
    if (sheets.isEmpty) return;
    final saved = await saveOsceAllWord(sheets,
        fileName: 'MedQ OSCE stations.docx', subtitle: '${sheets.length} stations with examiner instructions and checklists');
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Word saved to $saved')));
  }

  Future<void> _export() async {
    final saved = await saveOsceList(
      [for (final r in rows) if (r.station != null) r.station!],
      moduleCodes: [for (final r in rows) if (r.station != null) r.moduleCode],
      topicNames: [for (final r in rows) if (r.station != null) r.topicName],
      typeNames: [for (final r in rows) if (r.station != null) _typeName(r.station!.typeId)],
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Saved to $saved')));
  }

  /// Reads a sheet of stations: one row per station, the checklist written as
  /// "item = marks | item = marks". The preview comes before anything is saved.
  Future<void> _importExcel() async {
    final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['xlsx']);
    final file = picked.firstOrNull;
    if (file == null) return;
    Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (_) {
      _say('Could not read that file.');
      return;
    }
    List<OsceSheetRow> parsed;
    try {
      parsed = parseOsceSheet(readXlsx(bytes));
    } catch (_) {
      _say('That file could not be read as an Excel workbook.');
      return;
    }
    if (parsed.isEmpty) {
      _say('No station rows were found in that sheet.');
      return;
    }
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import OSCE stations', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('${parsed.length} stations ready', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: T.ink)),
                const SizedBox(height: 8),
                for (final r in parsed.take(6))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      '${r.stationNo.isEmpty ? '-' : r.stationNo} · ${r.typeName} · ${r.moduleCode} · '
                      '${r.checklist.length} items · ${r.totalMarks} marks',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: T.inkSoft),
                    ),
                  ),
                if (parsed.length > 6)
                  Text('+ ${parsed.length - 6} more', style: TextStyle(fontSize: 10.5, color: T.muted)),
                const SizedBox(height: 8),
                Text('Each row becomes an OSCE question with its station. Nothing is saved until you press Import.',
                    style: TextStyle(fontSize: 10.5, color: T.muted, height: 1.4)),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Import ${parsed.length}')),
        ],
      ),
    );
    if (ok != true) return;
    final modules = await Dao.modules_();
    for (final r in parsed) {
      int? moduleId;
      for (final m in modules) {
        if (r.moduleCode.isNotEmpty && (m.code.toLowerCase() == r.moduleCode.toLowerCase() || m.name.toLowerCase() == r.moduleCode.toLowerCase())) {
          moduleId = m.id;
        }
      }
      int? topicId;
      if (moduleId != null) {
        for (final t in await Dao.topics(moduleId)) {
          if (r.topicName.isNotEmpty && t.name.toLowerCase() == r.topicName.toLowerCase()) topicId = t.id;
        }
      }
      final typeId = _typeFor(r.typeName);
      final id = await Dao.saveQuestion(QuestionDraft(
        moduleId: moduleId,
        topicId: topicId,
        type: 'osce',
        text: r.scenario.trim().isEmpty ? (r.objective.trim().isEmpty ? 'OSCE station' : r.objective.trim()) : r.scenario.trim(),
        marks: r.totalMarks,
      ));
      await Dao.saveOsceStation(OsceStation(
        questionId: id,
        stationNo: r.stationNo,
        typeId: typeId,
        objective: r.objective,
        venue: r.venue,
        minutes: r.minutes,
        totalMarks: r.totalMarks,
        resources: r.resources,
        opening: r.opening,
        scenario: r.scenario,
        patientName: r.patientName,
        patientAge: r.patientAge,
        complaint: r.complaint,
        setting: r.setting,
        examinerInstructions: r.examiner,
        studentInstructions: r.student,
        checklist: r.checklist,
      ));
    }
    await reload();
    _say('Imported ${parsed.length} stations.');
  }

  int? _typeFor(String name) {
    for (final t in types) {
      if (t.name.toLowerCase() == name.trim().toLowerCase()) return t.id;
    }
    return null;
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  /// The station types of this semester: the five standard ones can be renamed
  /// or hidden, and a type of the person's own can be added with the stem
  /// fields it shows.
  Future<void> _manageTypes() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          Future<void> edit({StationType? type}) async {
            final name = TextEditingController(text: type?.name ?? '');
            final fields = <String>{...?type?.fields};
            final ok = await showDialog<bool>(
              context: ctx,
              builder: (c2) => StatefulBuilder(
                builder: (c2, setInner) => AlertDialog(
                  title: Text(type == null ? 'New station type' : 'Edit station type',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: name,
                        decoration: const InputDecoration(labelText: 'Name', hintText: 'Counselling station'),
                      ),
                      const SizedBox(height: 10),
                      Text('What the stem shows', style: TextStyle(fontSize: 11.5, color: T.muted)),
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: fields.contains('patient'),
                        title: const Text('Patient details', style: TextStyle(fontSize: 13)),
                        onChanged: (on) => setInner(() => on == true ? fields.add('patient') : fields.remove('patient')),
                      ),
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: fields.contains('equipment'),
                        title: const Text('Equipment and resources', style: TextStyle(fontSize: 13)),
                        onChanged: (on) =>
                            setInner(() => on == true ? fields.add('equipment') : fields.remove('equipment')),
                      ),
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: fields.contains('attachment'),
                        title: const Text('An image or a report', style: TextStyle(fontSize: 13)),
                        onChanged: (on) =>
                            setInner(() => on == true ? fields.add('attachment') : fields.remove('attachment')),
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(c2, false), child: const Text('Cancel')),
                    FilledButton(onPressed: () => Navigator.pop(c2, true), child: const Text('Save')),
                  ],
                ),
              ),
            );
            if (ok != true || name.text.trim().isEmpty) return;
            await Dao.saveStationType(
              id: type?.id,
              name: name.text.trim(),
              fields: fields,
              hidden: type?.hidden ?? false,
            );
            await reload();
            setLocal(() {});
          }

          return AlertDialog(
            title: const Text('Station types', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final t in types)
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(t.name, style: TextStyle(fontSize: 13, color: t.hidden ? T.faint : T.ink)),
                              Text(
                                [
                                  if (t.showsPatient) 'patient',
                                  if (t.showsEquipment) 'equipment',
                                  if (t.showsAttachment) 'attachment',
                                ].join(' · '),
                                style: TextStyle(fontSize: 10.5, color: T.muted),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Edit',
                          onPressed: () => edit(type: t),
                          icon: Icon(Icons.edit_outlined, size: 16, color: T.muted),
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                        ),
                        IconButton(
                          tooltip: t.hidden ? 'Show again' : 'Hide',
                          onPressed: () async {
                            await Dao.saveStationType(
                              id: t.id,
                              name: t.name,
                              fields: t.fields,
                              hidden: !t.hidden,
                            );
                            await reload();
                            setLocal(() {});
                          },
                          icon: Icon(t.hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                              size: 16, color: T.faint),
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => edit(), child: const Text('Add type')),
              FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
            ],
          );
        },
      ),
    );
  }

  String _typeName(int? id) {
    for (final t in types) {
      if (t.id == id) return t.name;
    }
    return '';
  }

  List<OsceRow> get _filtered => typeFilter == null
      ? rows
      : rows.where((r) => (r.station?.typeId ?? 0) == typeFilter).toList();

  Future<void> _open(OsceRow row) async {
    AppState.I.openQuestion(row.question.id);
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Center(child: CircularProgressIndicator()));
    }
    final list = _filtered;
    // Grouped by module, then by topic, in the order the semester lists them.
    final grouped = <String, List<OsceRow>>{};
    for (final r in list) {
      final key = '${r.moduleCode.isEmpty ? 'No module' : r.moduleCode} · ${r.moduleName}'
          '${r.topicName.isEmpty ? '' : ' — ${r.topicName}'}';
      grouped.putIfAbsent(key, () => []).add(r);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
          children: [
            Text('${list.length} station${list.length == 1 ? '' : 's'}',
                style: TextStyle(fontSize: 12, color: T.muted)),
            const SizedBox(width: 10),
            if (AppState.I.canEdit)
              ExcelActions(
                onTemplate: _template,
                onImport: _importExcel,
                onExport: rows.isEmpty ? null : _export,
              ),
            WordAction(onPressed: rows.isEmpty ? null : _exportWord),
            if (AppState.I.canEdit)
              IconButton(
                tooltip: 'Station types',
                onPressed: _manageTypes,
                icon: const Icon(Icons.tune, size: 18),
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              ),
            if (AppState.I.canEdit)
              TextButton.icon(
                onPressed: () => AppState.I.newQuestion(type: 'osce'),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Station'),
              ),
          ],
        ),
        ),
        if (types.where((t) => !t.hidden).isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              FilterChip(
                label: const Text('All types', style: TextStyle(fontSize: 11.5)),
                selected: typeFilter == null,
                onSelected: (_) => setState(() => typeFilter = null),
              ),
              for (final t in types)
                if (!t.hidden)
                  FilterChip(
                    label: Text(t.name, style: const TextStyle(fontSize: 11.5)),
                    selected: typeFilter == t.id,
                    onSelected: (_) => setState(() => typeFilter = typeFilter == t.id ? null : t.id),
                  ),
            ],
          ),
        const SizedBox(height: 8),
        if (list.isEmpty)
          Text('No OSCE stations yet. Add one, and its station sheet is ready to print.',
              style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.45))
        else
          for (final entry in grouped.entries) ...[
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 4),
              child: Text(entry.key,
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: T.faint, letterSpacing: 0.3)),
            ),
            for (final r in entry.value) _row(r),
          ],
      ],
    );
  }

  Widget _row(OsceRow r) {
    final type = _typeName(r.station?.typeId);
    final venue = r.station?.venue ?? '';
    final minutes = r.station?.minutes ?? 0;
    return InkWell(
      onTap: () => _open(r),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(6)),
              child: Text(r.number,
                  maxLines: 1,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: T.indigo)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    r.question.text.trim().isEmpty ? 'OSCE station ${r.number}' : r.question.text.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: T.ink),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [if (type.isNotEmpty) type, if (venue.isNotEmpty) venue, if (minutes > 0) '$minutes min']
                        .join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: T.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text('${r.marks == r.marks.roundToDouble() ? r.marks.toInt() : r.marks} m',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: T.inkSoft)),
            Icon(Icons.chevron_right, size: 16, color: T.faint),
          ],
        ),
      ),
    );
  }
}
