import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'material_actions.dart';
import 'question_preview.dart';
import 'widgets.dart';

/// The lesson itself: the session as it sits on the week, the topic it teaches,
/// that topic's material and its questions. Read only; the editing happens on
/// the Teaching schedule page and on the topic page.
class LessonPage extends StatefulWidget {
  final StudySession session;
  const LessonPage({super.key, required this.session});

  @override
  State<LessonPage> createState() => _LessonPageState();
}

class _LessonPageState extends State<LessonPage> {
  static const _dayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  bool loading = true;
  Topic? topic;
  Module? module;
  List<MaterialItem> materials = [];
  List<Question> questions = [];
  String groupName = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final s = widget.session;
    final groups = await Dao.classGroups();
    final group = groups.where((g) => g.id == s.groupId).firstOrNull;
    final topicId = s.topicId;
    if (topicId == null) {
      if (mounted) {
        setState(() {
          groupName = group?.name ?? '';
          loading = false;
        });
      }
      return;
    }
    final t = await Dao.topic(topicId);
    final mods = await Dao.modules_();
    final m = t == null ? null : mods.where((e) => e.id == t.moduleId).firstOrNull;
    final qs = t == null ? <Question>[] : await Dao.questions(QuestionFilter(topicId: t.id, limit: 5000));
    final mats = m == null
        ? <MaterialItem>[]
        : (await Dao.materials(moduleId: m.id)).where((e) => e.topicId == topicId).toList();
    if (!mounted) return;
    setState(() {
      topic = t;
      module = m;
      questions = qs;
      materials = mats;
      groupName = group?.name ?? '';
      loading = false;
    });
  }

  Future<void> _openQuestion(Question q) async {
    final full = await Dao.question(q.id);
    if (full == null || !mounted) return;
    await QuestionPreviewDialog.show(context, full);
  }

  String _reminderLabel(int minutes) {
    if (minutes <= 0) return 'No reminder';
    if (minutes % 60 == 0) {
      final h = minutes ~/ 60;
      return h == 1 ? '1 hour before' : '$h hours before';
    }
    return '$minutes minutes before';
  }

  String _marks(double marks) =>
      '${marks == marks.roundToDouble() ? marks.toInt() : marks} mark${marks == 1 ? '' : 's'}';

  Widget _backLink() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: () => AppState.I.closeLesson(),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.chevron_left_rounded, size: 20, color: T.indigo),
              const SizedBox(width: 2),
              Text('Back to the week',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: T.indigo)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sessionCard() {
    final s = widget.session;
    final d = DateTime.tryParse(s.date ?? '');
    final day = d == null
        ? _dayNames[s.weekday - 1]
        : '${_dayNames[s.weekday - 1]} ${d.day} ${_months[d.month - 1]}';
    final where = [
      if ((s.place ?? '').trim().isNotEmpty) s.place!.trim(),
      if ((s.university ?? '').trim().isNotEmpty) s.university!.trim(),
    ].join(' · ');
    final lecturer = (s.lecturer ?? '').trim();
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(day,
                    style: TextStyle(
                        fontFamily: 'Georgia',
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: T.ink)),
              ),
              if (s.remindMinutes > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                      color: T.amberSoft, borderRadius: BorderRadius.circular(20)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.notifications_none_rounded, size: 13, color: T.amber),
                      const SizedBox(width: 4),
                      Text(_reminderLabel(s.remindMinutes),
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w600, color: T.amber)),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text('${s.start} - ${s.end}',
              style: TextStyle(
                  fontFamily: 'Georgia',
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: T.indigo,
                  letterSpacing: -0.2)),
          if (where.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(Icons.place_outlined, size: 13, color: T.muted),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(where,
                        style: TextStyle(fontSize: 12, color: T.muted, height: 1.35)),
                  ),
                ],
              ),
            ),
          if (lecturer.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(Icons.person_outline_rounded, size: 13, color: T.muted),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(lecturer,
                        style: TextStyle(fontSize: 12, color: T.muted, height: 1.35)),
                  ),
                ],
              ),
            ),
          if (groupName.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(Icons.groups_outlined, size: 13, color: T.muted),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(groupName,
                        style: TextStyle(fontSize: 12, color: T.muted, height: 1.35)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _topicBlock() {
    final course = module == null
        ? ''
        : [module!.code, module!.name].where((e) => e.isNotEmpty).join(' · ');
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('TOPIC',
              style: TextStyle(
                  fontSize: 9.5, fontWeight: FontWeight.w700, color: T.muted, letterSpacing: 1.2)),
          const SizedBox(height: 3),
          Text(topic?.name ?? 'No topic yet',
              style: TextStyle(
                  fontFamily: 'Georgia',
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: T.ink,
                  height: 1.2)),
          if (course.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(course, style: TextStyle(fontSize: 13, color: T.muted)),
            ),
        ],
      ),
    );
  }

  Widget _materialCard() {
    final links = materials.where(materialIsLink).length;
    final files = materials.length - links;
    final counts = [
      '$files file${files == 1 ? '' : 's'}',
      '$links link${links == 1 ? '' : 's'}',
    ].join(' · ');
    return AppCard(
      title: 'Material',
      trailing: Text(counts, style: TextStyle(fontSize: 11.5, color: T.muted)),
      child: materials.isEmpty
          ? Text('No files or links in this topic yet. Add the lecture slides, a PDF or a reference link.',
              style: TextStyle(fontSize: 12, color: T.faint, height: 1.5))
          : Column(
              children: [
                for (var i = 0; i < materials.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: T.borderSoft),
                  InkWell(
                    onTap: () => openMaterialItem(context, materials[i]),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      child: Row(
                        children: [
                          Icon(
                              materialIsLink(materials[i])
                                  ? Icons.link_rounded
                                  : Icons.insert_drive_file_outlined,
                              size: 16,
                              color: T.indigo),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(materials[i].filename ?? materials[i].title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12.5, color: T.ink)),
                          ),
                          const SizedBox(width: 8),
                          Text(materialIsLink(materials[i]) ? 'Link' : materialSizeLabel(materials[i]),
                              style: TextStyle(fontSize: 11, color: T.muted)),
                          const SizedBox(width: 4),
                          Icon(Icons.chevron_right_rounded, size: 17, color: T.faint),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  Widget _questionsCard() {
    return AppCard(
      title: 'Questions',
      trailing: Text('${questions.length}', style: TextStyle(fontSize: 12, color: T.muted)),
      child: questions.isEmpty
          ? Text('No questions in this topic yet.',
              style: TextStyle(fontSize: 12, color: T.faint, height: 1.5))
          : Column(
              children: [
                for (var i = 0; i < questions.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: T.borderSoft),
                  InkWell(
                    onTap: () => _openQuestion(questions[i]),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Pill.type(questions[i].type),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(questionSnippet(questions[i]),
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                        fontSize: 12.5, color: T.ink, height: 1.4)),
                                const SizedBox(height: 4),
                                Text(
                                  [
                                    _marks(questions[i].marks),
                                    if (questions[i].options.isNotEmpty)
                                      '${questions[i].options.length} options',
                                    if (questions[i].usedCount > 0)
                                      'used ${questions[i].usedCount}x'
                                    else
                                      (questions[i].status.isEmpty
                                          ? 'new'
                                          : questions[i].status),
                                  ].join(' · '),
                                  style: TextStyle(fontSize: 11, color: T.faint),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(Icons.chevron_right_rounded, size: 17, color: T.faint),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _backLink(),
          _sessionCard(),
          if (loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (topic == null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('No topic on this lesson yet',
                        style: TextStyle(
                            fontSize: 13.5, fontWeight: FontWeight.w600, color: T.ink)),
                    const SizedBox(height: 4),
                    Text(
                        'Pick the topic on the Teaching schedule page, and its material and questions show up here.',
                        style: TextStyle(fontSize: 12, color: T.muted, height: 1.5)),
                  ],
                ),
              ),
            )
          else ...[
            _topicBlock(),
            _materialCard(),
            const SizedBox(height: 14),
            _questionsCard(),
          ],
        ],
      ),
    );
  }
}
