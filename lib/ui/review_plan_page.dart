import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../theme.dart';
import 'widgets.dart';

/// A review plan that sets itself from the exam date: it takes the nearest
/// exam day in the semester, the days left before it, and the chapters that
/// carry the most questions (the ones students miss first), and lays them out
/// one day at a time. He can then put the whole thing on the schedule in one
/// tap, and change any session afterwards like any other.
class ReviewPlanPage extends StatefulWidget {
  const ReviewPlanPage({super.key});

  @override
  State<ReviewPlanPage> createState() => _ReviewPlanPageState();
}

class _PlanDay {
  final DateTime date;
  final List<Map<String, Object?>> topics = [];
  int questions = 0;
  _PlanDay(this.date);
}

class _ReviewPlanPageState extends State<ReviewPlanPage> {
  bool loading = true;
  String? error;
  String message = '';
  ExamDay? exam;
  List<_PlanDay> days = [];
  int totalQuestions = 0;

  @override
  void initState() {
    super.initState();
    _build();
  }

  Future<void> _build() async {
    try {
      final exams = await Dao.examDays();
      final topics = await Dao.topicsForPlan();
      ExamDay? next;
      for (final e in exams) {
        if (e.daysLeft >= 0) {
          next = e;
          break;
        }
      }
      final out = <_PlanDay>[];
      final left = next == null ? 0 : next.daysLeft;
      final count = topics.isEmpty ? 0 : (left < 1 ? 1 : (left > topics.length ? topics.length : left));
      final today = DateTime.now();
      for (var i = 0; i < count; i++) {
        out.add(_PlanDay(DateTime(today.year, today.month, today.day + i)));
      }
      if (out.isNotEmpty) {
        // The heaviest chapter goes on the first day, then the next, and the
        // lightest last: the days before the exam are the ones he still has.
        for (var i = 0; i < topics.length; i++) {
          final day = out[i < out.length ? i : out.length - 1];
          final n = (topics[i]['n'] as num?)?.toInt() ?? 0;
          day.topics.add(topics[i]);
          day.questions += n;
        }
      }
      if (!mounted) return;
      setState(() {
        exam = next;
        days = out;
        totalQuestions = out.fold(0, (s, d) => s + d.questions);
        loading = false;
        error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = '$e';
      });
    }
  }

  Future<void> _putOnSchedule() async {
    if (days.isEmpty) return;
    setState(() => message = 'Adding the days to the schedule...');
    try {
      final name = 'Review plan - ${exam?.title ?? 'exam'}';
      var planId = 0;
      for (final p in await Dao.studyPlans()) {
        if (p.name == name) planId = p.id;
      }
      if (planId == 0) planId = await Dao.createStudyPlan(name);
      var added = 0;
      for (final day in days) {
        for (final t in day.topics) {
          await Dao.saveStudySession(StudySession(
            id: 0,
            planId: planId,
            weekday: day.date.weekday,
            start: '19:00',
            end: '20:00',
            topic: (t['name'] ?? '') as String,
            moduleId: (t['module_id'] as num?)?.toInt(),
            topicId: (t['id'] as num?)?.toInt(),
            date: '${day.date.year.toString().padLeft(4, '0')}-'
                '${day.date.month.toString().padLeft(2, '0')}-'
                '${day.date.day.toString().padLeft(2, '0')}',
            remindMinutes: 30,
          ));
          added++;
        }
      }
      if (mounted) setState(() => message = 'Added $added sessions to the schedule under "$name".');
    } catch (e) {
      if (mounted) setState(() => message = 'Could not add the plan: $e');
    }
  }

  static const _months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'
  ];
  static const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

  String _dayLabel(DateTime d) => '${_weekdays[d.weekday - 1]} ${d.day} ${_months[d.month - 1]}';

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: 'Review plan',
                  subtitle: 'Built backwards from the nearest exam day, heaviest chapters first',
                ),
                if (loading)
                  const Padding(
                      padding: EdgeInsets.all(36),
                      child: Center(child: CircularProgressIndicator()))
                else if (error != null)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text('Could not build the plan: $error',
                        style: const TextStyle(fontSize: 12.5, color: Color(0xFFB3261E))),
                  )
                else if (exam == null)
                  const EmptyState(
                    icon: Icons.event_available_outlined,
                    title: 'No exam day ahead',
                    message:
                        'Add the exam date in the semester first (Semester > Exam days), and the plan will lay itself out before it.',
                  )
                else if (days.isEmpty)
                  const EmptyState(
                    icon: Icons.menu_book_outlined,
                    title: 'No chapters to review',
                    message: 'Add chapters and questions to the semester and the plan fills itself in.',
                  )
                else ...[
                  AppCard(
                    title: '${exam!.title} - ${exam!.date}',
                    subtitle: '${exam!.daysLeft} days left - $totalQuestions questions across ${days.length} days',
                    child: Text(
                      message.isNotEmpty
                          ? message
                          : 'Each day takes the next chapter with its questions. Put it on the schedule and every day becomes a session you can move, shorten or delete.',
                      style: TextStyle(fontSize: 12.5, color: message.isNotEmpty ? T.green : T.muted, height: 1.5),
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final d in days) ...[
                    AppCard(
                      title: _dayLabel(d.date),
                      subtitle: '${d.questions} questions',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (final t in d.topics)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                children: [
                                  Icon(Icons.menu_book_outlined, size: 14, color: T.indigo),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      '${t['name']}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 12.5, color: T.ink, height: 1.35),
                                    ),
                                  ),
                                  Text('${(t['n'] as num?)?.toInt() ?? 0} q',
                                      style: TextStyle(fontSize: 11, color: T.muted)),
                                ],
                              ),
                            ),
                          if (d.topics.isEmpty)
                            Text('Rest day', style: TextStyle(fontSize: 12.5, color: T.muted)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      FilledButton.icon(
                        onPressed: _putOnSchedule,
                        icon: const Icon(Icons.event_note_outlined, size: 16),
                        label: const Text('Put this plan on the schedule'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
