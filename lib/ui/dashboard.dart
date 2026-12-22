import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'analytics.dart';
import 'widgets.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  Stats? stats;
  int _tick = 0;

  @override
  void initState() {
    super.initState();
    _tick = AppState.I.tick;
    AppState.I.addListener(_onState);
    _load();
  }

  @override
  void dispose() {
    AppState.I.removeListener(_onState);
    super.dispose();
  }

  void _onState() {
    if (AppState.I.tick != _tick) {
      _tick = AppState.I.tick;
      _load();
    }
  }

  Future<void> _load() async {
    final s = await Dao.stats();
    if (mounted) setState(() => stats = s);
  }

  @override
  Widget build(BuildContext context) {
    final s = stats;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PageHeader(
            title: 'Dashboard',
            subtitle: s == null
                ? 'Loading your bank...'
                : '${formatCount(s.questions)} questions · ${s.modules} modules · ${s.exams} exams',
            actions: [
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const AnalyticsPage())),
                icon: const Icon(Icons.insights_outlined, size: 16),
                label: const Text('Performance'),
              ),
              if (AppState.I.canEdit) ...[
                OutlinedButton.icon(
                  onPressed: () => AppState.I.go(5),
                  icon: const Icon(Icons.upload_file, size: 16),
                  label: const Text('Import Excel'),
                ),
                FilledButton.icon(
                  onPressed: () => AppState.I.newQuestion(),
                  icon: const Icon(Icons.add, size: 17),
                  label: const Text('New question'),
                ),
              ],
            ],
          ),
          if (s == null)
            const Padding(padding: EdgeInsets.only(top: 60), child: Center(child: CircularProgressIndicator()))
          else ...[
            LayoutBuilder(builder: (context, c) {
              final w = c.maxWidth;
              final perRow = w >= 900 ? 4 : (w >= 560 ? 2 : 1);
              final gap = 14.0;
              final itemWidth = (w - gap * (perRow - 1)) / perRow;
              final cards = [
                StatCard(
                  label: 'Questions',
                  value: formatCount(s.questions),
                  sub: '${s.byType['mcq'] ?? 0} MCQ · ${s.byType['tf'] ?? 0} true/false',
                  icon: Icons.help_outline_rounded,
                ),
                StatCard(
                  label: 'Modules',
                  value: '${s.modules}',
                  sub: '${s.topics} topics',
                  icon: Icons.layers_outlined,
                  accent: T.teal,
                  accentBg: T.tealSoft,
                ),
                StatCard(
                  label: 'Exams',
                  value: '${s.exams}',
                  sub: 'draft and published',
                  icon: Icons.description_outlined,
                  accent: T.red,
                  accentBg: T.redSoft,
                ),
                StatCard(
                  label: 'With explanation',
                  value: '${(s.coverage * 100).round()}%',
                  sub: '${formatCount(s.withExplanation)} of ${formatCount(s.questions)}',
                  icon: Icons.check_circle_outline_rounded,
                  accent: T.green,
                  accentBg: T.greenSoft,
                ),
              ];
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [for (final c2 in cards) SizedBox(width: itemWidth, child: c2)],
              );
            }),
            const SizedBox(height: 16),
            LayoutBuilder(builder: (context, c) {
              final wide = c.maxWidth >= 900;
              final left = _coverageCard(s);
              final right = _typesCard(s);
              if (!wide) {
                return Column(children: [left, const SizedBox(height: 16), right]);
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 5, child: left),
                  const SizedBox(width: 16),
                  Expanded(flex: 4, child: right),
                ],
              );
            }),
            const SizedBox(height: 16),
            _needsWorkCard(s),
          ],
        ],
      ),
    );
  }

  Widget _coverageCard(Stats s) {
    return AppCard(
      title: 'Module coverage',
      subtitle: 'How many questions in each module have an explanation',
      trailing: TextButton(
        onPressed: () => AppState.I.go(1),
        child: const Text('All modules'),
      ),
      child: Column(
        children: [
          for (final m in s.moduleRows) ...[
            InkWell(
              onTap: () => AppState.I.openModule(m.id),
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(color: T.indigo, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(m.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: T.ink)),
                        ),
                        Text('${m.questionCount} q', style: const TextStyle(fontSize: 11.5, color: T.muted)),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 40,
                          child: Text('${(m.coverage * 100).round()}%',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: m.coverage >= 0.8 ? T.green : (m.coverage >= 0.5 ? T.amber : T.red))),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    CoverageBar(m.coverage, color: T.indigo.withValues(alpha: 0.45 + 0.55 * m.coverage)),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _typesCard(Stats s) {
    final total = s.questions == 0 ? 1 : s.questions;
    final order = ['mcq', 'tf', 'essay', 'case'];
    final labels = {'mcq': 'Multiple choice', 'tf': 'True / False', 'essay': 'Essay', 'case': 'Case scenario'};
    final colors = {'mcq': T.indigo, 'tf': T.teal, 'essay': T.amber, 'case': T.red};
    return AppCard(
      title: 'Question types',
      subtitle: 'Distribution across the whole bank',
      child: Column(
        children: [
          for (final t in order)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(labels[t]!, style: const TextStyle(fontSize: 12.5, color: T.inkSoft, fontWeight: FontWeight.w500))),
                      Text('${s.byType[t] ?? 0}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: T.ink)),
                      const SizedBox(width: 6),
                      Text('${(((s.byType[t] ?? 0) / total) * 100).round()}%', style: const TextStyle(fontSize: 11, color: T.faint)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  CoverageBar((s.byType[t] ?? 0) / total, color: colors[t]!, height: 5),
                ],
              ),
            ),
          const Divider(height: 18),
          Row(
            children: [
              const Text('Difficulty', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: T.muted)),
              const Spacer(),
              for (final d in ['easy', 'medium', 'hard'])
                Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: d == 'easy' ? T.green : (d == 'hard' ? T.red : T.amber),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text('${s.byDifficulty[d] ?? 0}', style: const TextStyle(fontSize: 11.5, color: T.inkSoft, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _needsWorkCard(Stats s) {
    return AppCard(
      title: 'Needs work',
      subtitle: 'Questions with no explanation yet, or missing a module or topic',
      trailing: Pill('${s.needsWork.length}', color: T.amber, bg: T.amberSoft),
      child: s.needsWork.isEmpty
          ? const EmptyState(
              icon: Icons.check_circle_outline_rounded,
              title: 'Everything is complete',
              message: 'Every question has an explanation, a module and a topic.',
            )
          : Column(
              children: [
                for (final q in s.needsWork)
                  InkWell(
                    onTap: () => AppState.I.openQuestion(q.id),
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Pill.type(q.type),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  questionSnippet(q),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12.5, color: T.inkSoft, height: 1.4),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    if (q.code != null)
                                      Text(q.code!, style: const TextStyle(fontSize: 10.5, color: T.faint, fontWeight: FontWeight.w600)),
                                    const SizedBox(width: 8),
                                    Text(
                                      !q.hasExplanation ? 'No explanation' : 'No topic',
                                      style: const TextStyle(fontSize: 10.5, color: T.amber, fontWeight: FontWeight.w600),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(Icons.chevron_right, size: 18, color: T.faint),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

// Legacy module colours from the first theme, mapped onto the warm academic
// palette so older modules keep a stable identity instead of bright bars.
const _legacyWarm = <String, String>{
  '#4F46E5': '#8C5A2B',
  '#0D9488': '#4B6B4A',
  '#7C3AED': '#6E4520',
  '#DB2777': '#B4552F',
  '#2563EB': '#9C6644',
  '#16A34A': '#5C6B3F',
  '#DC2626': '#A33A2A',
};

Color _hex(String hex) {
  final h = (_legacyWarm[hex.toUpperCase()] ?? hex).replaceAll('#', '');
  return Color(int.parse('FF$h', radix: 16));
}
