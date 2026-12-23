import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'widgets.dart';

const _bloomLevels = ['Remember', 'Understand', 'Apply', 'Analyze', 'Evaluate', 'Create'];

const _typeNames = {
  'mcq': 'MCQ',
  'tf': 'True / False',
  'essay': 'Essay',
  'case': 'Case',
  'osce': 'OSCE',
  'short': 'Short answer',
};

String _fmtNum(double n) => n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(1);

/// Everything the blueprint needs, worked out once from the semester's bank.
class BlueprintData {
  final List<Module> modules;
  final Map<int, int> countByModule;
  final Map<int, double> marksByModule;
  final Map<int, int> countByTopic;
  final Map<int, double> marksByTopic;
  final Map<String, int> countByBloom;
  final Map<String, double> marksByBloom;
  final Map<String, int> countByType;
  final Map<int, Map<String, int>> bloomByModule;
  final Map<int, int> targets;
  final int questions;
  final double marks;

  const BlueprintData({
    required this.modules,
    required this.countByModule,
    required this.marksByModule,
    required this.countByTopic,
    required this.marksByTopic,
    required this.countByBloom,
    required this.marksByBloom,
    required this.countByType,
    required this.bloomByModule,
    required this.targets,
    required this.questions,
    required this.marks,
  });

  static const empty = BlueprintData(
    modules: [],
    countByModule: {},
    marksByModule: {},
    countByTopic: {},
    marksByTopic: {},
    countByBloom: {},
    marksByBloom: {},
    countByType: {},
    bloomByModule: {},
    targets: {},
    questions: 0,
    marks: 0,
  );

  int get planned => targets.values.fold(0, (a, b) => a + b);

  static Future<BlueprintData> load() async {
    final termId = AppState.I.currentTermId;
    final modules = await Dao.modules_();
    final questions = await Dao.questions(const QuestionFilter(limit: 2000));
    final targets = termId == null ? <int, int>{} : await Dao.blueprintTargets(termId);
    final byModule = <int, int>{};
    final marksModule = <int, double>{};
    final byTopic = <int, int>{};
    final marksTopic = <int, double>{};
    final byBloom = <String, int>{};
    final marksBloom = <String, double>{};
    final byType = <String, int>{};
    final bloomByModule = <int, Map<String, int>>{};
    var totalMarks = 0.0;
    for (final q in questions) {
      final marks = q.marks <= 0 ? 1.0 : q.marks;
      totalMarks += marks;
      if (q.moduleId != null) {
        byModule[q.moduleId!] = (byModule[q.moduleId!] ?? 0) + 1;
        marksModule[q.moduleId!] = (marksModule[q.moduleId!] ?? 0) + marks;
      }
      if (q.topicId != null) {
        byTopic[q.topicId!] = (byTopic[q.topicId!] ?? 0) + 1;
        marksTopic[q.topicId!] = (marksTopic[q.topicId!] ?? 0) + marks;
      }
      final bloom = (q.bloom ?? '').trim().isEmpty ? 'Understand' : q.bloom!.trim();
      byBloom[bloom] = (byBloom[bloom] ?? 0) + 1;
      marksBloom[bloom] = (marksBloom[bloom] ?? 0) + marks;
      byType[q.type] = (byType[q.type] ?? 0) + 1;
      if (q.moduleId != null) {
        final m = bloomByModule.putIfAbsent(q.moduleId!, () => <String, int>{});
        m[bloom] = (m[bloom] ?? 0) + 1;
      }
    }
    return BlueprintData(
      modules: modules,
      countByModule: byModule,
      marksByModule: marksModule,
      countByTopic: byTopic,
      marksByTopic: marksTopic,
      countByBloom: byBloom,
      marksByBloom: marksBloom,
      countByType: byType,
      bloomByModule: bloomByModule,
      targets: targets,
      questions: questions.length,
      marks: totalMarks,
    );
  }
}

/// The dashboard's blueprint card: the semester's question and mark spread at a
/// glance, with the full table one tap away.
class BlueprintCard extends StatefulWidget {
  const BlueprintCard({super.key});

  @override
  State<BlueprintCard> createState() => _BlueprintCardState();
}

