import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../notifications.dart';
import '../state.dart';
import '../theme.dart';
import 'lesson_form.dart';
import 'session_form.dart';
import 'widgets.dart';
import 'medq_dialog.dart';

/// The lessons he teaches: one card per day, in the order they happen, with the
/// topic and the lecturer that the lesson carries.
///
/// Sessions come from the Schedule page; this page completes them and opens the
/// lesson itself.
class TeachingSchedulePage extends StatefulWidget {
  const TeachingSchedulePage({super.key});

  @override
  State<TeachingSchedulePage> createState() => _TeachingSchedulePageState();
}

class _TeachingSchedulePageState extends State<TeachingSchedulePage> {
  static const _dayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  bool loading = true;
  List<StudyPlan> plans = [];
  int? planId;
  List<StudySession> sessions = [];
  List<Module> modules = [];
  List<Topic> topics = [];
  Map<int, String> moduleCodes = {};
  Map<int, String> groupNames = {};

  @override
  void initState() {
    super.initState();
    // This page draws its own header, so it names itself in the app bar.
    AppState.headerTitle.value = 'Teaching schedule';
    _load();
  }

  Future<void> _load() async {
    var list = await Dao.studyPlans();
    if (list.isEmpty) {
      await Dao.createStudyPlan('My teaching plan');
      list = await Dao.studyPlans();
    }
    var current = planId;
    if (current == null || !list.any((p) => p.id == current)) current = list.isEmpty ? null : list.first.id;
    final rows = current == null ? <StudySession>[] : await Dao.studySessions(current);
    final mods = await Dao.modules_();
    final groups = await Dao.classGroups();
    final allTopics = <Topic>[];
    final codes = <int, String>{};
    for (final m in mods) {
      codes[m.id] = m.code;
      allTopics.addAll(await Dao.topics(m.id));
    }
    if (!mounted) return;
    setState(() {
      plans = list;
      planId = current;
      sessions = rows;
      modules = mods;
      topics = allTopics;
      moduleCodes = codes;
      groupNames = {for (final g in groups) g.id: g.name};
      loading = false;
    });
  }

  String _reminderLabel(int minutes) {
    if (minutes <= 0) return 'No reminder';
    if (minutes % 60 == 0) {
      final h = minutes ~/ 60;
      return h == 1 ? '1 hour before' : '$h hours before';
    }
    return '$minutes minutes before';
  }

  String _dayLabel(StudySession s) {
    final name = _dayNames[s.weekday - 1];
    final d = DateTime.tryParse(s.date ?? '');
    if (d == null) return name;
    return '$name ${d.day} ${_months[d.month - 1]}';
  }

  String? _codeFor(StudySession s) {
    final id = s.moduleId;
    if (id == null) return null;
    final code = moduleCodes[id];
    return (code == null || code.isEmpty) ? null : code;
  }

