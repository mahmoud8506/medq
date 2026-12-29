import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../timetable_import.dart';
import '../xlsx.dart';
import 'save_file.dart';
import 'widgets.dart';
import 'system.dart';
import 'medq_dialog.dart';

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
    this.plannedWeeks,
    required this.examDays,
    required this.modules,
    required this.groups,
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

  /// The length of the plan, when he has set one. The plan and the timetable
  /// are the same weeks, so a week added to one appears in the other.
  final int? plannedWeeks;
  final List<ExamDay> examDays;
  final List<Module> modules;
  final List<ClassGroup> groups;
  final Map<int, List<Topic>> topicsByModule;
  final Future<void> Function(DateTime day, String start) onAddSession;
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
  int? _day;

  DateTime get _semesterStart {
    final d = widget.start;
    final day = DateTime(d.year, d.month, d.day);
    // The grid's columns run Sunday to Thursday, so week one starts on the
    // Sunday on or before the semester's first day: a column always shows the
    // date the session in it really falls on.
    return day.subtract(Duration(days: (day.weekday - DateTime.sunday) % 7));
  }

  int get _weeks {
    try {
      return _weeksFor();
    } catch (_) {
      return 16;
    }
  }

  int _weeksFor() {
    final planned = widget.plannedWeeks;
    if (planned != null && planned > 0) return planned.clamp(4, 60);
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
          // The weeks wrap instead of running off the card: every week of the
          // term stays whole, and a long term simply takes more rows.
          Wrap(
            spacing: 5,
            runSpacing: 5,
            children: [
              for (var w = 1; w <= _weeks; w++) _weekChip(w),
            ],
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
          const SizedBox(height: 10),
          // The week he picked, what it is and what it is called, with the one
          // button that changes all of it in place.
          Row(
            children: [
              Expanded(
                child: Text(
                  'Week $week · ${_kindLabel(_kind(week))}'
                  '${(widget.weekNames[week] ?? '').isEmpty ? '' : ' · ${widget.weekNames[week]}'}',
                  style: TextStyle(fontSize: 11.5, color: T.muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 6),
              OutlinedButton.icon(
                onPressed: () => _editWeek(week),
                icon: const Icon(Icons.edit_outlined, size: 14),
                label: const Text('Edit week', style: TextStyle(fontSize: 11.5)),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              TextButton.icon(
                onPressed: AppState.I.canEdit ? _addWeek : null,
                icon: const Icon(Icons.add, size: 15),
                label: const Text('Add a week', style: TextStyle(fontSize: 11.5)),
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              ),
              const SizedBox(width: 4),
              TextButton.icon(
                onPressed: AppState.I.canEdit && _weeks > 1 ? _removeWeek : null,
                icon: const Icon(Icons.remove, size: 15),
                label: const Text('Remove the last week', style: TextStyle(fontSize: 11.5)),
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// One week on the strip: its number, its state by colour, and a ring when
  /// it is the week on screen. Tapping it brings that week up underneath.
  Widget _weekChip(int w) {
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
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? T.card : bg,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
              color: selected ? T.indigo : Colors.transparent, width: 1.5),
        ),
        child: Text('$w',
            style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: selected ? T.indigo : fg)),
      ),
    );
  }

  String _kindLabel(String kind) => switch (kind) {
        'exam' => 'Exam week',
        'holiday' => 'Holiday',
        _ => 'Teaching',
      };

  /// The week's own page: its name and its type, saved together, so the plan,
  /// the strip and the grid all read the same week.
  Future<void> _editWeek(int w) async {
    final nameC = TextEditingController(text: widget.weekNames[w] ?? '');
    var kind = _kind(w);
    if (!_kinds.contains(kind)) kind = 'teaching';
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Week $w', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: nameC,
                autofocus: true,
                decoration: const InputDecoration(
                    labelText: 'Week name', hintText: 'e.g. Hypertension week'),
              ),
              const SizedBox(height: 14),
              Text('What the week is',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: T.muted)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                children: [
                  for (final k in _kinds)
                    ChoiceChip(
                      label: Text(_kindLabel(k), style: const TextStyle(fontSize: 11.5)),
                      selected: kind == k,
                      onSelected: (_) => setLocal(() => kind = k),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (saved != true) return;
    await Dao.setWeekName(widget.termId, w, nameC.text);
    await Dao.setWeekKind(widget.termId, w, kind);
    await widget.onReload();
  }

  Future<void> _addWeek() async {
    await Dao.setPlanWeekCount(widget.termId, _weeks + 1);
    AppState.I.refresh();
    await widget.onReload();
  }

  /// Removing the last week is refused while a module still runs in it, so the
  /// timetable never drops a week the plan still uses.
  Future<void> _removeWeek() async {
    if (_weeks <= 1) return;
    final busy = [
      for (final m in widget.modules)
        if ((m.weekEnd ?? m.weekStart ?? 0) >= _weeks) m
    ];
    if (busy.isNotEmpty && mounted) {
      final names = busy.take(3).map((m) => m.name).join(', ');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'Week $_weeks still holds ${busy.length == 1 ? 'a module' : 'modules'}: $names. Move ${busy.length == 1 ? 'it' : 'them'} first.')));
      return;
    }
    await Dao.setPlanWeekCount(widget.termId, _weeks - 1);
    AppState.I.refresh();
    if (week > _weeks - 1) setState(() => week = _weeks - 1);
    await widget.onReload();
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
    return Row(
      children: [
        FilledButton.icon(
          onPressed: () => widget.onAddSession(_weekStart(week), '09:00'),
          icon: const Icon(Icons.add, size: 16),
          label: const Text('Session'),
        ),
        const SizedBox(width: 8),
        PopupMenuButton<String>(
          tooltip: 'More',
          onSelected: (v) {
            if (v == 'import') _importExcel();
            if (v == 'template') _template();
            if (v == 'fill') _fillFromModule();
            if (v == 'groups') _manageGroups();
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'fill', child: Text('Fill from module')),
            PopupMenuItem(value: 'groups', child: Text('Groups')),
            PopupMenuItem(value: 'import', child: Text('Import Excel')),
            PopupMenuItem(value: 'template', child: Text('Download template')),
          ],
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              border: Border.all(color: T.border),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.more_horiz, size: 18, color: T.muted),
              const SizedBox(width: 4),
              Text('More', style: TextStyle(fontSize: 12.5, color: T.muted)),
            ]),
          ),
        ),
      ],
    );
  }

  // -------------------------------------------------------------------- grid

  /// Sessions that share a time slot are laid side by side inside their day
  /// column, so two groups in two rooms at the same hour both show.
  List<_Slot> _layoutFor(List<StudySession> day) {
    final sorted = [...day]..sort((a, b) {
        final c = _minutes(a.start).compareTo(_minutes(b.start));
        return c != 0 ? c : _minutes(a.end).compareTo(_minutes(b.end));
      });
    final out = <_Slot>[];
    var i = 0;
    while (i < sorted.length) {
      final cluster = <StudySession>[];
      var clusterEnd = _minutes(sorted[i].end) > _minutes(sorted[i].start) ? _minutes(sorted[i].end) : _minutes(sorted[i].start) + 60;
      var j = i;
      while (j < sorted.length && _minutes(sorted[j].start) < clusterEnd) {
        cluster.add(sorted[j]);
        final end = _minutes(sorted[j].end) > _minutes(sorted[j].start) ? _minutes(sorted[j].end) : _minutes(sorted[j].start) + 60;
        if (end > clusterEnd) clusterEnd = end;
        j++;
      }
      final columnEnds = <int>[];
      final placed = <_Slot>[];
      for (final s in cluster) {
        final start = _minutes(s.start);
        var col = 0;
        while (col < columnEnds.length && columnEnds[col] > start) {
          col++;
        }
        if (col == columnEnds.length) columnEnds.add(0);
        columnEnds[col] = _minutes(s.end) > start ? _minutes(s.end) : start + 60;
        placed.add(_Slot(s, col));
      }
      final cols = columnEnds.length;
      for (final p in placed) {
        out.add(_Slot(p.session, p.column, cols));
      }
      i = j;
    }
    return out;
  }

  Widget _grid() {
    final rows = _inWeek;
    final starts = rows.map((s) => _minutes(s.start)).where((m) => m > 0).toList();
    final ends = rows.map((s) => _minutes(s.end)).where((m) => m > 0).toList();
    var firstHour = starts.isEmpty ? 8 : (starts.reduce(math.min) ~/ 60);
    var lastHour = ends.isEmpty ? 13 : ((ends.reduce(math.max) + 59) ~/ 60);
    if (firstHour > 8) firstHour = 8;
    if (lastHour < 13) lastHour = 13;
    if (lastHour <= firstHour) lastHour = firstHour + 4;
    firstHour = firstHour.clamp(0, 23);
    lastHour = lastHour.clamp(firstHour + 1, 24);
    final hours = lastHour - firstHour;
    const gutter = 34.0;
    const rowHeight = 72.0;
    const headerHeight = 34.0;

    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 560;
      final available = c.maxWidth - gutter;
      // Wider columns so a card holds a module code and a two line topic
      // instead of squeezing the text into a sliver.
      final columnWidth = wide ? available / _days.length : math.max(118.0, available / 3);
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
                  child: Text(_days[i], style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: T.inkSoft)),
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
                      textAlign: TextAlign.right, style: TextStyle(fontSize: 9, color: T.faint)),
                ),
            ],
            for (var i = 0; i <= _days.length; i++)
              Positioned(
                left: gutter + i * columnWidth,
                top: 0,
                bottom: 0,
                child: Container(width: 1, color: T.borderSoft),
              ),
            // An empty slot is a way in: tapping it opens a session already set
            // to that day and hour. Sessions sit above this layer.
            Positioned(
              left: gutter,
              top: headerHeight,
              width: columnWidth * _days.length,
              height: hours * rowHeight,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) {
                  final dayIndex = (d.localPosition.dx / columnWidth).floor().clamp(0, _days.length - 1);
                  final hourIndex = (d.localPosition.dy / rowHeight).floor().clamp(0, hours - 1);
                  final hour = (firstHour + hourIndex).clamp(0, 23);
                  final day = _weekStart(week).add(Duration(days: dayIndex));
                  widget.onAddSession(day, '${hour.toString().padLeft(2, '0')}:00');
                },
                child: const SizedBox.expand(),
              ),
            ),
            for (var d = 0; d < _days.length; d++)
              for (final slot in _layoutFor(rows.where((s) => ((_sessionDay(s).weekday - DateTime.sunday) % 7) == d).toList()))
                _session(slot, firstHour, gutter, columnWidth, rowHeight, headerHeight),
          ],
        ),
      );

      if (wide) return grid;
      // A phone never scrolls the week sideways: one day at a time, chosen from
      // a strip that shows the whole teaching week at once.
      return _phoneWeek(rows);
    });
  }

  // ------------------------------------------------------------- phone week

  Widget _phoneWeek(List<StudySession> rows) {
    final from = _weekStart(week);
    final today = DateTime.now();
    final todayInWeek = !today.isBefore(from) && !today.isAfter(from.add(const Duration(days: 6)));
    final todayIndex = todayInWeek ? (today.weekday - DateTime.sunday) % 7 : -1;
    final selected = _day ?? (todayIndex >= 0 && todayIndex < _days.length ? todayIndex : 0);

    List<StudySession> forDay(int i) {
      final list = rows.where((s) => ((_sessionDay(s).weekday - DateTime.sunday) % 7) == i).toList()
        ..sort((a, b) => _minutes(a.start).compareTo(_minutes(b.start)));
      return list;
    }

    final daySessions = forDay(selected);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (var i = 0; i < _days.length; i++)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: i == _days.length - 1 ? 0 : 6),
                  child: _dayCell(i, from.add(Duration(days: i)), i == selected, forDay(i).length, i == todayIndex),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (daySessions.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              rows.isEmpty
                  ? 'Nothing planned this week.'
                  : 'No sessions on ${_days[selected]} ${from.add(Duration(days: selected)).day}. Use Session to add one.',
              style: TextStyle(fontSize: 12.5, color: T.muted),
            ),
          )
        else
          for (final s in daySessions)
            Padding(padding: const EdgeInsets.only(bottom: 8), child: _daySessionCard(s)),
      ],
    );
  }

  Widget _dayCell(int index, DateTime date, bool selected, int count, bool isToday) {
    return InkWell(
      onTap: () => setState(() => _day = index),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          color: selected ? T.indigo : T.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? T.indigo : T.border, width: selected ? 1.5 : 1),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              _days[index],
              style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: selected ? Colors.white70 : T.muted),
            ),
            const SizedBox(height: 2),
            Text(
              '${date.day}',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: selected ? Colors.white : T.ink),
            ),
            const SizedBox(height: 3),
            Container(
              width: 4,
              height: 4,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: count == 0
                    ? Colors.transparent
                    : (selected ? Colors.white : (isToday ? T.indigo : T.faint)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _daySessionCard(StudySession s) {
    final code = _moduleCode(s);
    final group = _groupName(s);
    final place = (s.place ?? '').trim();
    final university = (s.university ?? '').trim();
    final hasTopic = s.topic.trim().isNotEmpty;
    final meta = [
      if (code.isNotEmpty) code,
      if (place.isNotEmpty) place,
      if (university.isNotEmpty) university,
      if (group.isNotEmpty) group,
    ].join(' · ');
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(
        color: T.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: T.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(s.start, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: T.indigo)),
              Text(s.end, style: TextStyle(fontSize: 11, color: T.muted)),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(hasTopic ? s.topic : 'No topic yet',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: hasTopic ? FontWeight.w600 : FontWeight.w400,
                        color: hasTopic ? T.ink : T.faint)),
                if (meta.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(meta, style: TextStyle(fontSize: 11.5, color: T.muted)),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          CardAction(Icons.edit_outlined, tooltip: 'Edit session', onTap: () => _sessionSheet(s)),
        ],
      ),
    );
  }

  Widget _session(_Slot slot, int firstHour, double gutter, double columnWidth, double rowHeight, double headerHeight) {
    final s = slot.session;
    final day = _sessionDay(s);
    final index = (day.weekday - DateTime.sunday) % 7;
    if (index >= _days.length) return const SizedBox.shrink();
    final from = _minutes(s.start);
    final to = _minutes(s.end) > from ? _minutes(s.end) : from + 60;
    // A session whose time sits outside the visible hours is pinned to the
    // edge of the grid instead of being drawn off it.
    final top = (headerHeight + (from - firstHour * 60) / 60 * rowHeight).clamp(headerHeight, headerHeight + 22 * rowHeight);
    final height = ((to - from) / 60 * rowHeight).clamp(46.0, 240.0);
    final code = _moduleCode(s);
    final group = _groupName(s);
    final cardWidth = (columnWidth - 3) / slot.columns;
    final room = (s.place ?? '').trim();
    final compact = height < 58;
    return Positioned(
      left: gutter + index * columnWidth + 1 + slot.column * cardWidth,
      top: top + 1,
      width: cardWidth - 1,
      height: height - 2,
      child: Material(
        color: T.card,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => _sessionSheet(s),
          child: Container(
            padding: const EdgeInsets.fromLTRB(5, 3, 3, 3),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border(left: BorderSide(color: T.indigo, width: 3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!compact && code.isNotEmpty)
                  Text(code,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: T.indigo)),
                Flexible(
                  child: Text(
                    s.topic,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10, height: 1.2, fontWeight: FontWeight.w600, color: T.ink),
                  ),
                ),
                if (!compact && (room.isNotEmpty || group.isNotEmpty))
                  Text(
                    [if (group.isNotEmpty) group, if (room.isNotEmpty) room].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 9, color: T.muted),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _groupName(StudySession s) {
    if (s.groupId == null) return '';
    for (final g in widget.groups) {
      if (g.id == s.groupId) return g.name;
    }
    return '';
  }

  Future<void> _sessionSheet(StudySession s) async {
    final group = _groupName(s);
    final action = await showModalBottomSheet<String>(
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
            if ((s.place ?? '').isNotEmpty || group.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text([if (group.isNotEmpty) group, if ((s.place ?? '').isNotEmpty) s.place!].join(' · '),
                    style: TextStyle(fontSize: 12.5, color: T.muted)),
              ),
            // A slot can hold more than one group, so a taken slot is never a
            // dead end: add another session at the same day and hour.
            ListTile(
              leading: Icon(Icons.add_circle_outline, size: 18, color: T.indigo),
              title: Text('Add another session at this time', style: TextStyle(fontSize: 13, color: T.ink)),
              onTap: () => Navigator.pop(ctx, 'add'),
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, size: 18, color: T.red),
              title: Text('Remove this session', style: TextStyle(fontSize: 13, color: T.ink)),
              onTap: () => Navigator.pop(ctx, 'remove'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'add') {
      await widget.onAddSession(_sessionDay(s), s.start);
    } else if (action == 'remove') {
      await Dao.deleteStudySession(s.id);
      await widget.onReload();
    }
  }

  // ------------------------------------------------------- fill from module

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  // --------------------------------------------------------- import excel

  /// Reads the faculty sheet and shows what will be saved before anything is.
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
    final TimetableParse parsed;
    try {
      parsed = parseTimetableSheet(
        grid,
        [for (final m in widget.modules) ModuleRef(m.id, m.code, m.name)],
        weekStart: _weekStart,
        weeks: _weeks,
      );
    } catch (_) {
      _snack('The sheet could not be read. Check that it has a Day and a Time column.');
      return;
    }
    if (parsed.rows.isEmpty) {
      _snack(parsed.problems.isEmpty ? 'No rows with a day and a time were found in that sheet.' : parsed.problems.first);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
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
                            child: Text('${r.start}-${r.end}', style: TextStyle(fontSize: 11, color: T.muted))),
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
                Text('Nothing is saved until you press Import.', style: TextStyle(fontSize: 10.5, color: T.muted)),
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

  /// The semester's teaching groups: add, rename, set the student count, or
  /// remove one. Sessions keep their place when a group goes.
  Future<void> _manageGroups() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final list = widget.groups;
          Future<void> edit([ClassGroup? g]) async {
            final name = TextEditingController(text: g?.name ?? '');
            final count = TextEditingController(text: (g?.studentCount ?? 0) == 0 ? '' : '${g!.studentCount}');
            final ok = await showDialog<bool>(
              context: ctx,
              builder: (c2) => MedqAlertDialog(
                title: Text(g == null ? 'New group' : 'Edit group',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextField(controller: name, decoration: const InputDecoration(labelText: 'Name', hintText: 'Group A')),
                  const SizedBox(height: 10),
                  TextField(
                      controller: count,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Students (optional)')),
                ]),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c2, false), child: const Text('Cancel')),
                  FilledButton(onPressed: () => Navigator.pop(c2, true), child: const Text('Save')),
                ],
              ),
            );
            if (ok != true || name.text.trim().isEmpty) return;
            await Dao.saveClassGroup(
              id: g?.id,
              termId: widget.termId,
              name: name.text.trim(),
              studentCount: int.tryParse(count.text.trim()) ?? 0,
            );
            await widget.onReload();
            setLocal(() {});
          }

          return MedqAlertDialog(
            title: const Text('Groups', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            content: SizedBox(
              width: 380,
              child: list.isEmpty
                  ? Text('No groups yet. Add Group A and Group B, then a session or a whole module can be given to them.',
                      style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.45))
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final g in list)
                          Row(
                            children: [
                              Expanded(child: Text(g.name, style: TextStyle(fontSize: 13, color: T.ink))),
                              if (g.studentCount > 0)
                                Text('${g.studentCount}', style: TextStyle(fontSize: 11, color: T.muted)),
                              IconButton(
                                onPressed: () => edit(g),
                                icon: Icon(Icons.edit_outlined, size: 16, color: T.muted),
                                visualDensity: VisualDensity.compact,
                              ),
                              IconButton(
                                onPressed: () async {
                                  await Dao.deleteClassGroup(g.id);
                                  await widget.onReload();
                                  setLocal(() {});
                                },
                                icon: Icon(Icons.delete_outline, size: 16, color: T.faint),
                                visualDensity: VisualDensity.compact,
                              ),
                            ],
                          ),
                      ],
                    ),
            ),
            actions: [
              TextButton(onPressed: () => edit(), child: const Text('Add group')),
              FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
            ],
          );
        },
      ),
    );
  }

  Future<void> _fillFromModule() async {
    if (widget.modules.isEmpty) {
      _snack('Add a module first.');
      return;
    }
    var moduleId = widget.modules.first.id;
    final weeks = TextEditingController(text: '1-6');
    final perWeek = TextEditingController(text: '2');
    final fromTime = TextEditingController(text: '09:00');
    final toTime = TextEditingController(text: '10:00');
    final rooms = <int, TextEditingController>{};
    final singleRoom = TextEditingController();
    final pickedGroups = <int>{};
    final days = <int>[DateTime.sunday, DateTime.monday];

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          List<Topic> topics() => widget.topicsByModule[moduleId] ?? const [];
          final plan = _preview(moduleId, weeks.text, perWeek.text, days);
          final groups = widget.groups;
          final chosen = groups.isEmpty ? 1 : math.max(1, pickedGroups.length);
          return MedqAlertDialog(
            title: const Text('Fill from a module', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            content: SizedBox(
              width: 460,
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
                        child: TextField(controller: fromTime, decoration: const InputDecoration(labelText: 'From')),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(controller: toTime, decoration: const InputDecoration(labelText: 'To')),
                      ),
                    ]),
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
                    if (groups.isEmpty)
                      TextField(
                          controller: singleRoom, decoration: const InputDecoration(labelText: 'Room (optional)'))
                    else ...[
                      Text('Groups and their rooms', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: T.muted)),
                      const SizedBox(height: 4),
                      for (final g in groups)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              Checkbox(
                                value: pickedGroups.contains(g.id),
                                onChanged: (on) => setLocal(() {
                                  if (on == true) {
                                    pickedGroups.add(g.id);
                                  } else {
                                    pickedGroups.remove(g.id);
                                  }
                                }),
                              ),
                              SizedBox(
                                  width: 76,
                                  child: Text(g.name, style: TextStyle(fontSize: 12.5, color: T.ink))),
                              Expanded(
                                child: TextField(
                                  controller: rooms.putIfAbsent(g.id, () => TextEditingController()),
                                  decoration: InputDecoration(
                                      labelText: 'Room',
                                      isDense: true,
                                      hintText: g.name == 'Group A' ? 'Hall 1' : 'Hall 2'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      Text('One session per chosen group, all at the same time.',
                          style: TextStyle(fontSize: 10.5, color: T.muted)),
                    ],
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(color: const Color(0xFFF7F2E7), borderRadius: BorderRadius.circular(10)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${plan.length * chosen} sessions · ${plan.length} slots × $chosen groups',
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
                child: Text('Fill ${plan.length * chosen} sessions'),
              ),
            ],
          );
        },
      ),
    );
    if (ok != true) return;

    final plan = _preview(moduleId, weeks.text, perWeek.text, days);
    final groups = widget.groups;
    final chosen = groups.where((g) => pickedGroups.contains(g.id)).toList();
    final targets = chosen.isEmpty
        ? [null]
        : chosen.map((g) => g).toList();
    for (final p in plan) {
      for (final g in targets) {
        await Dao.saveStudySession(StudySession(
          id: 0,
          planId: widget.planId,
          weekday: p.weekday,
          start: fromTime.text.trim(),
          end: toTime.text.trim(),
          topic: p.topic,
          place: g == null
              ? (singleRoom.text.trim().isEmpty ? null : singleRoom.text.trim())
              : (rooms[g.id]?.text.trim().isEmpty ?? true ? null : rooms[g.id]!.text.trim()),
          moduleId: moduleId,
          groupId: g?.id,
          date: p.date,
          remindMinutes: 0,
        ));
      }
    }
    await widget.onReload();
    _snack('Added ${plan.length * targets.length} sessions.');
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

/// A session placed in the grid: which column of its time slot it takes, and
/// how many columns that slot is split into.
class _Slot {
  final StudySession session;
  final int column;
  final int columns;
  const _Slot(this.session, this.column, [this.columns = 1]);
}
