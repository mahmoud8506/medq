import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../xlsx.dart';
import 'save_file.dart';
import 'system.dart';
import 'widgets.dart';
import 'export_actions.dart';

/// Performance: how the recorded answers look per module and per question
/// type, the ten weakest questions, and an Excel export of the same numbers.
class AnalyticsPage extends StatefulWidget {
  const AnalyticsPage({super.key});
  @override
  State<AnalyticsPage> createState() => _AnalyticsPageState();
}

class _AnalyticsPageState extends State<AnalyticsPage> {
  bool loading = true;
  List<Map<String, Object?>> byModule = [];
  List<Map<String, Object?>> byType = [];
  List<Map<String, Object?>> weak = [];
  int attempts = 0;
  double average = 0;
  String message = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = await Dao.analytics();
    if (mounted) {
      setState(() {
        byModule = (data['byModule'] as List).cast<Map<String, Object?>>();
        byType = (data['byType'] as List).cast<Map<String, Object?>>();
        weak = (data['weak'] as List).cast<Map<String, Object?>>();
        attempts = data['attempts'] as int;
        average = data['average'] as double;
        loading = false;
      });
    }
  }

  static const _typeNames = {
    'mcq': 'Multiple choice',
    'mr': 'Multiple response',
    'tf': 'True / False',
    'essay': 'Essay',
    'short': 'Short answer',
    'fill': 'Fill in the blank',
    'ordering': 'Ordering',
    'matching': 'Matching',
    'image': 'Image based',
    'case': 'Case scenario',
  };

  String _label(Map<String, Object?> row, {bool type = false}) {
    final raw = '${row['label']}';
    if (!type) return raw;
    return _typeNames[raw] ?? raw;
  }

  int _pct(Map<String, Object?> row) {
    final n = (row['n'] as num?)?.toInt() ?? 0;
    final c = (row['correct'] as num?)?.toInt() ?? 0;
    return n == 0 ? 0 : (c * 100 / n).round();
  }

  Future<void> _export() async {
    final rows = <List<Object?>>[
      ['Attempts finished', attempts],
      ['Average score %', average.round()],
      [],
      ['By module', 'Answers', 'Correct', 'Accuracy %'],
      for (final r in byModule) [r['label'], r['n'], r['correct'], _pct(r)],
      [],
      ['By question type', 'Answers', 'Correct', 'Accuracy %'],
      for (final r in byType) [r['label'], r['n'], r['correct'], _pct(r)],
      [],
      ['Weakest questions', 'Answers', 'Correct', 'Accuracy %'],
      for (final r in weak) [r['text'], r['n'], r['correct'], _pct(r)],
    ];
    final bytes = buildXlsx([XlsxSheet('Performance', rows)]);
    final saved = await saveBytes('MedQ performance.xlsx', bytes);
    if (mounted) setState(() => message = 'Saved to $saved');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: T.canvas,
      appBar: AppBar(
        backgroundColor: T.canvas,
        foregroundColor: T.ink,
        elevation: 0,
        title: const Text('Performance', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        actions: [
          ExcelActions(onExport: loading ? null : _export),
          const SizedBox(width: 8),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                  decoration: BoxDecoration(
                    color: T.card,
                    borderRadius: T.cardRadius,
                    border: Border.all(color: T.border),
                    boxShadow: T.cardShadow,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('OVERVIEW',
                          style: TextStyle(
                              fontSize: 10,
                              letterSpacing: 1.3,
                              fontWeight: FontWeight.w700,
                              color: T.muted)),
                      const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text('${average.round()}',
                              style: TextStyle(
                                  fontFamily: 'Georgia',
                                  fontSize: 40,
                                  height: 1,
                                  fontWeight: FontWeight.w700,
                                  color: T.indigoDeep)),
                          const SizedBox(width: 8),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 5),
                            child: Text('per cent average',
                                style: TextStyle(fontSize: 11.5, color: T.muted)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text('$attempts finished attempts',
                          style: TextStyle(fontSize: 12.5, color: T.inkSoft)),
                      const SizedBox(height: 4),
                      Text(
                        message.isNotEmpty
                            ? message
                            : 'Built from every answer recorded in practice, browse and simulations.',
                        style: TextStyle(
                            fontSize: 11.5,
                            color: message.isNotEmpty ? T.green : T.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _table('Accuracy by module', byModule),
                const SizedBox(height: 12),
                _table('Accuracy by question type', byType, type: true),
                const SizedBox(height: 12),
                AppCard(
                  title: 'Weakest ten questions',
                  subtitle: 'Lowest accuracy first - tap one to open it',
                  child: weak.isEmpty
                      ? Text('Answer some questions and this fills in.',
                          style: TextStyle(fontSize: 12.5, color: T.muted))
                      : Column(
                          children: [
                            for (final r in weak)
                              InkWell(
                                onTap: () {
                                  final id = r['id'];
                                  if (id is num) openQuestionFrom(context, id.toInt());
                                },
                                child: Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text('${r['text']}',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 12.5, color: T.ink, height: 1.35)),
                                    ),
                                    const SizedBox(width: 8),
                                    Text('missed ${((r['n'] as num?)?.toInt() ?? 0) - ((r['correct'] as num?)?.toInt() ?? 0)} of ${r['n']}',
                                        style: TextStyle(fontSize: 11.5, color: T.muted)),
                                    const SizedBox(width: 8),
                                    Text('${_pct(r)}%',
                                        style: TextStyle(
                                            fontSize: 11.5, fontWeight: FontWeight.w700, color: T.red)),
                                    const SizedBox(width: 4),
                                    Icon(Icons.chevron_right, size: 15, color: T.faint),
                                  ],
                                ),
                              ),
                              ),
                          ],
                        ),
                ),
              ],
            ),
    );
  }

  Widget _table(String title, List<Map<String, Object?>> rows, {bool type = false}) {
    return AppCard(
      title: title,
      subtitle: '${rows.length} rows',
      child: rows.isEmpty
          ? Text('No answers recorded yet.', style: TextStyle(fontSize: 12.5, color: T.muted))
          : Column(
              children: [
                for (final r in rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(_label(r, type: type),
                                  style: TextStyle(
                                      fontSize: 12.5, fontWeight: FontWeight.w600, color: T.inkSoft)),
                            ),
                            Text('${r['correct']}/${r['n']}', style: TextStyle(fontSize: 11.5, color: T.muted)),
                            const SizedBox(width: 8),
                            Text('${_pct(r)}%',
                                style: TextStyle(
                                    fontSize: 11.5, fontWeight: FontWeight.w700, color: T.indigoDeep)),
                          ],
                        ),
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: _pct(r) / 100,
                            minHeight: 6,
                            backgroundColor: const Color(0xFFF1EADE),
                            valueColor: AlwaysStoppedAnimation(T.indigo),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
