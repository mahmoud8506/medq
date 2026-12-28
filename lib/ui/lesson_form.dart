import 'package:flutter/material.dart';

import '../models.dart';
import '../theme.dart';
import 'medq_dialog.dart';

/// Attaches a lesson to a session that already sits on the schedule: the topic
/// it teaches (picked from the topics that already exist in the app), who
/// teaches it, and how long before the session the reminder shows.
class LessonDialog extends StatefulWidget {
  final StudySession session;
  final List<Module> modules;
  final List<Topic> topics;
  final Map<int, String> moduleCodes;

  const LessonDialog({
    super.key,
    required this.session,
    this.modules = const [],
    this.topics = const [],
    this.moduleCodes = const {},
  });

  static Future<StudySession?> show(
    BuildContext context, {
    required StudySession session,
    List<Module> modules = const [],
    List<Topic> topics = const [],
    Map<int, String> moduleCodes = const {},
  }) {
    return showDialog<StudySession>(
      context: context,
      builder: (_) => LessonDialog(
        session: session,
        modules: modules,
        topics: topics,
        moduleCodes: moduleCodes,
      ),
    );
  }

  @override
  State<LessonDialog> createState() => _LessonDialogState();
}

class _LessonDialogState extends State<LessonDialog> {
  static const _reminders = [0, 5, 10, 15, 30];
  static const _dayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  int? topicId;
  late int remindMinutes = widget.session.remindMinutes == 0 && widget.session.topicId == null
      ? 15
      : widget.session.remindMinutes;
  late final _lecturer = TextEditingController(text: widget.session.lecturer ?? '');

  @override
  void initState() {
    super.initState();
    topicId = widget.session.topicId;
  }

  @override
  void dispose() {
    _lecturer.dispose();
    super.dispose();
  }

  String _topicLabel(Topic t) {
    final code = widget.moduleCodes[t.moduleId] ?? '';
    return code.isEmpty ? t.name : '$code · ${t.name}';
  }

  void _save() {
    final chosen = widget.topics.where((t) => t.id == topicId).firstOrNull;
    final s = widget.session;
    Navigator.pop(
      context,
      StudySession(
        id: s.id,
        planId: s.planId,
        weekday: s.weekday,
        start: s.start,
        end: s.end,
        topic: chosen?.name ?? (topicId == null ? '' : s.topic),
        place: s.place,
        university: s.university,
        moduleId: chosen?.moduleId ?? (topicId == null ? null : s.moduleId),
        done: s.done,
        date: s.date,
        remindMinutes: remindMinutes,
        groupId: s.groupId,
        topicId: topicId,
        lecturer: _lecturer.text.trim().isEmpty ? null : _lecturer.text.trim(),
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: T.muted)),
      );

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    final when = [
      '${_dayNames[s.weekday - 1]} · ${s.start} - ${s.end}',
      if ((s.place ?? '').isNotEmpty) s.place!,
      if ((s.university ?? '').isNotEmpty) s.university!,
    ].join(' · ');
    return MedqDialog(
      title: 'The lesson',
      subtitle: 'The session keeps its day, time and place from the Schedule page. Here you pick the topic it teaches and who teaches it.',
      saveLabel: 'Save lesson',
      onCancel: () => Navigator.pop(context),
      onSave: _save,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: T.canvas,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: T.border),
            ),
            child: Row(
              children: [
                Icon(Icons.event_note_outlined, size: 14, color: T.muted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(when,
                      maxLines: 2,
                      style: TextStyle(fontSize: 12, color: T.muted, height: 1.35)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          _label('Topic this session teaches'),
          DropdownButtonFormField<int>(
            initialValue: topicId,
            isExpanded: true,
            decoration: const InputDecoration(hintText: 'Choose a topic'),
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
          if (widget.topics.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('No topics yet. Add them to a module, or on the Schedule page when you add the session.',
                  style: TextStyle(fontSize: 11.5, color: T.faint, height: 1.4)),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _lecturer,
            decoration: const InputDecoration(
                labelText: 'Who teaches it', hintText: 'e.g. Dr. Mahmoud Awad'),
          ),
          const SizedBox(height: 14),
          _label('Remind me before the session'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final r in _reminders)
                ChoiceChip(
                  label: Text(r == 0 ? 'No reminder' : '$r min before'),
                  selected: remindMinutes == r,
                  onSelected: (_) => setState(() => remindMinutes = r),
                  selectedColor: T.indigoSoft,
                  backgroundColor: T.canvas,
                  labelStyle: TextStyle(
                      fontSize: 11.5,
                      color: remindMinutes == r ? T.indigo : T.inkSoft,
                      fontWeight: FontWeight.w600),
                  side: BorderSide(color: remindMinutes == r ? T.indigo : T.border),
                  showCheckmark: false,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
