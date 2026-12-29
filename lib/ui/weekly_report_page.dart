import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../theme.dart';
import 'widgets.dart';

/// The week at a glance: who sat exams and how well they did, and who has
/// stopped, so a student who fell behind is seen before the next exam rather
/// than after it.
class WeeklyReportPage extends StatefulWidget {
  const WeeklyReportPage({super.key});

  @override
  State<WeeklyReportPage> createState() => _WeeklyReportPageState();
}

class _WeeklyReportPageState extends State<WeeklyReportPage> {
  bool loading = true;
  String? error;
  List<Map<String, Object?>> rows = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await Dao.weeklyReport();
      if (!mounted) return;
      setState(() {
        rows = data;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        error = '$e';
      });
    }
  }

  static String _lastSeen(Object? raw) {
    final at = raw is String ? DateTime.tryParse(raw) : null;
    if (at == null) return 'never';
    final days = DateTime.now().difference(at).inDays;
    if (days <= 0) return 'today';
    if (days == 1) return 'yesterday';
    return '$days days ago';
  }

  @override
  Widget build(BuildContext context) {
    final active = rows.where((r) => ((r['attempts'] as num?)?.toInt() ?? 0) > 0).length;
    final stopped = rows.length - active;
    final sittings = rows.fold<int>(0, (s, r) => s + ((r['attempts'] as num?)?.toInt() ?? 0));
    final averages = [
      for (final r in rows)
        if ((r['attempts'] as num?)?.toInt() != null && ((r['attempts'] as num).toInt() > 0) && r['average'] != null)
          (r['average'] as num).toDouble(),
    ];
    final overall = averages.isEmpty ? 0 : (averages.reduce((a, b) => a + b) / averages.length).round();

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: 'This week',
                  subtitle: 'Who solved, who stopped, and the share of correct answers - last 7 days',
                ),
                if (loading)
                  const Padding(
                      padding: EdgeInsets.all(36),
                      child: Center(child: CircularProgressIndicator()))
                else if (error != null)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text('Could not read the week: $error',
                        style: const TextStyle(fontSize: 12.5, color: Color(0xFFB3261E))),
                  )
                else ...[
                  AppCard(
                    title: 'The week in numbers',
                    subtitle: '$sittings sittings across ${rows.length} account(s)',
                    child: Row(
                      children: [
                        _stat('$sittings', 'sittings'),
                        const SizedBox(width: 22),
                        _stat('$active', 'solved'),
                        const SizedBox(width: 22),
                        _stat('$stopped', 'stopped'),
                        const SizedBox(width: 22),
                        _stat('$overall%', 'correct'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  AppCard(
                    title: 'Accounts',
                    subtitle: rows.isEmpty
                        ? null
                        : 'A student with no sitting this week has stopped',
                    child: rows.isEmpty
                        ? const EmptyState(
                            icon: Icons.people_outline,
                            title: 'No accounts yet',
                            message: 'Add the accounts under Users & roles, and this page follows their week.',
                          )
                        : Column(
                            children: [
                              for (final r in rows)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 28,
                                        height: 28,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: ((r['attempts'] as num?)?.toInt() ?? 0) > 0
                                              ? const Color(0xFFE7F0EA)
                                              : const Color(0xFFF6E9E6),
                                          shape: BoxShape.circle,
                                        ),
                                        child: Text(
                                          '${r['who']}'.substring(0, 1).toUpperCase(),
                                          style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: ((r['attempts'] as num?)?.toInt() ?? 0) > 0
                                                  ? T.green
                                                  : T.red),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text('${r['who']}',
                                                style: TextStyle(
                                                    fontSize: 13, color: T.ink, fontWeight: FontWeight.w600)),
                                            Text('last sitting: ${_lastSeen(r['last_at'])}',
                                                style: TextStyle(fontSize: 11, color: T.muted)),
                                          ],
                                        ),
                                      ),
                                      Text('${(r['attempts'] as num?)?.toInt() ?? 0} sittings',
                                          style: TextStyle(fontSize: 11.5, color: T.muted)),
                                      const SizedBox(width: 10),
                                      SizedBox(
                                        width: 46,
                                        child: Text(
                                          r['average'] == null
                                              ? '-'
                                              : '${(r['average'] as num).round()}%',
                                          textAlign: TextAlign.right,
                                          style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                              color: ((r['attempts'] as num?)?.toInt() ?? 0) > 0
                                                  ? T.indigoDeep
                                                  : T.faint),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _stat(String value, String label) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: T.ink)),
        Text(label, style: TextStyle(fontSize: 11, color: T.muted)),
      ],
    );
  }
}
