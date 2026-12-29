import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';
import 'medq_dialog.dart';

/// The slot a session takes on the schedule: the day, the times, the topic it
/// covers, where it is and which university.
///
/// The lecturer and the reminder are attached on the Teaching schedule page,
/// where the lesson itself lives.
class SessionDialog extends StatefulWidget {
  final int planId;
  final StudySession? existing;
  final List<ClassGroup> groups;
  final List<Topic> topics;
  final Map<int, String> moduleCodes;
  final DateTime? day;
  final String? initialStart;

  const SessionDialog({
    super.key,
    required this.planId,
    this.existing,
    this.groups = const [],
    this.topics = const [],
    this.moduleCodes = const {},
    this.day,
    this.initialStart,
  });

  static Future<StudySession?> show(
    BuildContext context, {
    required int planId,
    StudySession? existing,
    List<ClassGroup> groups = const [],
    List<Topic> topics = const [],
    Map<int, String> moduleCodes = const {},
    DateTime? day,
    String? initialStart,
  }) {
    return showDialog<StudySession>(
      context: context,
      builder: (_) => SessionDialog(
        planId: planId,
        existing: existing,
        groups: groups,
        topics: topics,
        moduleCodes: moduleCodes,
        day: day,
        initialStart: initialStart,
      ),
    );
  }

  @override
  State<SessionDialog> createState() => _SessionDialogState();
}

class _SessionDialogState extends State<SessionDialog> {
  static const _dayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  late DateTime date = DateTime.tryParse(widget.existing?.date ?? '') ?? widget.day ?? DateTime.now();
  late final _start = TextEditingController(text: widget.existing?.start ?? widget.initialStart ?? '10:00');
  late final _end = TextEditingController(text: widget.existing?.end ?? _plusHour(widget.initialStart ?? '10:00'));
  late final _place = TextEditingController(text: widget.existing?.place ?? '');
  late final _university = TextEditingController(text: widget.existing?.university ?? '');
  int? groupId;
  int? topicId;

  @override
  void initState() {
    super.initState();
    groupId = widget.existing?.groupId;
    topicId = widget.existing?.topicId;
  }

  @override
  void dispose() {
    for (final c in [_start, _end, _place, _university]) {
      c.dispose();
    }
    super.dispose();
  }

  static String _plusHour(String hhmm) {
    final parts = hhmm.split(':');
    final h = (int.tryParse(parts.first) ?? 10) + 1;
    final m = parts.length > 1 ? parts[1] : '00';
    return '${h.toString().padLeft(2, '0')}:$m';
  }

  static String? _bad(String v) =>
      RegExp(r'^([01]?\d|2[0-3]):[0-5]\d$').hasMatch(v.trim()) ? null : 'Use HH:MM, e.g. 18:00';

  String get _iso => '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  String _topicLabel(Topic t) {
    final code = widget.moduleCodes[t.moduleId] ?? '';
    return code.isEmpty ? t.name : '$code · ${t.name}';
  }

  void _save() {
    if (_bad(_start.text) != null || _bad(_end.text) != null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Times look wrong. Use HH:MM, e.g. 18:00.')));
      return;
    }
    final old = widget.existing;
    final chosen = widget.topics.where((t) => t.id == topicId).firstOrNull;
    Navigator.pop(
      context,
      StudySession(
        id: old?.id ?? 0,
        planId: old?.planId ?? widget.planId,
        weekday: date.weekday,
        start: _start.text.trim(),
        end: _end.text.trim(),
        topic: chosen?.name ?? (topicId == null ? '' : (old?.topic ?? '')),
        place: _place.text.trim().isEmpty ? null : _place.text.trim(),
        university: _university.text.trim().isEmpty ? null : _university.text.trim(),
        moduleId: chosen?.moduleId ?? (topicId == null ? null : old?.moduleId),
        done: old?.done ?? false,
        date: _iso,
        remindMinutes: old?.remindMinutes ?? 0,
        groupId: groupId,
        topicId: topicId,
        lecturer: old?.lecturer,
      ),
    );
  }

  /// The week's days as a chip strip, the way every other dialog in the app
  /// starts: no Material date picker, no second frame on top of this one.
  List<Widget> _dayChips() {
    final monday = DateTime(date.year, date.month, date.day)
        .subtract(Duration(days: date.weekday - 1));
    final out = <Widget>[];
    for (var i = 0; i < 7; i++) {
      final d = monday.add(Duration(days: i));
      final selected = d.year == date.year && d.month == date.month && d.day == date.day;
      out.add(ChoiceChip(
        labelPadding: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        label: Text('${_dayNames[i].substring(0, 3)} ${d.day}',
            style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: selected ? T.indigo : T.inkSoft)),
        selected: selected,
        onSelected: (_) => setState(() => date = d),
        selectedColor: T.indigoSoft,
        backgroundColor: T.canvas,
        side: BorderSide(color: selected ? T.indigo : T.border),
        showCheckmark: false,
      ));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return MedqDialog(
      title: widget.existing == null ? 'Add a session' : 'Edit the session',
      subtitle: 'The day, the times, where it is and which university. The topic, the lecturer and the reminder belong to the lesson, on the Teaching schedule page.',
      choices: _dayChips(),
      saveLabel: widget.existing == null ? 'Save session' : 'Save changes',
      onCancel: () => Navigator.pop(context),
      onSave: _save,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                  child: TextField(
                      controller: _start,
                      decoration: const InputDecoration(labelText: 'From', hintText: '10:00'))),
              const SizedBox(width: 12),
              Expanded(
                  child: TextField(
                      controller: _end,
                      decoration: const InputDecoration(labelText: 'To', hintText: '11:00'))),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            // The topic may have been deleted since the session was written;
            // a value with no item makes the dropdown assert and the dialog
            // comes up blank.
            initialValue: widget.topics.any((t) => t.id == topicId) ? topicId : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Topic'),
            items: [
              const DropdownMenuItem<int>(
                  value: null, child: Text('No topic', style: TextStyle(fontSize: 13))),
              for (final t in widget.topics)
                DropdownMenuItem(
                    value: t.id,
                    child: Text(_topicLabel(t),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13))),
            ],
            onChanged: (v) => setState(() => topicId = v),
          ),
          const SizedBox(height: 12),
          TextField(
              controller: _place,
              decoration: const InputDecoration(labelText: 'Place', hintText: 'e.g. Lecture hall B')),
          const SizedBox(height: 12),
          TextField(
              controller: _university,
              decoration: const InputDecoration(
                  labelText: 'University', hintText: 'e.g. Mansoura University')),
          if (widget.groups.isNotEmpty) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: widget.groups.any((g) => g.id == groupId) ? groupId : null,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Students group'),
              items: [
                const DropdownMenuItem<int>(value: null, child: Text('No group', style: TextStyle(fontSize: 13))),
                for (final g in widget.groups)
                  DropdownMenuItem<int>(
                      value: g.id,
                      child: Text(g.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13))),
              ],
              onChanged: (v) => setState(() => groupId = v),
            ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text('No students groups yet. Add one in Groups and it shows up here.',
                  style: TextStyle(fontSize: 11.5, color: T.faint, height: 1.4)),
            ),
        ],
      ),
    );
  }
}
