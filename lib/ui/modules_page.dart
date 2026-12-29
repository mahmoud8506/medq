import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import 'widgets.dart';
import 'system.dart';
import 'medq_dialog.dart';

class ModulesPage extends StatefulWidget {
  const ModulesPage({super.key});

  @override
  State<ModulesPage> createState() => _ModulesPageState();
}

class _ModulesPageState extends State<ModulesPage> {
  List<Module>? modules;
  bool _searching = false;
  final _search = TextEditingController();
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
    _search.dispose();
    super.dispose();
  }

  void _onState() {
    if (AppState.I.tick != _tick) {
      _tick = AppState.I.tick;
      _load();
    }
  }

  Future<void> _load() async {
    final list = await Dao.modules_(query: _search.text);
    if (mounted) setState(() => modules = list);
  }

  @override
  Widget build(BuildContext context) {
    final list = modules;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            key: const PageStorageKey('modules-scroll'),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: 'Modules',
                  subtitle:
                      'Each module opens on its topics, and each topic on its questions',
                  actions: [
                    ActionTile(
                      _searching
                          ? Icons.search_off_rounded
                          : Icons.search_rounded,
                      tooltip: _searching ? 'Hide search' : 'Search modules',
                      active: _searching,
                      onTap: () => setState(() => _searching = !_searching),
                    ),
                  ],
                ),
                if (_searching)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: SearchField(
                      controller: _search,
                      hint: 'Search modules',
                      width: 340,
                      onChanged: (_) => _load(),
                    ),
                  ),
                if (list == null)
                  const Padding(
                      padding: EdgeInsets.only(top: 60),
                      child: Center(child: CircularProgressIndicator()))
                else if (list.isEmpty)
                  AppCard(
                    child: EmptyState(
                      icon: Icons.layers_outlined,
                      title: 'No modules yet',
                      message:
                          'Create your first module, then add topics and questions to it.',
                      action: OutlinedButton.icon(
                        onPressed: () => AppState.I.newModule(),
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('New module'),
                      ),
                    ),
                  )
                else
                  LayoutBuilder(builder: (context, c) {
                    final wide = c.maxWidth >= 600;
                    final gap = 14.0;
                    final w = wide ? (c.maxWidth - gap) / 2 : c.maxWidth;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final m in list)
                          SizedBox(width: w, child: _moduleCard(m)),
                      ],
                    );
                  }),
              ],
            ),
          ),
        ),
        if (AppState.I.canEdit)
          PrimaryBar(
            child: PrimaryAction(
              label: 'New module',
              icon: Icons.add,
              onTap: () => AppState.I.newModule(),
            ),
          ),
      ],
    );
  }

  Future<void> _deleteModule(Module m) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: const Text('Delete this module?'),
        content: Text('\u201c${m.name}\u201d and its topics and questions go to the trash. '
            'Questions can still be brought back from the trash.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (yes != true) return;
    await Dao.deleteModule(m.id);
    AppState.I.refresh();
    await _load();
  }

  Widget _moduleCard(Module m) {
    final color = _hex(m.color);
    return InkWell(
      // A module opens on its topics: Modules > Topics > Questions is the
      // path, and the editor is one pencil away.
      onTap: () => AppState.I.openModuleTopics(m.id),
      borderRadius: T.cardRadius,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: T.cardRadius,
          border: Border.all(color: T.border),
          boxShadow: T.cardShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(7)),
                  child: Text(m.code,
                      style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: color,
                          letterSpacing: 0.3)),
                ),
                const Spacer(),
                Text(count(m.questionCount, 'question'),
                    style: TextStyle(fontSize: 11.5, color: T.muted)),
                const SizedBox(width: 6),
                Icon(Icons.chevron_right, size: 18, color: T.faint),
              ],
            ),
            const SizedBox(height: 10),
            Text(m.name,
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: T.ink,
                    letterSpacing: -0.2)),
            if ((m.description ?? '').isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(m.description!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style:
                      TextStyle(fontSize: 12.5, color: T.muted, height: 1.45)),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                _miniStat(
                    Icons.account_tree_outlined, count(m.topicCount, 'topic')),
                const SizedBox(width: 14),
                _miniStat(Icons.folder_outlined, count(m.materialCount, 'file')),
                const Spacer(),
                Text('${(m.coverage * 100).round()}% explained',
                    style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: m.coverage >= 0.8
                            ? T.green
                            : (m.coverage >= 0.5 ? T.amber : T.red))),
              ],
            ),
            const SizedBox(height: 8),
            CoverageBar(m.coverage, color: color),
            const SizedBox(height: 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                CardAction(Icons.account_tree_outlined,
                    tooltip: 'Topics and questions',
                    onTap: () => AppState.I.openModuleTopics(m.id)),
                CardAction(Icons.edit_outlined,
                    tooltip: 'Edit module', onTap: () => AppState.I.openModule(m.id)),
                if (AppState.I.canEdit)
                  CardAction(Icons.delete_outline,
                      tooltip: 'Delete module', danger: true, onTap: () => _deleteModule(m)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _miniStat(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 13, color: T.faint),
        const SizedBox(width: 4),
        Text(text, style: TextStyle(fontSize: 11.5, color: T.muted)),
      ],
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