  Future<void> _save(StudySession updated, String message) async {
    await Dao.saveStudySession(updated);
    if (updated.remindMinutes > 0 && Reminders.supported) {
      await Reminders.askPermission();
      await Reminders.schedule(updated, termName: AppState.I.currentTerm?.name);
    }
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _editLesson(StudySession s) async {
    final updated = await LessonDialog.show(
      context,
      session: s,
      modules: modules,
      topics: topics,
      moduleCodes: moduleCodes,
    );
    if (updated == null) return;
    await _save(updated, updated.topicId == null ? 'No topic on this lesson.' : 'Lesson saved: ${updated.topic}');
  }

  Future<void> _removeLesson(StudySession s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: const Text('Remove this lesson?'),
        content: Text(
            '${s.topic.isEmpty ? 'This session' : s.topic} stays on the schedule; its topic, lecturer and reminder are cleared.',
            style: TextStyle(fontSize: 13, color: T.muted, height: 1.45)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    await _save(
      StudySession(
        id: s.id,
        planId: s.planId,
        weekday: s.weekday,
        start: s.start,
        end: s.end,
        topic: '',
        place: s.place,
        university: s.university,
        moduleId: null,
        done: s.done,
        date: s.date,
        remindMinutes: 0,
        groupId: s.groupId,
        topicId: null,
        lecturer: null,
      ),
      'Lesson removed from this session.',
    );
  }

  Future<void> _addLesson() async {
    final id = planId;
    if (id == null) return;
    final made = await SessionDialog.show(
      context,
      planId: id,
      topics: topics,
      moduleCodes: moduleCodes,
    );
    if (made == null) return;
    await Dao.saveStudySession(made);
    await _load();
  }

  Future<void> _pickTerm() async {
    final terms = AppState.I.terms;
    if (terms.length < 2) return;
    final picked = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: T.card,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text('Switch term',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: T.ink)),
              ),
            ),
            for (final t in terms)
              ListTile(
                dense: true,
                title: Text(t.name, style: const TextStyle(fontSize: 13.5)),
                trailing: t.id == AppState.I.currentTermId
                    ? Icon(Icons.check_rounded, size: 18, color: T.indigo)
                    : null,
                onTap: () => Navigator.pop(ctx, t.id),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null) return;
    await AppState.I.setTerm(picked);
    setState(() => planId = null);
    await _load();
  }

  Widget _termRow() {
    final term = AppState.I.currentTerm;
    return InkWell(
      onTap: _pickTerm,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 9, 10, 9),
        decoration: BoxDecoration(
          color: T.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: T.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('TERM',
                      style: TextStyle(
                          fontSize: 9.5, fontWeight: FontWeight.w700, color: T.muted, letterSpacing: 1.2)),
                  const SizedBox(height: 2),
                  Text(
                    term?.name ?? 'No term yet',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: T.ink),
                  ),
                ],
              ),
            ),
            Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: T.faint),
          ],
        ),
      ),
    );
  }

  Widget _lessonRow(StudySession s) {
    final attached = s.topicId != null;
    final code = _codeFor(s);
    final meta = [
      if ((s.place ?? '').trim().isNotEmpty) s.place!.trim(),
      if ((s.university ?? '').trim().isNotEmpty) s.university!.trim(),
      if ((s.lecturer ?? '').trim().isNotEmpty) s.lecturer!.trim(),
      if (groupNames[s.groupId] != null) groupNames[s.groupId]!,
    ].join(' · ');
    return InkWell(
      onTap: () => AppState.I.openLesson(s),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 84,
              child: Text('${s.start} - ${s.end}',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: T.ink)),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(attached ? s.topic : 'No lesson attached yet',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Georgia',
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: attached ? T.ink : T.faint,
                        height: 1.25,
                      )),
                  if (meta.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(meta,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, color: T.muted, height: 1.35)),
                    ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (code != null) Pill(code, small: true, color: T.amber, bg: T.amberSoft),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.notifications_none_rounded, size: 13, color: T.muted),
                          const SizedBox(width: 3),
                          Text(_reminderLabel(s.remindMinutes),
                              style: TextStyle(fontSize: 11, color: T.muted)),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                PopupMenuButton<String>(
              tooltip: 'Lesson actions',
              padding: EdgeInsets.zero,
              iconSize: 18,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
              icon: Icon(Icons.more_horiz_rounded, size: 18, color: T.muted),
              onSelected: (v) {
                if (v == 'edit') _editLesson(s);
                if (v == 'remove') _removeLesson(s);
              },
              itemBuilder: (ctx) => const [
                PopupMenuItem<String>(
                  value: 'edit',
                  child: Row(children: [
                    Icon(Icons.edit_outlined, size: 16),
                    SizedBox(width: 10),
                    Text('Edit lesson', style: TextStyle(fontSize: 13)),
                  ]),
                ),
                PopupMenuItem<String>(
                  value: 'remove',
                  child: Row(children: [
                    Icon(Icons.delete_outline_rounded, size: 16, color: Color(0xFFB4552F)),
                    SizedBox(width: 10),
                    Text('Remove lesson', style: TextStyle(fontSize: 13, color: Color(0xFFB4552F))),
                  ]),
                ),
              ],
            ),
                Icon(Icons.chevron_right_rounded, size: 18, color: T.faint),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// The rows of one day, hairline separated, inside a single card.
  List<Widget> _rowsFor(int day) {
    final rows = sessions.where((s) => s.weekday == day).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    final out = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      if (i > 0) out.add(Divider(height: 1, color: T.borderSoft));
      out.add(_lessonRow(rows[i]));
    }
    return out;
  }

  Widget _dayHeader(int day, List<StudySession> rows) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8, left: 2, right: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(_dayLabel(rows.first),
              style: TextStyle(
                  fontFamily: 'Georgia', fontSize: 16, fontWeight: FontWeight.w700, color: T.ink)),
          const Spacer(),
          Text('${rows.length} lesson${rows.length == 1 ? '' : 's'}',
              style: TextStyle(fontSize: 12, color: T.muted)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('The lessons you teach',
                    style: TextStyle(fontSize: 12.5, color: T.muted)),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: _addLesson,
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('Add lesson', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                style: FilledButton.styleFrom(
                  backgroundColor: T.indigo,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  minimumSize: const Size(0, 38),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _termRow(),
          if (sessions.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('No lessons yet',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: T.ink)),
                    const SizedBox(height: 4),
                    Text(
                        'Add a lesson with its day, time, topic, place and university, then attach the lecturer and the reminder to it.',
                        style: TextStyle(fontSize: 12, color: T.muted, height: 1.5)),
                  ],
                ),
              ),
            )
          else
            for (var day = 1; day <= 7; day++)
              if (sessions.any((s) => s.weekday == day)) ...[
                _dayHeader(
                    day,
                    sessions.where((s) => s.weekday == day).toList()
                      ..sort((a, b) => a.start.compareTo(b.start))),
                AppCard(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                  child: Column(children: _rowsFor(day)),
                ),
              ],
        ],
      ),
    );
  }
}
