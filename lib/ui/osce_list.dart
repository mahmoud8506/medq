import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'widgets.dart';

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
        Row(
          children: [
            Text('${list.length} station${list.length == 1 ? '' : 's'}',
                style: TextStyle(fontSize: 12, color: T.muted)),
            const Spacer(),
            if (AppState.I.canEdit)
              TextButton.icon(
                onPressed: () => AppState.I.newQuestion(),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Station'),
              ),
          ],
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