class _BlueprintCardState extends State<BlueprintCard> {
  BlueprintData data = BlueprintData.empty;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    BlueprintData d;
    try {
      d = await BlueprintData.load();
    } catch (_) {
      d = BlueprintData.empty;
    }
    if (!mounted) return;
    setState(() {
      data = d;
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    if (!loading && data.questions > 0) {
      final ranked = [...data.modules]..sort((a, b) => (data.marksByModule[b.id] ?? 0).compareTo(data.marksByModule[a.id] ?? 0));
      for (final m in ranked.take(4)) {
        final marks = data.marksByModule[m.id] ?? 0;
        if (marks <= 0) continue;
        final share = data.marks <= 0 ? 0.0 : marks / data.marks;
        rows.add(Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('${m.code} · ${m.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: T.inkSoft)),
                  ),
                  Text('${data.countByModule[m.id] ?? 0} q · ${_fmtNum(marks)} m',
                      style: TextStyle(fontSize: 11, color: T.muted)),
                ],
              ),
              const SizedBox(height: 3),
              CoverageBar(share, height: 5),
            ],
          ),
        ));
      }
    }
    return AppCard(
      title: 'Blueprint',
      subtitle: loading
          ? 'Reading the bank...'
          : '${data.questions} questions · ${_fmtNum(data.marks)} marks across ${data.modules.length} modules',
      trailing: TextButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BlueprintOverviewPage())),
        child: const Text('Open'),
      ),
      child: loading
          ? const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: LinearProgressIndicator(minHeight: 2))
          : data.questions == 0
              ? Text('No questions in this semester yet, so there is nothing to distribute.',
                  style: TextStyle(fontSize: 12.5, color: T.muted, height: 1.45))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...rows,
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final b in _bloomLevels)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: (data.countByBloom[b] ?? 0) == 0 ? T.borderSoft : T.indigoSoft,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${b.substring(0, 3)} ${data.countByBloom[b] ?? 0}',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: (data.countByBloom[b] ?? 0) == 0 ? T.faint : T.indigo,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
    );
  }
}

/// The full blueprint: modules, topics and Bloom levels with counts and marks,
/// and how the bank compares with the semester's own plan.
class BlueprintOverviewPage extends StatefulWidget {
  const BlueprintOverviewPage({super.key});

  @override
  State<BlueprintOverviewPage> createState() => _BlueprintOverviewPageState();
}

class _BlueprintOverviewPageState extends State<BlueprintOverviewPage> {
  BlueprintData data = BlueprintData.empty;
  bool loading = true;
  Map<int, List<Topic>> topicsByModule = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final d = await BlueprintData.load();
    final byModule = <int, List<Topic>>{};
    for (final m in d.modules) {
      byModule[m.id] = await Dao.topics(m.id);
    }
    if (!mounted) return;
    setState(() {
      data = d;
      topicsByModule = byModule;
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final total = data.marks <= 0 ? 1.0 : data.marks;
    return Scaffold(
      backgroundColor: T.canvas,
      appBar: AppBar(
        backgroundColor: T.canvas,
        foregroundColor: T.ink,
        elevation: 0,
        title: const Text('Blueprint', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          PageHeader(
            title: 'Blueprint',
            subtitle: loading
                ? 'Reading the bank...'
                : '${data.questions} questions · ${_fmtNum(data.marks)} marks · ${data.planned} planned in the blueprint',
          ),
          if (loading)
            const Padding(padding: EdgeInsets.only(top: 40), child: Center(child: CircularProgressIndicator()))
          else ...[
            AppCard(
              title: 'Modules and marks',
              subtitle: 'Where the questions and the marks actually sit',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final m in data.modules)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 9),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text('${m.code} · ${m.name}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 12.5, color: T.ink)),
                              ),
                              Text(
                                '${data.countByModule[m.id] ?? 0} q · ${_fmtNum(data.marksByModule[m.id] ?? 0)} m · '
                                '${((data.marksByModule[m.id] ?? 0) / total * 100).round()}%',
                                style: TextStyle(fontSize: 11, color: T.muted),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          CoverageBar((data.marksByModule[m.id] ?? 0) / total, height: 5),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            AppCard(
              title: 'Topics',
              subtitle: 'Counts and marks per topic, in the order the module lists them',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final m in data.modules) ...[
                    if ((topicsByModule[m.id] ?? const []).isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2, bottom: 4),
                        child: Text(m.code, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: T.faint, letterSpacing: 0.5)),
                      ),
                    for (final t in topicsByModule[m.id] ?? const <Topic>[])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(t.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 12, color: T.inkSoft)),
                            ),
                            Text(
                              '${data.countByTopic[t.id] ?? 0} q · ${_fmtNum(data.marksByTopic[t.id] ?? 0)} m'
                              '${(data.targets[t.id] ?? 0) > 0 ? ' / ${data.targets[t.id]} planned' : ''}',
                              style: TextStyle(fontSize: 10.5, color: T.muted),
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            AppCard(
              title: 'Bloom levels',
              subtitle: 'The thinking each question asks for',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final b in _bloomLevels)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(child: Text(b, style: TextStyle(fontSize: 12.5, color: T.ink))),
                              Text('${data.countByBloom[b] ?? 0} q · ${_fmtNum(data.marksByBloom[b] ?? 0)} m',
                                  style: TextStyle(fontSize: 11, color: T.muted)),
                            ],
                          ),
                          const SizedBox(height: 3),
                          CoverageBar((data.marksByBloom[b] ?? 0) / total, height: 5, color: T.amber),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            AppCard(
              title: 'Question types',
              subtitle: 'How the bank is built',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final e in data.countByType.entries)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(color: T.indigoSoft, borderRadius: BorderRadius.circular(7)),
                      child: Text('${_typeNames[e.key] ?? e.key} · ${e.value}',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: T.indigo)),
                    ),
                ],
              ),
            ),
          ],
          ],
        ),
      ),
    );
  }
}
