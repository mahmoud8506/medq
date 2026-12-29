import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'system.dart';
import 'widgets.dart';

/// One module's topics: the second step of Modules > Topics > Questions.
/// Every topic shows its question count and opens its own question list; the
/// chapter it holds is one tap away beside it.
class ModuleTopicsPage extends StatefulWidget {
  final int moduleId;
  const ModuleTopicsPage({super.key, required this.moduleId});

  @override
  State<ModuleTopicsPage> createState() => _ModuleTopicsPageState();
}

class _ModuleTopicsPageState extends State<ModuleTopicsPage> {
  Module? module;
  List<Topic>? topics;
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
    final list = await Dao.topics(widget.moduleId);
    final mods = await Dao.modules_();
    final i = mods.indexWhere((m) => m.id == widget.moduleId);
    if (!mounted) return;
    // The phone's app bar reads the module's name while its topics are open.
    AppState.I.moduleTopicsName = i < 0 ? null : mods[i].name;
    setState(() {
      topics = list;
      module = i < 0 ? null : mods[i];
    });
  }

  @override
  Widget build(BuildContext context) {
    final m = module;
    final list = topics;
    final questions =
        list == null ? 0 : list.fold<int>(0, (a, t) => a + t.questionCount);
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            key: const PageStorageKey('module-topics-scroll'),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: m?.name ?? 'Module',
                  subtitle: m == null
                      ? null
                      : '${m.code} · ${count(list?.length ?? 0, 'topic')} · ${count(questions, 'question')}',
                  actions: [
                    if (m != null)
                      ActionTile(Icons.menu_book_outlined,
                          tooltip: 'Read the book',
                          onTap: () => AppState.I.openBook(m.id)),
                    if (m != null && AppState.I.canEdit)
                      ActionTile(Icons.edit_outlined,
                          tooltip: 'Edit module',
                          onTap: () => AppState.I.openModule(m.id)),
                  ],
                ),
                if (list == null)
                  const Padding(
                      padding: EdgeInsets.only(top: 60),
                      child: Center(child: CircularProgressIndicator()))
                else if (list.isEmpty)
                  AppCard(
                    child: EmptyState(
                      icon: Icons.account_tree_outlined,
                      title: 'No topics yet',
                      message:
                          'A module is taught in topics, and every topic holds its own questions. '
                          'Add the first one in the module.',
                      action: OutlinedButton.icon(
                        onPressed: m == null
                            ? null
                            : () => AppState.I.openModule(m.id),
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Add a topic'),
                      ),
                    ),
                  )
                else ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(2, 4, 2, 8),
                    child: Text('TOPICS IN THIS MODULE',
                        style: TextStyle(
                            fontSize: 10.5,
                            letterSpacing: 1.2,
                            fontWeight: FontWeight.w700,
                            color: T.muted)),
                  ),
                  for (var i = 0; i < list.length; i++)
                    _topicCard(list[i], i, m),
                ],
              ],
            ),
          ),
        ),
        if (AppState.I.canEdit && m != null)
          PrimaryBar(
            child: PrimaryAction(
              label: 'New question in this module',
              icon: Icons.add,
              onTap: () => AppState.I.newQuestion(moduleId: m.id),
            ),
          ),
      ],
    );
  }

  Widget _topicCard(Topic t, int index, Module? m) {
    final color = m == null ? T.indigo : _hex(m.color);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: Text('${index + 1}',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: color)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: InkWell(
                onTap: () => AppState.I.openTopicQuestions(t.id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: T.ink,
                              height: 1.3)),
                      const SizedBox(height: 3),
                      Text(count(t.questionCount, 'question'),
                          style:
                              TextStyle(fontSize: 11.5, color: T.muted)),
                    ],
                  ),
                ),
              ),
            ),
            TextButton(
              onPressed: () => AppState.I.openTopic(t.id),
              child: const Text('Read'),
            ),
            Icon(Icons.chevron_right, size: 18, color: T.faint),
            const SizedBox(width: 4),
          ],
        ),
      ),
    );
  }
}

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
