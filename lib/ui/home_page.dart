import 'dart:async';

import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../last_read.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'analytics.dart';
import 'system.dart';
import 'widgets.dart';

/// The home page of the new flow: three cards, nothing else. What is next, what
/// needs fixing, and where the reading stopped - each one a single tap from the
/// work it names.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool loading = true;
  String? error;

  ExamDay? nextExam;
  int reviewCount = 0;
  String worstTopic = '';
  int worstMissed = 0;
  int reviewTotal = 0;

  Module? book;
  Topic? chapter;
  int chapterIndex = 0;
  int chapterCount = 0;
  int readCount = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final days = await Dao.examDays();
      ExamDay? next;
      for (final d in days) {
        if (d.daysLeft >= 0) {
          next = d;
          break;
        }
      }

      final missed = await Dao.mostMissed(limit: 200);
      final topics = <String, int>{};
      var total = 0;
      for (final r in missed) {
        final n = (r['missed'] as num?)?.toInt() ?? 0;
        if (n <= 0) continue;
        total += n;
        final name = (r['topic_name'] ?? '') as String;
        if (name.trim().isEmpty) continue;
        topics[name] = (topics[name] ?? 0) + n;
      }
      var worstName = '';
      var worst = 0;
      topics.forEach((k, v) {
        if (v > worst) {
          worst = v;
          worstName = k;
        }
      });

      final lastBook = await LastBook.get();
      Module? bookMod;
      Topic? chapterTopic;
      var index = 0;
      var count = 0;
      var read = 0;
      if (lastBook != null) {
        final mods = await Dao.modules_();
        for (final m in mods) {
          if (m.id == lastBook) bookMod = m;
        }
        if (bookMod != null) {
          final list = await Dao.topics(bookMod.id);
          final lastId = await LastRead.get(bookMod.id);
          final at = list.indexWhere((t) => t.id == lastId);
          index = at < 0 ? 0 : at;
          count = list.length;
          if (list.isNotEmpty) chapterTopic = list[index];
          final readSet = await ReadChapters.get(bookMod.id);
          read = list.where((t) => readSet.contains(t.id)).length;
        }
      }

      if (!mounted) return;
      setState(() {
        nextExam = next;
        reviewCount = total;
        worstTopic = worstName;
        worstMissed = worst;
        reviewTotal = missed.length;
        book = bookMod;
        chapter = chapterTopic;
        chapterIndex = index;
        chapterCount = count;
        readCount = read;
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

  @override
  Widget build(BuildContext context) {
    final term = AppState.I.currentTerm;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: 'Welcome${AppState.I.user == null ? '' : ', ${AppState.I.user!.username}'}',
                  subtitle: term == null
                      ? 'No semester open yet'
                      : '${term.name} · ${count(reviewTotal, 'question')} in the bank',
                ),
                if (loading)
                  const Padding(
                      padding: EdgeInsets.all(40),
                      child: Center(child: CircularProgressIndicator()))
                else if (error != null)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text('Could not read the bank: $error',
                        style: const TextStyle(fontSize: 12.5, color: Color(0xFFB3261E))),
                  )
                else ...[
                  _examCard(),
                  _reviewCard(),
                  _readingCard(),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _examCard() {
    final e = nextExam;
    return AppCard(
      title: 'Next exam',
      subtitle: e == null ? 'No exam day ahead' : null,
      child: e == null
          ? EmptyState(
              icon: Icons.event_available_outlined,
              title: 'No exam day ahead',
              message: 'Add the exam date in the semester and it shows here with the days left.',
              action: OutlinedButton(
                onPressed: () => AppState.I.go(14),
                child: const Text('Open the semester'),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.title,
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: T.ink)),
                const SizedBox(height: 4),
                Text(e.date,
                    style: TextStyle(fontSize: 11.5, color: T.muted)),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('${e.daysLeft}',
                        style: TextStyle(
                            fontFamily: 'Georgia',
                            fontSize: 30,
                            height: 1,
                            fontWeight: FontWeight.w700,
                            color: T.indigoDeep)),
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(e.daysLeft == 1 ? 'day left' : 'days left',
                          style: TextStyle(fontSize: 11.5, color: T.muted)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: () => AppState.I.go(4),
                  child: const Text('Open the exams'),
                ),
              ],
            ),
    );
  }

  Widget _reviewCard() {
    return AppCard(
      title: 'Questions to review',
      subtitle: reviewCount == 0 ? null : 'What students get wrong most',
      child: reviewCount == 0
          ? EmptyState(
              icon: Icons.insights_outlined,
              title: 'Nothing recorded yet',
              message: 'Sit an exam or a practice run and the questions students miss show up here.',
              action: OutlinedButton(
                onPressed: () => AppState.I.go(3),
                child: const Text('Start practising'),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${count(reviewCount, 'miss')} across ${count(reviewTotal, 'question')}',
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: T.ink)),
                if (worstTopic.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text('Worst topic: $worstTopic · ${count(worstMissed, 'miss')}',
                      style: TextStyle(fontSize: 11.5, color: T.muted)),
                ],
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const AnalyticsPage())),
                  child: const Text('Review them'),
                ),
              ],
            ),
    );
  }

  Widget _readingCard() {
    final b = book;
    final t = chapter;
    return AppCard(
      title: 'Continue the chapter',
      subtitle: b == null ? null : b.name,
      child: b == null || t == null
          ? EmptyState(
              icon: Icons.menu_book_outlined,
              title: 'No book opened yet',
              message: 'Open a book and the chapter you stop at waits for you here.',
              action: OutlinedButton(
                onPressed: () => AppState.I.go(20),
                child: const Text('Open the books'),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${t.name} — Chapter ${chapterIndex + 1} of $chapterCount',
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: T.ink)),
                const SizedBox(height: 4),
                Text('${count(readCount, 'chapter')} of $chapterCount read',
                    style: TextStyle(fontSize: 11.5, color: T.muted)),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    value: chapterCount == 0 ? 0 : readCount / chapterCount,
                    minHeight: 6,
                    backgroundColor: T.borderSoft,
                    valueColor: AlwaysStoppedAnimation<Color>(T.indigo),
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: () => AppState.I.openTopic(t.id),
                  child: const Text('Continue reading'),
                ),
              ],
            ),
    );
  }
}
