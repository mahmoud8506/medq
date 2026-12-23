import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../theme.dart';
import '../timetable_import.dart';
import '../xlsx.dart';
import 'save_file.dart';
import 'widgets.dart';

/// The semester's teaching schedule as a real timetable: a strip of the
/// semester's own weeks over a week grid with the days across the top and the
/// time down the left. The number of weeks is never fixed - it follows the
/// semester's start date and its last exam day, so a short semester shows a
/// short strip and a long one keeps going.
class TimetableSection extends StatefulWidget {
  const TimetableSection({
    super.key,
    required this.termId,
    required this.planId,
    required this.start,
    required this.sessions,
    required this.weekNames,
    required this.weekKinds,
    required this.examDays,
    required this.modules,
    required this.topicsByModule,
    required this.onAddSession,
    required this.onReload,
  });

  final int termId;
  final int planId;
  final DateTime start;
  final List<StudySession> sessions;
  final Map<int, String> weekNames;
  final Map<int, String> weekKinds;
  final List<ExamDay> examDays;
  final List<Module> modules;
  final Map<int, List<Topic>> topicsByModule;
  final Future<void> Function(DateTime weekStart) onAddSession;
  final Future<void> Function() onReload;

  @override
  State<TimetableSection> createState() => _TimetableSectionState();
}

/// Sunday first: the teaching week this app is used in runs Sunday to Thursday.
const _days = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _kinds = ['teaching', 'exam', 'holiday'];

class _TimetableSectionState extends State<TimetableSection> {
  int week = 1;
  final _strip = ScrollController();

  DateTime get _semesterStart {
    final d = widget.start;
    return DateTime(d.year, d.month, d.day);
  }

  int get _weeks {
    var weeks = 16;
    final last = widget.examDays
        .map((e) => e.day)
        .whereType<DateTime>()
        .fold<DateTime?>(null, (a, b) => a == null || b.isAfter(a) ? b : a);
    if (last != null) {
      final span = last.difference(_semesterStart).inDays;
      weeks = (span / 7).ceil() + 1;
    }
    return weeks.clamp(4, 40);
  }

  DateTime _weekStart(int w) => _semesterStart.add(Duration(days: (w - 1) * 7));

  String _d(DateTime d) => '${d.day} ${_months[d.month - 1]}';

  /// The state of a week: what was chosen by hand, or - for a week nobody has
  /// marked yet - exam when an exam day falls in it, teaching otherwise.
  String _kind(int w) {
    final chosen = widget.weekKinds[w];
    if (chosen != null && chosen.isNotEmpty) return chosen;
    final from = _weekStart(w);
    final to = from.add(const Duration(days: 6, hours: 23, minutes: 59));
    for (final e in widget.examDays) {
      final d = e.day;
      if (d != null && !d.isBefore(from) && !d.isAfter(to)) return 'exam';
    }
    return 'teaching';
  }

  Future<void> _setKind(int w, String kind) async {
    await Dao.setWeekKind(widget.termId, w, kind);
    await widget.onReload();
  }

  List<StudySession> get _inWeek {
    final from = _weekStart(week);
    final to = from.add(const Duration(days: 6, hours: 23, minutes: 59));
    final out = <StudySession>[];
    for (final s in widget.sessions) {
      final raw = s.date;
      if (raw == null) {
        out.add(s);
        continue;
      }
      final d = DateTime.tryParse(raw);
      if (d == null) {
        out.add(s);
        continue;
      }
      if (!d.isBefore(from) && !d.isAfter(to)) out.add(s);
    }
    out.sort((a, b) => _minutes(a.start).compareTo(_minutes(b.start)));
    return out;
  }

  static int _minutes(String hhmm) {
    final parts = hhmm.split(':');
    if (parts.length < 2) return 0;
    return (int.tryParse(parts[0]) ?? 0) * 60 + (int.tryParse(parts[1]) ?? 0);
  }

  DateTime _sessionDay(StudySession s) {
    final raw = s.date;
    final d = raw == null ? null : DateTime.tryParse(raw);
    if (d != null) return d;
    final from = _weekStart(week);
    return from.add(Duration(days: (s.weekday - DateTime.sunday) % 7));
  }

