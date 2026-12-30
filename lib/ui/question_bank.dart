import 'package:flutter/material.dart';

import 'add_to_exam.dart';
import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'practice.dart';
import 'study_paths.dart';
import '../bank_export.dart';
import '../slides_export.dart';
import 'import_export.dart';
import 'osce_list.dart';
import 'widgets.dart';
import 'system.dart';
import 'export_actions.dart';
import '../bank_export.dart' show bankHeaders, bankRows;
import '../print_view.dart';
import 'js_log.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'medq_dialog.dart';

class QuestionBankPage extends StatefulWidget {
  const QuestionBankPage({super.key});

  @override
  State<QuestionBankPage> createState() => _QuestionBankPageState();
}

class _QuestionBankPageState extends State<QuestionBankPage> {
  final _search = TextEditingController();
  List<Question>? rows;
  List<Module> modules = [];
  List<Topic> topics = [];
  QuestionFilter filter =
      AppState.I.bankFilter ?? QuestionFilter(query: AppState.I.search);
  final _scroll = ScrollController();
  final Set<int> selected = {};

  /// Which papers each listed question already sits in, named on the card.
  Map<int, List<(int, String, String)>> papersByQuestion = const {};
  int _tick = 0;

  /// 0 shows the questions, 1 shows practice inside the bank.
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _search.text = AppState.I.search;
    _tab = AppState.I.bankTab;
    _tick = AppState.I.tick;
    AppState.I.addListener(_onState);
    _load();
  }

  @override
  void dispose() {
    // The list keeps its place: the tab, the filters and the scroll offset go
    // back to the app state, and the next visit starts where this one stopped.
    AppState.I.bankFilter = filter;
    AppState.I.bankTab = _tab;
    if (_scroll.hasClients) AppState.I.bankScroll = _scroll.offset;
    AppState.I.removeListener(_onState);
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Put the list back where it was, after the rows have loaded and the list is
  /// tall enough to scroll that far.
  void _restoreScroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final want = AppState.I.bankScroll;
      if (want <= 0) return;
      final max = _scroll.position.maxScrollExtent;
      final at = want > max ? max : want;
      if ((_scroll.offset - at).abs() > 1) _scroll.jumpTo(at);
    });
  }

  void _onState() {
    if (AppState.I.tick != _tick) {
      _tick = AppState.I.tick;
      _load();
    }
  }

  int dueCount = 0;
  List<String> tagOptions = const [];

  Future<void> _load() async {
    modules = await Dao.modules_();
    dueCount = await Dao.dueCount();
    tagOptions = await Dao.allTags(termId: Dao.activeTermId);
    if (filter.moduleId != null) {
      topics = await Dao.topics(filter.moduleId!);
    } else {
      topics = [];
    }
    final list = await Dao.questions(filter);
    final papers = await Dao.examPapersFor([for (final q in list) q.id]);
    if (mounted) {
      setState(() {
        dueCount = dueCount;
        rows = list;
        papersByQuestion = papers;
        selected.removeWhere((id) => !list.any((q) => q.id == id));
      });
      _restoreScroll();
    }
  }

  void _setFilter(QuestionFilter f) {
    filter = f;
    AppState.I.search = f.query;
    AppState.I.bankFilter = f;
    _load();
  }

  Future<void> _pickFilter(String title, List<Widget> children) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title,
                style: TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w700, color: T.ink)),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _option(String label, bool active, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        margin: const EdgeInsets.only(bottom: 6),
        decoration: BoxDecoration(
          color: active ? T.indigoSoft : const Color(0xFFF7F8FC),
          borderRadius: BorderRadius.circular(9),
          border:
              Border.all(color: active ? const Color(0xFFC7CBF8) : T.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(label,
                  style: TextStyle(
                      fontSize: 13,
                      color: active ? T.indigo : T.inkSoft,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500)),
            ),
            if (active) Icon(Icons.check, size: 16, color: T.indigo),
          ],
        ),
      ),
    );
  }

  String get _bankScope {
    final parts = <String>[];
    if (filter.moduleId != null) {
      parts.add(modules
          .firstWhere((m) => m.id == filter.moduleId,
              orElse: () => modules.first)
          .name);
    }
    if (filter.topicId != null) parts.add('one topic');
    if (filter.type != null) parts.add(Pill.type(filter.type!).text);
    return parts.isEmpty ? 'All questions' : parts.join(' · ');
  }

  /// The list is loaded without options, so an export reloads each question
  /// with its options and answer before writing the file.
  Future<List<Question>> _fullQuestions(List<Question> rows) async {
    final out = <Question>[];
    for (final q in rows) {
      final full = await Dao.question(q.id);
      out.add(full ?? q);
    }
    return out;
  }

  Future<Map<int, String>> _objectives() async {
    try {
      return await objectiveTexts();
    } catch (_) {
      return const {};
    }
  }

  void _say(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _exportBankExcel() async {
    final qs = rows == null ? null : await _fullQuestions(rows!);
    if (qs == null || qs.isEmpty) return;
    final where = await exportBankExcel(qs,
        fileName: 'MedQ question bank.xlsx', objectives: await _objectives());
    _say('Excel saved to $where');
  }

  Future<void> _exportBankPdf() async {
    jsLog('start web=$kIsWeb');
    final qs = rows == null ? null : await _fullQuestions(rows!);
    jsLog('loaded ${qs?.length}');
    if (qs == null || qs.isEmpty) return;
    if (kIsWeb) {
      jsLog('print view: start');
      final where = await openPrintView('Question bank', _bankScope,
          bankHeaders, bankRows(qs, objectives: await _objectives()));
      jsLog('print view: opened $where');
      _say(
          'Opened the print view in $where - save it as PDF from the print dialog.');
      return;
    }
    final where = await exportBankPdf(qs,
        fileName: 'MedQ question bank.pdf',
        subtitle: _bankScope,
        objectives: await _objectives());
    _say('PDF saved to $where');
  }

  Future<void> _exportBankWord() async {
    final qs = rows == null ? null : await _fullQuestions(rows!);
    if (qs == null || qs.isEmpty) return;
    final where = await exportBankWord(qs,
        fileName: 'MedQ question bank.docx',
        subtitle: _bankScope,
        objectives: await _objectives());
    _say('Word saved to $where');
  }

  Future<void> _bankTemplate() async {
    final where = await saveQuestionTemplate();
    _say('Template saved to $where');
  }

  @override
  Widget build(BuildContext context) {
    final list = rows;
    if (_tab == 2) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              title: 'OSCE stations',
              subtitle: 'Every station of the semester, by module and topic',
              tabs: const ['Questions', 'Practice', 'OSCE'],
              tabIndex: _tab,
              onTabChanged: (i) => setState(() => _tab = i),
            ),
            AppCard(child: OsceStationList()),
          ],
        ),
      );
    }
    if (_tab == 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: TabRow(
              tabs: const ['Questions', 'Practice', 'OSCE'],
              index: _tab,
              onChanged: (i) => setState(() => _tab = i),
            ),
          ),
          const Expanded(child: PracticePage()),
        ],
      );
    }
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            key: const PageStorageKey('bank-scroll'),
            controller: _scroll,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: 'Questions',
                  tabs: const ['Questions', 'Practice', 'OSCE'],
                  tabIndex: _tab,
                  onTabChanged: (i) => setState(() => _tab = i),
                  subtitle: list == null
                      ? 'Loading...'
                      : '${formatCount(list.length)} questions shown${filter.activeCount > 0 ? ' · ${filter.activeCount} filters' : ''}',
                  actions: [
                    ExcelActions(
                      onTemplate: _bankTemplate,
                      onImport: () => AppState.I.go(5),
                      onExport: (rows == null || rows!.isEmpty)
                          ? null
                          : _exportBankExcel,
                    ),
                    PdfAction(
                        onPressed: (rows == null || rows!.isEmpty)
                            ? null
                            : _exportBankPdf),
                  ],
                  menu: [
                    PageMenuItem(
                        'Word document',
                        Icons.description_outlined,
                        (rows == null || rows!.isEmpty)
                            ? () {}
                            : _exportBankWord),
                    PageMenuItem(
                      'PowerPoint slides',
                      Icons.slideshow_outlined,
                      (list == null || list!.isEmpty)
                          ? () {}
                          : () async {
                              final where = await exportQuestionsToSlides(
                                list!.take(60).toList(),
                                fileName:
                                    'MedQ slides ${list!.length} questions.pptx',
                                header: [
                                  'Question bank',
                                  '${list!.length} questions shown${filter.activeCount > 0 ? ' · ${filter.activeCount} filters' : ''}',
                                ],
                              );
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                      content: Text('Slides saved to $where')));
                            },
                    ),
                    PageMenuItem(
                      'Browse & try',
                      Icons.play_circle_outline_rounded,
                      () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => const TryPage())),
                    ),
                    PageMenuItem(
                      dueCount > 0 ? 'Review due ($dueCount)' : 'Review due',
                      Icons.event_repeat_rounded,
                      () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => const TryPage(onlyDue: true))),
                    ),
                    PageMenuItem(
                      'Simulate exam',
                      Icons.timer_outlined,
                      () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => const SimulationPage())),
                    ),
                  ],
                ),
                AppCard(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SearchField(
                            controller: _search,
                            hint: 'Search question text, code or explanation',
                            width: 320,
                            onChanged: (v) =>
                                _setFilter(filter.copyWith(query: v)),
                          ),
                          FilterButton(
                            label: filter.moduleId == null
                                ? 'Module'
                                : modules
                                    .firstWhere((m) => m.id == filter.moduleId,
                                        orElse: () => modules.first)
                                    .code,
                            active: filter.moduleId != null,
                            onTap: () => _pickFilter('Filter by module', [
                              _option('All modules', filter.moduleId == null,
                                  () {
                                Navigator.pop(context);
                                _setFilter(filter.copyWith(
                                    clearModule: true, clearTopic: true));
                              }),
                              for (final m in modules)
                                _option(m.name, filter.moduleId == m.id, () {
                                  Navigator.pop(context);
                                  _setFilter(filter.copyWith(
                                      moduleId: m.id, clearTopic: true));
                                }),
                            ]),
                          ),
                          FilterButton(
                            label: filter.topicId == null
                                ? 'Topic'
                                : topics
                                    .firstWhere((t) => t.id == filter.topicId,
                                        orElse: () => topics.first)
                                    .name,
                            active: filter.topicId != null,
                            onTap: () {
                              if (filter.moduleId == null) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                        content: Text(
                                            'Pick a module first to filter by topic.')));
                                return;
                              }
                              _pickFilter('Filter by topic', [
                                _option('All topics', filter.topicId == null,
                                    () {
                                  Navigator.pop(context);
                                  _setFilter(filter.copyWith(clearTopic: true));
                                }),
                                for (final t in topics)
                                  _option(t.name, filter.topicId == t.id, () {
                                    Navigator.pop(context);
                                    _setFilter(filter.copyWith(topicId: t.id));
                                  }),
                              ]);
                            },
                          ),
                          FilterButton(
                            label: filter.type == null
                                ? 'Type'
                                : Pill.type(filter.type!).text,
                            active: filter.type != null,
                            onTap: () =>
                                _pickFilter('Filter by question type', [
                              _option('All types', filter.type == null, () {
                                Navigator.pop(context);
                                _setFilter(filter.copyWith(clearType: true));
                              }),
                              for (final t in [
                                'mcq',
                                'tf',
                                'essay',
                                'case',
                                'osce'
                              ])
                                _option(Pill.type(t).text, filter.type == t,
                                    () {
                                  Navigator.pop(context);
                                  _setFilter(filter.copyWith(type: t));
                                }),
                            ]),
                          ),
                          FilterButton(
                            label: filter.difficulty == null
                                ? 'Difficulty'
                                : filter.difficulty!,
                            active: filter.difficulty != null,
                            onTap: () => _pickFilter('Filter by difficulty', [
                              _option('All levels', filter.difficulty == null,
                                  () {
                                Navigator.pop(context);
                                _setFilter(
                                    filter.copyWith(clearDifficulty: true));
                              }),
                              for (final d in ['easy', 'medium', 'hard'])
                                _option(d, filter.difficulty == d, () {
                                  Navigator.pop(context);
                                  _setFilter(filter.copyWith(difficulty: d));
                                }),
                            ]),
                          ),
                          FilterButton(
                            label:
                                filter.bloom == null ? 'Bloom' : filter.bloom!,
                            active: filter.bloom != null,
                            onTap: () => _pickFilter('Filter by Bloom level', [
                              _option('All levels', filter.bloom == null, () {
                                Navigator.pop(context);
                                _setFilter(filter.copyWith(clearBloom: true));
                              }),
                              for (final b in [
                                'Remember',
                                'Understand',
                                'Apply',
                                'Analyze',
                                'Evaluate',
                                'Create'
                              ])
                                _option(b, filter.bloom == b, () {
                                  Navigator.pop(context);
                                  _setFilter(filter.copyWith(bloom: b));
                                }),
                            ]),
                          ),
                          FilterButton(
                            label: filter.tag == null ? 'Tag' : filter.tag!,
                            active: filter.tag != null,
                            icon: Icons.label_outline,
                            onTap: () => _pickFilter('Filter by tag', [
                              _option('All tags', filter.tag == null, () {
                                Navigator.pop(context);
                                _setFilter(filter.copyWith(clearTag: true));
                              }),
                              if (tagOptions.isEmpty)
                                const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: Text(
                                      'No tags yet. Add tags in the question editor.',
                                      style: TextStyle(fontSize: 12.5)),
                                ),
                              for (final t in tagOptions)
                                _option(t, filter.tag == t, () {
                                  Navigator.pop(context);
                                  _setFilter(filter.copyWith(tag: t));
                                }),
                            ]),
                          ),
                          FilterButton(
                            label: 'Never used',
                            active: filter.onlyUnused,
                            icon: Icons.filter_alt_outlined,
                            onTap: () => _setFilter(filter.copyWith(
                                onlyUnused: !filter.onlyUnused)),
                          ),
                          FilterButton(
                            label: 'No explanation',
                            active: filter.onlyMissingExplanation,
                            icon: Icons.error_outline,
                            onTap: () => _setFilter(filter.copyWith(
                                onlyMissingExplanation:
                                    !filter.onlyMissingExplanation)),
                          ),
                          if (filter.activeCount > 0)
                            TextButton(
                              onPressed: () =>
                                  _setFilter(const QuestionFilter()),
                              child: const Text('Clear'),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (selected.isNotEmpty) _bulkBar(),
                      const Divider(height: 18),
                      if (list == null)
                        const Padding(
                            padding: EdgeInsets.symmetric(vertical: 40),
                            child: Center(child: CircularProgressIndicator()))
                      else if (list.isEmpty)
                        const EmptyState(
                          icon: Icons.search_off_rounded,
                          title: 'No questions match',
                          message:
                              'Try a different search or clear the filters.',
                        )
                      else
                        LayoutBuilder(builder: (context, c) {
                          final wide = c.maxWidth >= 600;
                          if (!wide) {
                            return Column(children: [
                              for (final q in list) _mobileRow(q)
                            ]);
                          }
                          return Column(
                            children: [
                              _headerRow(),
                              for (final q in list) _desktopRow(q),
                            ],
                          );
                        }),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (AppState.I.canEdit)
          PrimaryBar(
            child: PrimaryAction(
              label: 'New question',
              icon: Icons.add,
              onTap: () => AppState.I.newQuestion(),
            ),
          ),
      ],
    );
  }

  Widget _bulkBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
          color: T.indigoSoft, borderRadius: BorderRadius.circular(10)),
      // A Wrap, not a Row: with the actions this bar carries now it would run
      // off the edge of a phone, and every action has to stay reachable.
      child: Wrap(
        spacing: 6,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Text('${selected.length} selected',
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: T.indigo)),
          ),
          // The one he was looking for: the selected questions go into an
          // exam or a mock exam, an existing paper or a new one.
          TextButton.icon(
            onPressed: _addSelectedToExam,
            icon: const Icon(Icons.playlist_add, size: 16),
            label: const Text('Add to an exam'),
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
          ),
          TextButton(
              onPressed: () => _changeModule(),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              child: const Text('Change module')),
          TextButton(
              onPressed: () => _changeModule(copy: true),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              child: const Text('Copy to topic')),
          TextButton(
            onPressed: () => _confirmDelete(selected.length, () async {
              await Dao.deleteQuestions(selected.toList());
              selected.clear();
              AppState.I.refresh();
              await _load();
            }),
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            child: Text('Delete', style: TextStyle(color: T.red)),
          ),
          TextButton(
              onPressed: () => setState(() => selected.clear()),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              child: const Text('Clear selection')),
        ],
      ),
    );
  }

  /// The selected questions go into a paper. The list reloads after, so the
  /// mark on each question appears at once instead of on the next visit.
  Future<void> _addSelectedToExam() async {
    final ids = selected.toList();
    final picked = [
      for (final q in rows ?? const <Question>[])
        if (ids.contains(q.id)) q
    ];
    if (picked.isEmpty) return;
    final added = await addQuestionsToExamSheet(context, picked);
    if (!mounted) return;
    if (added) {
      setState(() => selected.clear());
      AppState.I.refresh();
      await _load();
    }
  }

  Future<void> _confirmDelete(int count, Future<void> Function() run) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: Text(
            count == 1 ? 'Delete this question?' : 'Delete $count questions?',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: const Text(
            'The question and its answers are removed for good. This cannot be undone.',
            style: TextStyle(fontSize: 13)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Delete', style: TextStyle(color: T.red))),
        ],
      ),
    );
    if (ok == true) await run();
  }

  Future<void> _deleteOne(Question q) => _confirmDelete(1, () async {
        await Dao.deleteQuestions([q.id]);
        selected.remove(q.id);
        AppState.I.refresh();
        await _load();
      });

  Future<void> _changeModule({bool copy = false}) async {
    int? moduleId;
    int? topicId;
    List<Topic> localTopics = [];
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => MedqAlertDialog(
          title: Text(
              copy ? 'Copy selected questions' : 'Move selected questions',
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: moduleId,
                  decoration: const InputDecoration(hintText: 'Module'),
                  items: [
                    for (final m in modules)
                      DropdownMenuItem(value: m.id, child: Text(m.name))
                  ],
                  onChanged: (v) async {
                    moduleId = v;
                    localTopics = v == null ? [] : await Dao.topics(v);
                    topicId = null;
                    setLocal(() {});
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: topicId,
                  decoration:
                      const InputDecoration(hintText: 'Topic (optional)'),
                  items: [
                    for (final t in localTopics)
                      DropdownMenuItem(value: t.id, child: Text(t.name))
                  ],
                  onChanged: (v) => setLocal(() => topicId = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (moduleId == null) return;
                if (copy) {
                  await Dao.copyQuestions(selected.toList(),
                      moduleId: moduleId!, topicId: topicId);
                } else {
                  await Dao.bulkSetModule(selected.toList(), moduleId!,
                      topicId: topicId);
                }
                if (ctx.mounted) Navigator.pop(ctx);
                selected.clear();
                AppState.I.refresh();
                await _load();
              },
              child: Text(copy ? 'Copy' : 'Move'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _headerRow() {
    final style = TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        color: T.muted,
        letterSpacing: 0.4);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Checkbox(
              value:
                  selected.isNotEmpty && selected.length == (rows?.length ?? 0),
              onChanged: (v) {
                setState(() {
                  selected.clear();
                  if (v == true) selected.addAll((rows ?? []).map((q) => q.id));
                });
              },
            ),
          ),
          SizedBox(width: 78, child: Text('CODE', style: style)),
          Expanded(flex: 5, child: Text('QUESTION', style: style)),
          Expanded(flex: 2, child: Text('MODULE', style: style)),
          SizedBox(width: 96, child: Text('TYPE', style: style)),
          SizedBox(width: 80, child: Text('LEVEL', style: style)),
          SizedBox(width: 54, child: Text('USED', style: style)),
          const SizedBox(width: 34),
        ],
      ),
    );
  }

  Widget _desktopRow(Question q) {
    final sel = selected.contains(q.id);
    final inPaper = (papersByQuestion[q.id] ?? const []).isNotEmpty;
    final frame = questionFrame(inPaper: inPaper, selected: sel);
    return InkWell(
      onTap: () => AppState.I.openQuestion(q.id),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(
            // A table row has no card to frame, so the paper it sits in is a
            // copper edge down its left side and its name under the question.
            color: frame.fill,
            border: Border(
                left: inPaper
                    ? BorderSide(color: frame.border, width: 2)
                    : BorderSide.none,
                bottom: BorderSide(color: T.borderSoft))),
        child: Row(
          children: [
            SizedBox(
              width: 34,
              child: Checkbox(
                value: sel,
                onChanged: (v) => setState(() {
                  if (v == true) {
                    selected.add(q.id);
                  } else {
                    selected.remove(q.id);
                  }
                }),
              ),
            ),
            SizedBox(
              width: 78,
              child: Text(q.code ?? '—',
                  style: TextStyle(
                      fontSize: 10.5,
                      color: T.faint,
                      fontWeight: FontWeight.w600)),
            ),
            Expanded(
              flex: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(questionSnippet(q),
                      style: TextStyle(
                          fontSize: 12.8, color: T.ink, height: 1.35)),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      if (!q.hasExplanation)
                        Padding(
                          padding: EdgeInsets.only(right: 6),
                          child: Pill('No explanation',
                              color: T.amber, bg: T.amberSoft, small: true),
                        ),
                      if (q.textAr != null && q.textAr!.isNotEmpty)
                        Padding(
                          padding: EdgeInsets.only(right: 6),
                          child: Pill('AR',
                              color: T.teal, bg: T.tealSoft, small: true),
                        ),
                      if (inPaper)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: Text(paperMark(papersByQuestion[q.id]!),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  color: T.indigoDeep)),
                        ),
                      Text(
                          '${q.marks.toStringAsFixed(q.marks % 1 == 0 ? 0 : 1)} mark${q.marks == 1 ? '' : 's'}',
                          style: TextStyle(fontSize: 10.5, color: T.faint)),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(q.moduleCode ?? '—',
                  style: TextStyle(
                      fontSize: 11.5,
                      color: T.muted,
                      fontWeight: FontWeight.w600)),
            ),
            SizedBox(
                width: 96,
                child: Align(
                    alignment: Alignment.centerLeft, child: Pill.type(q.type))),
            SizedBox(width: 80, child: DiffDot(q.difficulty)),
            SizedBox(
              width: 54,
              child: Text(q.usedCount == 0 ? 'New' : '${q.usedCount}x',
                  style: TextStyle(
                      fontSize: 11,
                      color: q.usedCount == 0 ? T.faint : T.inkSoft,
                      fontWeight: FontWeight.w600)),
            ),
            SizedBox(
              width: 68,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: 'Delete question',
                    onPressed: () => _deleteOne(q),
                    icon: Icon(Icons.delete_outline, size: 17, color: T.faint),
                    visualDensity: VisualDensity.compact,
                  ),
                  IconButton(
                    onPressed: () => AppState.I.openQuestion(q.id),
                    icon: Icon(Icons.chevron_right, size: 17, color: T.faint),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mobileRow(Question q) {
    final sel = selected.contains(q.id);
    final inPaper = (papersByQuestion[q.id] ?? const []).isNotEmpty;
    final frame = questionFrame(inPaper: inPaper, selected: sel);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: frame.fill ?? const Color(0xFFFCFCFE),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: frame.border, width: frame.width),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Pill.type(q.type),
              const SizedBox(width: 8),
              if (q.code != null)
                Text(q.code!,
                    style: TextStyle(
                        fontSize: 10.5,
                        color: T.faint,
                        fontWeight: FontWeight.w600)),
              const Spacer(),
              Checkbox(
                value: sel,
                onChanged: (v) => setState(() {
                  if (v == true) {
                    selected.add(q.id);
                  } else {
                    selected.remove(q.id);
                  }
                }),
              ),
            ],
          ),
          const SizedBox(height: 6),
          InkWell(
            onTap: () => AppState.I.openQuestion(q.id),
            child: Text(questionSnippet(q),
                style: TextStyle(fontSize: 13, color: T.ink, height: 1.4)),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              DiffDot(q.difficulty),
              const SizedBox(width: 10),
              Text(q.usedCount == 0 ? 'Never used' : 'Used ${q.usedCount}x',
                  style: TextStyle(fontSize: 11, color: T.faint)),
              const Spacer(),
              // The papers this question is already in, named on the question
              // itself, so he can see at a glance where it has been used.
              if ((papersByQuestion[q.id] ?? const []).isNotEmpty)
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: Text(
                      paperMark(papersByQuestion[q.id]!),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: T.indigoDeep),
                    ),
                  ),
                ),
              if (!q.hasExplanation)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Pill('No explanation',
                      color: T.amber, bg: T.amberSoft, small: true),
                ),
              // Card actions always sit bottom-right, in the same order.
              CardAction(Icons.playlist_add,
                  tooltip: 'Add to an exam',
                  onTap: () async {
                    final added = await addQuestionToExamSheet(context, q);
                    if (added && mounted) await _load();
                  }),
              CardAction(Icons.edit_outlined,
                  tooltip: 'Edit question', onTap: () => AppState.I.openQuestion(q.id)),
              CardAction(Icons.delete_outline,
                  tooltip: 'Delete question', danger: true, onTap: () => _deleteOne(q)),
            ],
          ),
        ],
      ),
    );
  }
}
