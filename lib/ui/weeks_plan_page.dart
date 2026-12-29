import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'system.dart';
import 'widgets.dart';

/// Every week of the term, from the first to the last: the plan in full, with
/// what each week holds and where he is in it.
class WeeksPlanPage extends StatefulWidget {
  const WeeksPlanPage({super.key});

  @override
  State<WeeksPlanPage> createState() => _WeeksPlanPageState();
}

class _WeeksPlanPageState extends State<WeeksPlanPage> {
  bool loading = true;
  int weeks = 18;
  int current = 1;
  Map<int, WeekSummary> plan = const {};
  Map<int, String> names = const {};
  Map<int, String> kinds = const {};
  List<Module> unplaced = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final termId = AppState.I.currentTermId;
    if (termId == null) {
      if (mounted) setState(() => loading = false);
      return;
    }
    var total = 18;
    final planned = await Dao.planWeekCount(termId);
    if (planned != null && planned > 0) total = planned;
    final header = await Dao.termHeader(termId);
    final start = header['start_date'] == null
        ? null
        : DateTime.tryParse(header['start_date']!);
    var now = 1;
    if (start != null) {
      final today = DateTime.now();
      final days =
          DateTime(today.year, today.month, today.day).difference(start).inDays;
      final w = (days / 7).floor() + 1;
      now = w < 1 ? 1 : (w > total ? total : w);
    }
    final mods = await Dao.modules_();
    final summaries = await Dao.weekSummaries(termId);
    final weekNames = await Dao.weekNames(termId);
    final weekKinds = await Dao.weekKinds(termId);
    if (!mounted) return;
    setState(() {
      weeks = total;
      current = now;
      plan = summaries;
      names = weekNames;
      kinds = weekKinds;
      unplaced = [for (final m in mods) if (m.weekStart == null) m];
      loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            key: const PageStorageKey('weeks-plan-scroll'),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: 'The weeks',
                  subtitle:
                      'Every week of the semester, the current one marked; open any week to see its modules',
                  actions: [
                    ActionTile(Icons.auto_awesome_motion_outlined,
                        tooltip: 'Plan the weeks',
                        onTap: AppState.I.canEdit ? _planInOrder : null),
                    ActionTile(Icons.add,
                        tooltip: 'Add a week',
                        onTap: AppState.I.canEdit ? _addWeek : null),
                    ActionTile(Icons.grid_view_rounded,
                        tooltip: 'The timetable',
                        onTap: () => AppState.I.go(12)),
                  ],
                ),
                if (loading)
                  const Padding(
                      padding: EdgeInsets.all(40),
                      child: Center(child: CircularProgressIndicator()))
                else
                  Container(
                    decoration: BoxDecoration(
                      color: T.card,
                      borderRadius: T.cardRadius,
                      border: Border.all(color: T.border),
                      boxShadow: T.cardShadow,
                    ),
                    child: Column(
                      children: [
                        for (var w = 1; w <= weeks; w++) _weekRow(w),
                      ],
                    ),
                  ),
                if (!loading && unplaced.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Text('NOT PLACED',
                      style: TextStyle(
                          fontSize: 10.5,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w700,
                          color: T.muted)),
                  const SizedBox(height: 6),
                  Text(
                      'These modules have no week yet, so they are in no plan. Put one in the next free week, or plan them all in order.',
                      style: TextStyle(fontSize: 10.5, color: T.faint, height: 1.4)),
                  const SizedBox(height: 6),
                  Container(
                    decoration: BoxDecoration(
                      color: T.card,
                      borderRadius: T.cardRadius,
                      border: Border.all(color: T.border),
                      boxShadow: T.cardShadow,
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < unplaced.length; i++)
                          Container(
                            decoration: BoxDecoration(
                              border: Border(
                                  top: BorderSide(
                                      color: i == 0
                                          ? Colors.transparent
                                          : T.borderSoft)),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(unplaced[i].name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w600,
                                                color: T.ink)),
                                        Text(
                                            '${unplaced[i].code} · ${count(unplaced[i].topicCount, 'topic')}',
                                            style: TextStyle(
                                                fontSize: 10, color: T.muted)),
                                      ],
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        _placeInNextWeek(unplaced[i]),
                                    child: Text('Put it in week ${_nextFreeWeek()}'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
                if (!loading) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      TextButton.icon(
                        onPressed: AppState.I.canEdit ? _addWeek : null,
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Add a week'),
                      ),
                      const SizedBox(width: 6),
                      TextButton.icon(
                        onPressed: AppState.I.canEdit ? _removeWeek : null,
                        icon: const Icon(Icons.remove, size: 16),
                        label: const Text('Remove the last week'),
                      ),
                    ],
                  ),
                  Text(
                      'The plan is $weeks weeks long. Adding a week makes room for another '
                      'module; removing the last one is refused while a module still runs in it.',
                      style: TextStyle(fontSize: 10.5, color: T.faint, height: 1.4)),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  int _nextFreeWeek() {
    for (var w = 1; w <= weeks; w++) {
      final s = plan[w];
      if (s == null || s.modules == 0) return w;
    }
    return weeks;
  }

  Future<void> _placeInNextWeek(Module m) async {
    await Dao.saveModuleWeeks(m.id, start: _nextFreeWeek());
    AppState.I.refresh();
    await _load();
  }

  Future<void> _planInOrder() async {
    final termId = AppState.I.currentTermId;
    if (termId == null) return;
    final placed = await Dao.planModulesInOrder(termId, weeks);
    AppState.I.refresh();
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(placed == 0
            ? 'Every module already has its week.'
            : 'Placed $placed ${placed == 1 ? 'module' : 'modules'} in order, one a week. Move any of them by opening its week.')));
  }

