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
  int moduleCount = 0;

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

      final allModules = await Dao.modules_();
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
        moduleCount = allModules.length;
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
                      : '${count(reviewTotal, 'question')} · ${count(moduleCount, 'module')}',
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
                  _examHero(),
                  const SizedBox(height: 18),
                  Text('WAITING FOR YOU',
                      style: TextStyle(
                          fontSize: 10.5,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w700,
                          color: T.muted)),
                  const SizedBox(height: 8),
                  _waitingCard(),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// The one thing that matters: the next exam, its days left, and the only
  /// filled button on the page.
  Widget _examHero() {
    final e = nextExam;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
      decoration: BoxDecoration(
        color: T.card,
        borderRadius: T.cardRadius,
        border: Border.all(color: T.border),
        boxShadow: T.cardShadow,
      ),
      child: e == null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('NEXT EXAM',
                    style: TextStyle(
                        fontSize: 10,
                        letterSpacing: 1.3,
                        fontWeight: FontWeight.w700,
                        color: T.muted)),
                const SizedBox(height: 8),
                Text('No exam day ahead',
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: T.ink)),
                const SizedBox(height: 4),
                Text(
                    'Add the exam date in the semester and the days left show here.',
                    style: TextStyle(fontSize: 12, color: T.muted)),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => AppState.I.go(14),
                  child: const Text('Open the semester'),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('NEXT EXAM',
                    style: TextStyle(
                        fontSize: 10,
                        letterSpacing: 1.3,
                        fontWeight: FontWeight.w700,
                        color: T.muted)),
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('${e.daysLeft}',
                        style: TextStyle(
                            fontFamily: 'Georgia',
                            fontSize: 40,
                            height: 1,
                            fontWeight: FontWeight.w700,
                            color: T.indigoDeep)),
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Text(e.daysLeft == 1 ? 'day left' : 'days left',
                          style: TextStyle(fontSize: 11.5, color: T.muted)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(e.title,
                    style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: T.ink,
                        height: 1.3)),
                const SizedBox(height: 4),
                Text(e.date, style: TextStyle(fontSize: 11.5, color: T.muted)),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => AppState.I.go(4),
                  child: const Text('Open the exam'),
                ),
              ],
            ),
    );
  }

  /// The two things the work is waiting on, one line each: what needs fixing
  /// and where the reading stopped.
  Widget _waitingCard() {
    final b = book;
    final t = chapter;
    final rows = <Widget>[];
    if (reviewCount > 0) {
      rows.add(_waitingRow(
        badge: '$reviewCount',
        badgeColor: T.red,
        badgeSoft: T.redSoft,
        title: 'Questions to review',
        line: worstTopic.isEmpty
            ? '${count(reviewTotal, 'question')} students miss'
            : 'Worst topic: $worstTopic · ${count(worstMissed, 'miss')}',
        onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const AnalyticsPage())),
      ));
    }
    if (b != null && t != null) {
      rows.add(_waitingRow(
        badge: '${chapterIndex + 1}',
        badgeColor: T.indigo,
        badgeSoft: T.indigoSoft,
        title: 'Continue ${t.name}',
        line: 'Chapter ${chapterIndex + 1} of $chapterCount · $readCount read',
        onTap: () => AppState.I.openTopic(t.id),
      ));
    }
    if (rows.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: T.card,
          borderRadius: T.cardRadius,
          border: Border.all(color: T.border),
          boxShadow: T.cardShadow,
        ),
        child: EmptyState(
          icon: Icons.check_circle_outline_rounded,
          title: 'Nothing waiting',
          message:
              'Sit an exam or open a book and what is left to do shows up here.',
          action: OutlinedButton(
            onPressed: () => AppState.I.go(3),
            child: const Text('Start practising'),
          ),
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: T.card,
        borderRadius: T.cardRadius,
        border: Border.all(color: T.border),
        boxShadow: T.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < rows.length; i++)
            Container(
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                      color: i == 0 ? Colors.transparent : T.borderSoft),
                ),
              ),
              child: rows[i],
            ),
        ],
      ),
    );
  }

  Widget _waitingRow({
    required String badge,
    required Color badgeColor,
    required Color badgeSoft,
    required String title,
    required String line,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 13, 10, 13),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: badgeSoft, borderRadius: BorderRadius.circular(10)),
              child: Text(badge,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: badgeColor)),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: T.ink)),
                  const SizedBox(height: 2),
                  Text(line,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: T.muted)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 19, color: T.faint),
          ],
        ),
      ),
    );
  }
}