  String _moduleCode(StudySession s) {
    for (final m in widget.modules) {
      if (m.id == s.moduleId) return m.code;
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final start = _weekStart(week);
    final end = start.add(const Duration(days: 6));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _stripCard(),
        const SizedBox(height: 12),
        _tools(),
        const SizedBox(height: 12),
        AppCard(
          title: 'Week $week${(widget.weekNames[week] ?? '').isEmpty ? '' : ' · ${widget.weekNames[week]}'}',
          subtitle: '${_d(start)} - ${_d(end)} · ${_inWeek.length} session${_inWeek.length == 1 ? '' : 's'}',
          trailing: _kindChip(week),
          child: _grid(),
        ),
      ],
    );
  }

  // ------------------------------------------------------------------- strip

  Widget _stripCard() {
    final first = _semesterStart;
    final last = _weekStart(_weeks).add(const Duration(days: 6));
    return AppCard(
      title: 'Semester weeks',
      subtitle: '${_d(first)} ${first.year} - ${_d(last)} ${last.year}',
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: T.borderSoft, borderRadius: BorderRadius.circular(6)),
        child: Text('$_weeks weeks', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: T.muted)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 34,
            child: ListView.separated(
              controller: _strip,
              scrollDirection: Axis.horizontal,
              itemCount: _weeks,
              separatorBuilder: (_, __) => const SizedBox(width: 5),
              itemBuilder: (context, i) {
                final w = i + 1;
                final kind = _kind(w);
                final selected = w == week;
                final (bg, fg) = switch (kind) {
                  'exam' => (T.amberSoft, const Color(0xFFA9701F)),
                  'holiday' => (T.borderSoft, T.faint),
                  _ => (T.greenSoft, T.green),
                };
                return GestureDetector(
                  onTap: () => setState(() => week = w),
                  child: Container(
                    width: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected ? T.card : bg,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: selected ? T.indigo : Colors.transparent, width: 1.5),
                    ),
                    child: Text('$w',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: selected ? T.indigo : fg)),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              _legendDot(T.green, 'Teaching'),
              const SizedBox(width: 12),
              _legendDot(T.amber, 'Exam'),
              const SizedBox(width: 12),
              _legendDot(const Color(0xFFCFC3AE), 'Holiday'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legendDot(Color c, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 10.5, color: T.muted)),
      ]);

  Widget _kindChip(int w) {
    final kind = _kind(w);
    final (bg, fg, label) = switch (kind) {
      'exam' => (T.amberSoft, const Color(0xFFA9701F), 'Exam'),
      'holiday' => (T.borderSoft, T.muted, 'Holiday'),
      _ => (T.greenSoft, T.green, 'Teaching'),
    };
    return PopupMenuButton<String>(
      tooltip: 'Mark this week',
      onSelected: (v) => _setKind(w, v),
      itemBuilder: (_) => [
        for (final k in _kinds)
          PopupMenuItem(
            value: k,
            child: Text(k[0].toUpperCase() + k.substring(1), style: const TextStyle(fontSize: 13)),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(7)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: fg)),
          const SizedBox(width: 4),
          Icon(Icons.keyboard_arrow_down, size: 12, color: fg),
        ]),
      ),
    );
  }

  // ------------------------------------------------------------------- tools

  Widget _tools() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: _importExcel,
          icon: const Icon(Icons.upload_file, size: 15),
          label: const Text('Import Excel'),
        ),
        TextButton.icon(
          onPressed: _template,
          icon: const Icon(Icons.download_outlined, size: 15),
          label: const Text('Template'),
        ),
        OutlinedButton.icon(
          onPressed: _fillFromModule,
          icon: const Icon(Icons.auto_awesome, size: 15),
          label: const Text('Fill from module'),
        ),
        FilledButton.icon(
          onPressed: () => widget.onAddSession(_weekStart(week)),
          icon: const Icon(Icons.add, size: 15),
          label: const Text('Session'),
        ),
      ],
    );
  }

  // -------------------------------------------------------------------- grid

  Widget _grid() {
    final rows = _inWeek;
    final starts = rows.map((s) => _minutes(s.start)).where((m) => m > 0).toList();
    final ends = rows.map((s) => _minutes(s.end)).where((m) => m > 0).toList();
    var firstHour = starts.isEmpty ? 8 : (starts.reduce(math.min) ~/ 60);
    var lastHour = ends.isEmpty ? 13 : ((ends.reduce(math.max) + 59) ~/ 60);
    if (firstHour > 8) firstHour = 8;
    if (lastHour < 13) lastHour = 13;
    if (lastHour <= firstHour) lastHour = firstHour + 4;
    final hours = lastHour - firstHour;
    const gutter = 34.0;
    const rowHeight = 68.0;
    const headerHeight = 34.0;

    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 560;
      final available = c.maxWidth - gutter;
      final columnWidth = wide ? available / _days.length : 88.0;
      final total = gutter + columnWidth * _days.length;

      final grid = SizedBox(
        width: total,
        height: headerHeight + hours * rowHeight,
        child: Stack(
          children: [
            for (var i = 0; i < _days.length; i++)
              Positioned(
                left: gutter + i * columnWidth,
                top: 0,
                width: columnWidth,
                height: headerHeight,
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(border: Border(left: BorderSide(color: i == 0 ? Colors.transparent : T.borderSoft))),
                  child: Text(_days[i],
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: T.inkSoft)),
                ),
              ),
            for (var h = 0; h <= hours; h++) ...[
              Positioned(
                left: 0,
                right: 0,
                top: headerHeight + h * rowHeight,
                child: Container(height: 1, color: T.borderSoft),
              ),
              if (h < hours)
                Positioned(
                  left: 0,
                  top: headerHeight + h * rowHeight + 3,
                  width: gutter - 6,
                  child: Text('${(firstHour + h).toString().padLeft(2, '0')}:00',
                      textAlign: TextAlign.right,
                      style: TextStyle(fontSize: 9, color: T.faint)),
                ),
            ],
            for (var i = 0; i <= _days.length; i++)
              Positioned(
                left: gutter + i * columnWidth,
                top: 0,
                bottom: 0,
                child: Container(width: 1, color: T.borderSoft),
              ),
            for (final s in rows) _session(s, firstHour, gutter, columnWidth, rowHeight, headerHeight),
          ],
        ),
      );

      if (wide) return grid;
      return SingleChildScrollView(scrollDirection: Axis.horizontal, child: grid);
    });
  }

  Widget _session(StudySession s, int firstHour, double gutter, double columnWidth, double rowHeight, double headerHeight) {
    final day = _sessionDay(s);
    final index = (day.weekday - DateTime.sunday) % 7;
    if (index >= _days.length) return const SizedBox.shrink();
    final from = _minutes(s.start);
    final to = _minutes(s.end) > from ? _minutes(s.end) : from + 60;
    final top = headerHeight + (from - firstHour * 60) / 60 * rowHeight;
    final height = ((to - from) / 60 * rowHeight).clamp(38.0, 220.0);
    final code = _moduleCode(s);
    return Positioned(
      left: gutter + index * columnWidth + 2,
      top: top + 2,
      width: columnWidth - 4,
      height: height - 4,
      child: Material(
        color: T.card,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => _sessionSheet(s),
          child: Container(
            padding: const EdgeInsets.fromLTRB(6, 4, 4, 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border(
                left: BorderSide(color: T.indigo, width: 3),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (code.isNotEmpty)
                  Text(code, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: T.indigo)),
                Flexible(
                  child: Text(s.topic,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10, height: 1.25, fontWeight: FontWeight.w600, color: T.ink)),
                ),
                if ((s.place ?? '').isNotEmpty)
                  Text(s.place!, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 9, color: T.muted)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _sessionSheet(StudySession s) async {
    final remove = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: T.card,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
              child: Text('${s.start} - ${s.end} · ${s.topic}',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: T.ink)),
            ),
            if ((s.place ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(s.place!, style: TextStyle(fontSize: 12.5, color: T.muted)),
              ),
            ListTile(
              leading: Icon(Icons.delete_outline, size: 18, color: T.red),
              title: Text('Remove this session', style: TextStyle(fontSize: 13, color: T.ink)),
              onTap: () => Navigator.pop(ctx, true),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (remove == true) {
      await Dao.deleteStudySession(s.id);
      await widget.onReload();
    }
  }

  // ------------------------------------------------------- fill from module

  Future<void> _fillFromModule() async {
    if (widget.modules.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Add a module first.')));
      return;
    }
    var moduleId = widget.modules.first.id;
    final weeks = TextEditingController(text: '1-6');
    final perWeek = TextEditingController(text: '2');
    final fromTime = TextEditingController(text: '09:00');
    final toTime = TextEditingController(text: '10:00');
    final place = TextEditingController();
    final days = <int>[DateTime.sunday, DateTime.monday];

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          List<Topic> topics() => widget.topicsByModule[moduleId] ?? const [];
          final plan = _preview(moduleId, weeks.text, perWeek.text, days);
          return AlertDialog(
            title: const Text('Fill from a module', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<int>(
                      initialValue: moduleId,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Module'),
                      items: [
                        for (final m in widget.modules)
                          DropdownMenuItem(value: m.id, child: Text('${m.code} · ${m.name}')),
                      ],
                      onChanged: (v) => setLocal(() => moduleId = v ?? moduleId),
                    ),
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(
                        child: TextField(
                          controller: weeks,
                          decoration: const InputDecoration(labelText: 'Weeks', hintText: '1-6'),
                          onChanged: (_) => setLocal(() {}),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: perWeek,
                          decoration: const InputDecoration(labelText: 'Sessions a week'),
                          onChanged: (_) => setLocal(() {}),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(
                        child: TextField(
                          controller: fromTime,
                          decoration: const InputDecoration(labelText: 'From'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: toTime,
                          decoration: const InputDecoration(labelText: 'To'),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 10),
                    TextField(controller: place, decoration: const InputDecoration(labelText: 'Room (optional)')),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      children: [
                        for (final d in _days)
                          FilterChip(
                            label: Text(d, style: const TextStyle(fontSize: 12)),
                            selected: days.contains(_weekdayOf(d)),
                            onSelected: (on) => setLocal(() {
                              final wd = _weekdayOf(d);
                              if (on) {
                                days.add(wd);
                              } else if (days.length > 1) {
                                days.remove(wd);
                              }
                            }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: const Color(0xFFF7F2E7), borderRadius: BorderRadius.circular(10)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${plan.length} sessions · ${topics().length} topics',
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: T.muted)),
                          const SizedBox(height: 6),
                          for (final p in plan.take(3))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Text('${_days[p.day]} ${p.week} · ${p.topic}',
                                  style: TextStyle(fontSize: 11.5, color: T.ink)),
                            ),
                          if (plan.length > 3)
                            Text('+ ${plan.length - 3} more', style: TextStyle(fontSize: 10.5, color: T.muted)),
                          const SizedBox(height: 4),
                          Text('Nothing is saved until you press Fill.',
                              style: TextStyle(fontSize: 10, color: T.muted)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              FilledButton(
                onPressed: plan.isEmpty ? null : () => Navigator.pop(ctx, true),
                child: Text('Fill ${plan.length} sessions'),
              ),
            ],
          );
        },
      ),
    );
    if (ok != true) return;

    final plan = _preview(moduleId, weeks.text, perWeek.text, days);
    for (final p in plan) {
      await Dao.saveStudySession(StudySession(
        id: 0,
        planId: widget.planId,
        weekday: p.weekday,
        start: fromTime.text.trim(),
        end: toTime.text.trim(),
        topic: p.topic,
        place: place.text.trim().isEmpty ? null : place.text.trim(),
        moduleId: moduleId,
        date: p.date,
        remindMinutes: 0,
      ));
    }
    await widget.onReload();
  }

  // --------------------------------------------------------- import excel

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  /// Reads the faculty sheet and shows what will be saved before anything is.
  /// Day and time are the only columns it insists on; week, date, module,
  /// topic and room are used when the sheet has them.
  Future<void> _importExcel() async {
    final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['xlsx']);
    final file = picked.firstOrNull;
    if (file == null) return;
    Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (_) {
      _snack('Could not read that file. Save it as .xlsx and try again.');
      return;
    }
    List<List<String>> grid;
    try {
      grid = readXlsx(bytes);
    } catch (_) {
      _snack('That file could not be read as an Excel workbook.');
      return;
    }
    final parsed = parseTimetableSheet(
      grid,
      [for (final m in widget.modules) ModuleRef(m.id, m.code, m.name)],
      weekStart: _weekStart,
      weeks: _weeks,
    );
    if (parsed.rows.isEmpty) {
      _snack(parsed.problems.isEmpty ? 'No rows with a day and a time were found in that sheet.' : parsed.problems.first);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import from Excel', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('${parsed.rows.length} sessions ready from the sheet',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: T.ink)),
                const SizedBox(height: 8),
                for (final r in parsed.rows.take(8))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        SizedBox(
                            width: 30,
                            child: Text(_days[r.day],
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: T.muted))),
                        SizedBox(
                            width: 92,
                            child: Text('${r.start}-${r.end}',
                                style: TextStyle(fontSize: 11, color: T.muted))),
                        Expanded(
                          child: Text(
                            '${r.moduleLabel.isEmpty ? '' : '${r.moduleLabel} · '}${r.topic}'
                            '${r.place.isEmpty ? '' : ' · ${r.place}'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 11.5, color: T.ink),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (parsed.rows.length > 8)
                  Text('+ ${parsed.rows.length - 8} more', style: TextStyle(fontSize: 10.5, color: T.muted)),
                if (parsed.problems.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(color: T.amberSoft, borderRadius: BorderRadius.circular(9)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final p in parsed.problems.take(4))
                          Text(p, style: TextStyle(fontSize: 11, color: const Color(0xFFA9701F))),
                        if (parsed.problems.length > 4)
                          Text('+ ${parsed.problems.length - 4} more rows skipped',
                              style: TextStyle(fontSize: 10.5, color: T.muted)),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Text('Nothing is saved until you press Import.',
                    style: TextStyle(fontSize: 10.5, color: T.muted)),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Import ${parsed.rows.length} sessions')),
        ],
      ),
    );
    if (ok != true) return;
    for (final r in parsed.rows) {
      await Dao.saveStudySession(StudySession(
        id: 0,
        planId: widget.planId,
        weekday: r.weekday,
        start: r.start,
        end: r.end,
        topic: r.topic,
        place: r.place.isEmpty ? null : r.place,
        moduleId: r.moduleId,
        date: r.date,
        remindMinutes: 0,
      ));
    }
    await widget.onReload();
    _snack('Imported ${parsed.rows.length} sessions into the timetable.');
  }

  /// The sheet the faculty fills in, with three rows showing the shape.
  Future<void> _template() async {
    final grid = <List<Object?>>[
      ['Week', 'Day', 'From', 'To', 'Module', 'Topic', 'Room'],
      [1, 'Sun', '09:00', '10:00', widget.modules.isEmpty ? 'ANC' : widget.modules.first.code, 'Booking visit', 'Hall B'],
      [1, 'Mon', '10:00', '11:00', widget.modules.isEmpty ? 'ANC' : widget.modules.first.code, 'Hypertensive disorders', 'Hall A'],
      [2, 'Tue', '09:00', '10:00', widget.modules.isEmpty ? 'ANC' : widget.modules.first.code, 'Diabetes in pregnancy', 'Lab 1'],
    ];
    final bytes = buildXlsx([XlsxSheet('Timetable', grid)]);
    final saved = await saveBytes('MedQ timetable template.xlsx', bytes);
    _snack('Template saved to $saved');
  }

  static int _weekdayOf(String day) {
    final i = _days.indexOf(day);
    return i == 0 ? DateTime.sunday : i;
  }

  /// Spreads the module's topics over the chosen weeks and days, in order, so
  /// the preview and the saved sessions always agree.
  List<_PlanRow> _preview(int moduleId, String weeksText, String perWeekText, List<int> days) {
    final topics = widget.topicsByModule[moduleId] ?? const <Topic>[];
    if (topics.isEmpty) return const [];
    final per = int.tryParse(perWeekText.trim()) ?? 1;
    final range = weeksText.split(RegExp(r'[-–]'));
    final a = int.tryParse(range.first.trim()) ?? 1;
    final b = range.length > 1 ? (int.tryParse(range[1].trim()) ?? a) : a;
    final out = <_PlanRow>[];
    var t = 0;
    for (var w = math.max(1, a); w <= math.min(b, _weeks); w++) {
      final from = _weekStart(w);
      for (var i = 0; i < math.min(per, days.length); i++) {
        if (t >= topics.length) return out;
        final day = days[i];
        final date = from.add(Duration(days: (day - DateTime.sunday) % 7));
        out.add(_PlanRow(
          week: w,
          day: (day - DateTime.sunday) % 7,
          weekday: day,
          date: '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
          topic: topics[t].name,
        ));
        t++;
      }
    }
    return out;
  }
}

class _PlanRow {
  final int week;
  final int day;
  final int weekday;
  final String date;
  final String topic;
  const _PlanRow({required this.week, required this.day, required this.weekday, required this.date, required this.topic});
}