  Future<void> _addWeek() async {
    final termId = AppState.I.currentTermId;
    if (termId == null) return;
    await Dao.setPlanWeekCount(termId, weeks + 1);
    AppState.I.refresh();
    await _load();
  }

  /// Removing the last week is refused while a module still runs in it: the
  /// plan never silently drops a module that was placed there.
  Future<void> _removeWeek() async {
    final termId = AppState.I.currentTermId;
    if (termId == null || weeks <= 1) return;
    final mods = await Dao.modules_();
    final busy = [
      for (final m in mods)
        if ((m.weekEnd ?? m.weekStart ?? 0) >= weeks) m
    ];
    if (busy.isNotEmpty && mounted) {
      final names = busy.take(3).map((m) => m.name).join(', ');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'Week $weeks still holds ${busy.length == 1 ? 'a module' : 'modules'}: $names. Move ${busy.length == 1 ? 'it' : 'them'} first.')));
      return;
    }
    await Dao.setPlanWeekCount(termId, weeks - 1);
    AppState.I.refresh();
    await _load();
  }

  Widget _weekRow(int w) {
    final s = plan[w];
    final done = w < current;
    final now = w == current;
    final kind = kinds[w] ?? 'teaching';
    final name = names[w] ?? '';
    final bg = now ? T.indigo : (done ? T.greenSoft : T.indigoSoft);
    final fg = now ? Colors.white : (done ? T.green : T.indigo);
    return Container(
      decoration: BoxDecoration(
        color: now ? const Color(0xFFFDF7EC) : null,
        border: Border(top: BorderSide(color: w == 1 ? Colors.transparent : T.borderSoft)),
      ),
      child: InkWell(
        onTap: () => AppState.I.openWeek(w),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    color: bg, borderRadius: BorderRadius.circular(9)),
                child: Text('$w',
                    style: TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w700, color: fg)),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                              name.isNotEmpty
                                  ? 'Week $w · $name'
                                  : (s?.firstModule == null
                                      ? 'Week $w'
                                      : 'Week $w · ${s!.firstModule}'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: s?.firstModule == null ? T.muted : T.ink)),
                        ),
                        if (kind == 'exam')
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Pill('Exam week',
                                color: const Color(0xFFA9701F), bg: T.amberSoft, small: true),
                          ),
                        if (kind == 'holiday')
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Pill('Holiday', color: T.muted, bg: T.borderSoft, small: true),
                          ),
                      ],
                    ),
                    const SizedBox(height: 1),
                    Text(
                        s == null || s.modules == 0
                            ? 'No module'
                            : '${count(s.modules, 'module')} · ${count(s.topics, 'topic')} · ${count(s.questions, 'question')}',
                        style: TextStyle(fontSize: 10, color: T.muted)),
                  ],
                ),
              ),
              if (now)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Text('this week',
                      style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: T.indigoDeep)),
                ),
              Icon(Icons.chevron_right, size: 16, color: T.faint),
            ],
          ),
        ),
      ),
    );
  }
}
