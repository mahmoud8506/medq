import 'save_file.dart';
import 'package:file_picker/file_picker.dart';
import 'dart:typed_data';
import 'dart:convert';
import 'package:flutter/material.dart';

import '../db/dao.dart';
import '../models.dart';
import '../page_bar.dart';
import '../state.dart';
import '../theme.dart';
import 'dashboard.dart';
import 'home_page.dart';
import 'books_page.dart';
import 'exam_builder.dart';
import 'exam_paper.dart';
import 'book_page.dart';
import 'book_search_page.dart';
import 'search_all_page.dart';
import 'review_plan_page.dart';
import 'share_page.dart';
import 'weekly_report_page.dart';
import 'module_editor.dart';
import 'modules_page.dart';
import 'module_topics_page.dart';
import 'topic_hub_page.dart';
import 'week_page.dart';
import 'weeks_plan_page.dart';
import 'topic_questions_page.dart';
import 'import_export.dart';
import 'placeholders.dart';
import 'semester_page.dart';
import 'semesters_page.dart';
import 'practice.dart';
import 'lesson_page.dart';
import 'teaching_schedule.dart';
import 'term_page.dart';
import 'question_bank.dart';
import 'question_editor.dart';
import 'groups.dart';
import 'chapter_page.dart';
import 'users_page.dart';
import 'widgets.dart';
import 'system.dart';
import 'medq_dialog.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  Stats? stats;

  /// The menu across the top of a tablet or a desktop screen: which of its two
  /// sections is open, if either. One at a time, and it closes itself as soon
  /// as something is picked.
  String? _openSection;

  /// The side menu, full width or the icon rail. Kept in the code, not used:
  /// the menu on a wide screen is the accordion above the page.
  // ignore: unused_field
  bool? _rail;
  static const _railKey = 'side_rail';

  @override
  void initState() {
    super.initState();
    AppState.I.addListener(_onState);
    _load();
    _loadRail();
  }

  Future<void> _loadRail() async {
    final v = await Dao.setting(_railKey);
    if (!mounted) return;
    setState(() {
      _rail = v == 'rail' ? true : (v == 'full' ? false : null);
    });
  }

  /// His own choice wins from now on, and it is remembered across restarts.
  Future<void> _setRail(bool rail) async {
    setState(() => _rail = rail);
    await Dao.setSetting(_railKey, rail ? 'rail' : 'full');
  }

  @override
  void dispose() {
    AppState.I.removeListener(_onState);
    super.dispose();
  }

  int _seenTick = 0;

  void _onState() {
    if (!mounted) return;
    setState(() {});
    if (AppState.I.tick != _seenTick) {
      _seenTick = AppState.I.tick;
      _load();
    }
  }

  bool _loading = false;

  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    try {
      final s = await Dao.stats();
      if (mounted) setState(() => stats = s);
    } finally {
      _loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.I;
    return AnimatedBuilder(
      animation: s,
      builder: (context, _) {
        return LayoutBuilder(builder: (context, c) {
          final wide = c.maxWidth >= 600;
          // A tablet keeps the menu as a rail of icons so the page has the
          // width; a desktop has room for the full menu. His own choice, once
          // he makes one, is used instead.
          final page = _buildPage();
          if (!wide) {
            // The phone's own back button steps back inside MedQ instead of
            // closing the app: editor, then topic page, then the term page.
            return PopScope(
              canPop: !s.inEditor,
              onPopInvokedWithResult: (didPop, result) {
                if (!didPop) s.back();
              },
              child: Scaffold(
                backgroundColor: T.canvas,
                appBar: _mobileBar(context),
                // Phone pages keep a wider side margin so cards and text blocks
                // never run edge to edge on a narrow screen.
                body: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: page,
                  ),
                ),
                // The book reader carries its own bar (Contents, Bookmark,
                // Text size, Night), so the app's own nav steps aside there.
                bottomNavigationBar:
                    AppState.I.topicPageId != null ? null : _mobileNav(),
              ),
            );
          }
          return Scaffold(
            backgroundColor: T.canvas,
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The menu is a strip across the top, so the page underneath
                // keeps the whole width instead of losing a column to it.
                _menuStrip(context),
                Expanded(
                  child: Stack(
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _topBar(),
                          Expanded(child: page),
                        ],
                      ),
                      // A touch anywhere off the strip folds the open section
                      // shut, so it never sits over the page waiting.
                      if (_openSection != null)
                        Positioned.fill(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => setState(() => _openSection = null),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        });
      },
    );
  }

  Widget _buildPage() {
    final s = AppState.I;
    // An editor always wins over the page it was opened from: the topic page,
    // the module list and the term page stay underneath so back returns there.
    if (s.questionEditorId != null) {
      return QuestionEditorPage(
          questionId: s.questionEditorId == 0 ? null : s.questionEditorId);
    }
    if (s.moduleEditorId != null) {
      return ModuleEditorPage(
          moduleId: s.moduleEditorId == 0 ? null : s.moduleEditorId);
    }
    if (s.paperExamId != null) {
      return ExamPaperPage(examId: s.paperExamId!);
    }
    if (s.examEditorId != null) {
      return ExamBuilderPage(
          examId: s.examEditorId == 0 ? null : s.examEditorId);
    }
    // A chapter opens over its book, so it is checked before it: the book
    // stays set underneath and back returns to it.
    if (s.topicPageId != null) {
      return ChapterPage(topicId: s.topicPageId!);
    }
    // The week, and the topic hub opened from it: the week is the spine, and
    // the topic is where its chapter, files, questions, specification and
    // blueprint all meet.
    if (s.topicHubId != null) {
      return TopicHubPage(topicId: s.topicHubId!);
    }
    if (s.weekPageNo != null) {
      return WeekPage(week: s.weekPageNo!);
    }
    // Modules > Topics > Questions: each step is its own page, and the step
    // under it stays set, so back walks the path one level at a time.
    if (s.topicQuestionsId != null) {
      return TopicQuestionsPage(topicId: s.topicQuestionsId!);
    }
    if (s.moduleTopicsId != null) {
      return ModuleTopicsPage(moduleId: s.moduleTopicsId!);
    }
    // The book's search sits over the book, so a chapter opened from it comes
    // back to the same search.
    if (s.searchModuleId != null) {
      return BookSearchPage(moduleId: s.searchModuleId!);
    }
    if (s.bookModuleId != null) {
      return BookPage(moduleId: s.bookModuleId!);
    }
    if (s.lessonSession != null) {
      return LessonPage(session: s.lessonSession!);
    }
    return switch (s.nav) {
      0 => const HomePage(),
      20 => const BooksPage(),
      21 => const DashboardPage(),
      22 => const WeeksPlanPage(),
      1 => const ModulesPage(),
      2 => const QuestionBankPage(),
      3 => const PracticePage(),
      4 => const ExamsPage(),
      5 => const ImportExportPage(),
      6 => const MaterialsPage(),
      7 => const SettingsPage(),
      8 => const UsersPage(),
      9 => const GroupsPage(),
      12 => const TermPage(planOnly: true),
      13 => const SemestersPage(),
      14 => const SemesterPage(),
      15 => const TeachingSchedulePage(),
      16 => const SearchAllPage(),
      17 => const ReviewPlanPage(),
      18 => const SharePage(),
      19 => const WeeklyReportPage(),
      _ => const MorePage(),
    };
  }

  // ---------------------------------------------------------------- sidebar

  // ignore: unused_element
  Widget _sidebar({required bool rail, required VoidCallback onToggle}) {
    final s = AppState.I;
    final counts = {
      'modules': stats?.modules,
      'questions': stats?.questions,
      'exams': stats?.exams,
      'materials': stats?.materials,
    };
    return Container(
      width: rail ? 68 : 236,
      decoration: BoxDecoration(
        gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [T.sidebarTop, T.sidebarBottom]),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(rail ? 0 : 18, 20, rail ? 0 : 12, 22),
            child: rail
                ? Column(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.asset('assets/icon/medq.png',
                            width: 32, height: 32, fit: BoxFit.cover),
                      ),
                      const SizedBox(height: 10),
                      _railToggle(rail: true, onToggle: onToggle),
                    ],
                  )
                : Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.asset('assets/icon/medq.png',
                            width: 34, height: 34, fit: BoxFit.cover),
                      ),
                      const SizedBox(width: 10),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('MedQ',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.2)),
                          Text('QUESTION BANK',
                              style: TextStyle(
                                  color: Color(0x8CFFFFFF),
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 1.1)),
                        ],
                      ),
                      const Spacer(),
                      _railToggle(rail: false, onToggle: onToggle),
                    ],
                  ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.symmetric(horizontal: rail ? 8 : 12),
              children: [
                _SectionLabel('WORKSPACE', rail: rail),
                _NavItem(
                    rail: rail,
                    icon: Icons.school_outlined, label: 'Semester', index: 14),
                _NavItem(
                    rail: rail,
                    icon: Icons.quiz_outlined,
                    label: 'Questions',
                    index: 2,
                    count: counts['questions']),
                _NavItem(
                    rail: rail,
                    icon: Icons.assignment_outlined,
                    label: 'Exams',
                    index: 4,
                    count: counts['exams']),
                _NavItem(
                    rail: rail,
                    icon: Icons.menu_book_outlined, label: 'Book', index: 20),
                _NavItem(
                    rail: rail,
                    icon: Icons.settings_outlined, label: 'Settings', index: 7),
                const SizedBox(height: 14),
                _SectionLabel('MORE', rail: rail),
                _NavItem(
                    rail: rail,
                    icon: Icons.dashboard_outlined, label: 'Overview', index: 21),
                _NavItem(
                    rail: rail,
                    icon: Icons.view_module_outlined,
                    label: 'Modules',
                    index: 1,
                    count: counts['modules']),
                _NavItem(
                    rail: rail,
                    icon: Icons.play_circle_outline,
                    label: 'Practice',
                    index: 3),
                _NavItem(
                    rail: rail,
                    icon: Icons.import_export,
                    label: 'Import & Export',
                    index: 5),
                _NavItem(
                    rail: rail,
                    icon: Icons.folder_outlined,
                    label: 'Materials',
                    index: 6,
                    count: counts['materials']),
                _NavItem(
                    rail: rail,
                    icon: Icons.event_note_outlined,
                    label: 'Schedule',
                    index: 12),
                _NavItem(
                    rail: rail,
                    icon: Icons.search_rounded, label: 'Search', index: 16),
                _NavItem(
                    rail: rail,
                    icon: Icons.fact_check_outlined, label: 'Review plan', index: 17),
                _NavItem(
                    rail: rail,
                    icon: Icons.summarize_outlined, label: 'This week', index: 19),
                _NavItem(
                    rail: rail,
                    icon: Icons.share_outlined, label: 'Share', index: 18),
                if (AppState.I.isAdmin)
                  _NavItem(
                    rail: rail,
                      icon: Icons.people_outline,
                      label: 'Users & roles',
                      index: 8),
                if (AppState.I.isAdmin)
                  _NavItem(
                    rail: rail,
                      icon: Icons.groups_outlined,
                      label: 'Groups',
                      index: 9),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: const Color(0xFF4B3620),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0x14FFFFFF)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text('Bank coverage',
                          style: TextStyle(
                              color: Color(0xB3FFFFFF),
                              fontSize: 11,
                              fontWeight: FontWeight.w500)),
                      const Spacer(),
                      Icon(Icons.auto_awesome,
                          size: 12, color: Colors.white.withValues(alpha: 0.4)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('${((stats?.coverage ?? 0) * 100).round()}%',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 21,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4)),
                  const Text('have an explanation',
                      style: TextStyle(color: Color(0x99FFFFFF), fontSize: 10)),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: (stats?.coverage ?? 0).clamp(0, 1),
                      minHeight: 4,
                      backgroundColor: const Color(0x33FFFFFF),
                      valueColor:
                          const AlwaysStoppedAnimation(Color(0xFFD9A566)),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                      '${formatCount(stats?.withExplanation ?? 0)} of ${formatCount(stats?.questions ?? 0)} questions',
                      style: const TextStyle(
                          color: Color(0x80FFFFFF), fontSize: 9.5)),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0x14FFFFFF)))),
            child: PopupMenuButton<String>(
              tooltip: 'Account',
              onSelected: (v) async {
                if (v == 'out') await AppState.I.signOut();
              },
              itemBuilder: (ctx) => [
                PopupMenuItem(
                  value: 'out',
                  child: Row(
                    children: [
                      Icon(Icons.logout, size: 16, color: T.muted),
                      SizedBox(width: 8),
                      Text('Sign out', style: TextStyle(fontSize: 13)),
                    ],
                  ),
                ),
              ],
              child: Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                        color: Color(0xFF8C5A2B), shape: BoxShape.circle),
                    child: Text(
                      (AppState.I.user?.username ?? 'MA')
                          .substring(0, 1)
                          .toUpperCase(),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 9),
                  if (!rail)
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(AppState.I.user?.username ?? 'Sign in',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600)),
                          Text(AppState.I.user?.roleLabel ?? '',
                              style: const TextStyle(
                                  color: Color(0x80FFFFFF), fontSize: 9.5)),
                        ],
                      ),
                    ),
                  if (!rail)
                    Icon(Icons.keyboard_arrow_down,
                        size: 16, color: Colors.white.withValues(alpha: 0.5)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------- menu strip

  /// The menu on a tablet or a desktop: a strip across the top with the two
  /// sections on it, and under it the items of the one that is open. Closed it
  /// is 52 high; with a section open it is 52 plus the row of its items.
  Widget _menuStrip(BuildContext context) {
    final open = _openSection;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [T.sidebarTop, T.sidebarBottom]),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 52,
            child: Row(
              children: [
                const SizedBox(width: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: Image.asset('assets/icon/medq.png',
                      width: 28, height: 28, fit: BoxFit.cover),
                ),
                const SizedBox(width: 9),
                const Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('MedQ',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2)),
                    Text('QUESTION BANK',
                        style: TextStyle(
                            color: Color(0x8CFFFFFF),
                            fontSize: 7.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1.1)),
                  ],
                ),
                const SizedBox(width: 18),
                _sectionButton('Workspace', 'workspace'),
                const SizedBox(width: 6),
                _sectionButton('More', 'more'),
                const Spacer(),
              ],
            ),
          ),
          if (open != null) _menuPanel(open),
        ],
      ),
    );
  }

  Widget _sectionButton(String label, String key) {
    final on = _openSection == key;
    return Material(
      color: on ? T.sidebarItem : const Color(0x14FFFFFF),
      borderRadius: BorderRadius.circular(9),
      child: InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: () => setState(() => _openSection = on ? null : key),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: on ? Colors.white : const Color(0xCCFFFFFF))),
              const SizedBox(width: 6),
              Icon(on ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                  size: 15, color: on ? Colors.white : const Color(0x99FFFFFF)),
            ],
          ),
        ),
      ),
    );
  }

  /// One chip: a glyph over its name, so a whole section still fits in a row.
  static const double chipWidth = 88;
  static const double chipHeight = 56;

  /// The items of the open section: one row of compact chips that scrolls
  /// sideways, never two, so the open menu costs one row of 56 under the 52 of
  /// the bar. Picking one goes there and folds the menu shut.
  ///
  /// The items, their names, their glyphs and their order are the drawer's
  /// own list, copied as it stands rather than sorted here.
  Widget _menuPanel(String section) {
    final items = section == 'workspace'
        ? <(IconData, String, int, int?)>[
            (Icons.school_outlined, 'Semester', 14, null),
            (Icons.quiz_outlined, 'Questions', 2, stats?.questions),
            (Icons.assignment_outlined, 'Exams', 4, stats?.exams),
            (Icons.menu_book_outlined, 'Book', 20, null),
            (Icons.settings_outlined, 'Settings', 7, null),
          ]
        : <(IconData, String, int, int?)>[
            (Icons.dashboard_outlined, 'Overview', 21, null),
            (Icons.view_module_outlined, 'Modules', 1, stats?.modules),
            (Icons.play_circle_outline, 'Practice', 3, null),
            (Icons.import_export, 'Import & Export', 5, null),
            (Icons.folder_outlined, 'Materials', 6, stats?.materials),
            (Icons.event_note_outlined, 'Schedule', 12, null),
            (Icons.search_rounded, 'Search', 16, null),
            (Icons.fact_check_outlined, 'Review plan', 17, null),
            (Icons.summarize_outlined, 'This week', 19, null),
            (Icons.share_outlined, 'Share', 18, null),
            if (AppState.I.isAdmin) (Icons.people_outline, 'Users & roles', 8, null),
            if (AppState.I.isAdmin) (Icons.groups_outlined, 'Groups', 9, null),
          ];
    return Container(
      height: chipHeight,
      decoration: const BoxDecoration(
          color: Color(0xFF2B1F15),
          border: Border(top: BorderSide(color: Color(0x14FFFFFF)))),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            for (final (icon, label, index, count) in items)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: _menuChip(
                    icon: icon, label: label, index: index, count: count),
              ),
          ],
        ),
      ),
    );
  }

  Widget _menuChip(
      {required IconData icon,
      required String label,
      required int index,
      int? count}) {
    final s = AppState.I;
    final active = s.nav == index && !s.inEditor;
    final ink = active ? Colors.white : const Color(0xCCFFFFFF);
    return SizedBox(
      width: chipWidth,
      height: chipHeight,
      child: Material(
        color: active ? T.sidebarItem : const Color(0x14FFFFFF),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () {
            // Picking anything folds the menu shut: the page is what he wants
            // next, not the menu.
            setState(() => _openSection = null);
            s.go(index);
          },
          child: Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon,
                          size: 17,
                          color: active
                              ? Colors.white
                              : const Color(0xB3FFFFFF)),
                      const SizedBox(height: 4),
                      Text(label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 9,
                              height: 1.1,
                              fontWeight:
                                  active ? FontWeight.w700 : FontWeight.w600,
                              color: ink)),
                    ],
                  ),
                ),
              ),
              // The number stays on the chip, small, so it is read without
              // opening anything else.
              if (count != null)
                Positioned(
                  top: 4,
                  right: 5,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                      color: T.amber,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Text(formatCount(count),
                        style: const TextStyle(
                            fontSize: 8,
                            height: 1.2,
                            fontWeight: FontWeight.w700,
                            color: Colors.white)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The button that folds the menu into its rail of icons and back. It sits
  /// at the top of the menu in both states, so it is always in the same place.
  // ignore: unused_element
  Widget _railToggle({required bool rail, required VoidCallback onToggle}) {
    return Tooltip(
      message: rail ? 'Open the menu' : 'Collapse the menu',
      child: Material(
        color: rail ? const Color(0x1FFFFFFF) : const Color(0x1FFFFFFF),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onToggle,
          child: SizedBox(
            width: 28,
            height: 28,
            child: Icon(
                rail ? Icons.chevron_right_rounded : Icons.chevron_left_rounded,
                size: 18,
                color: const Color(0xCCFFFFFF)),
          ),
        ),
      ),
    );
  }

  // ----------------------------------------------------------------- top bar

  Widget _termSwitcher(AppState s, {bool compact = false}) {
    final current = s.currentTerm;
    return PopupMenuButton<String>(
      tooltip: 'Semester',
      onSelected: (v) async {
        if (v.startsWith('term:')) {
          await s.setTerm(int.parse(v.substring(5)));
        } else if (v == 'all') {
          s.go(13);
        } else if (v == 'new') {
          await _newTermDialog();
        } else if (v == 'copy') {
          final base = current?.name ?? 'Semester';
          final name = await _askName('Copy this semester', '$base (copy)',
              initial: '$base (copy)');
          if (name != null && name.trim().isNotEmpty)
            await s.copyCurrentTerm(name.trim());
        } else if (v == 'export' && current != null) {
          final data = await Dao.exportTerm(current.id);
          final bytes = Uint8List.fromList(
              utf8.encode(const JsonEncoder.withIndent('  ').convert(data)));
          final path =
              await saveBytes('MedQ semester ${current.name}.json', bytes);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Semester exported to $path')));
          }
        } else if (v == 'import') {
          final picked = await FilePicker.pickFiles(
              type: FileType.custom, allowedExtensions: ['json']);
          final file = picked.firstOrNull;
          final bytes = file == null ? null : await file.readAsBytes();
          if (bytes != null) {
            try {
              final decoded = jsonDecode(utf8.decode(bytes));
              if (decoded is Map<String, Object?>) {
                final suggested = (decoded['semester'] is Map)
                    ? '${(decoded['term'] as Map)['name']} (imported)'
                    : 'Imported semester';
                final name = await _askName('Import semester', suggested,
                    initial: suggested);
                if (name != null && name.trim().isNotEmpty) {
                  final id = await Dao.importTerm(decoded, name.trim());
                  await s.setTerm(id);
                }
              }
            } catch (e, st) {
              debugPrint('TERM IMPORT FAILED: $e\n$st');
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  duration: const Duration(seconds: 25),
                  content: Text('Import failed: $e'),
                ));
              }
            }
          }
        } else if (v == 'delete' && current != null) {
          final ok = await showDialog<bool>(
            context: context,
            builder: (ctx) => MedqAlertDialog(
              title: Text('Delete "${current.name}"?',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700)),
              content: const Text(
                'Every module, topic, question and exam in this semester is removed with it. This cannot be undone.',
                style: TextStyle(fontSize: 13, height: 1.5),
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel')),
                FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFB3261E)),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Delete the semester'),
                ),
              ],
            ),
          );
          if (ok != true) return;
          final before = s.terms.length;
          await Dao.deleteTerm(current.id);
          await s.loadTerms();
          if (s.terms.length == before) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text(
                      'The last semester cannot be deleted: MedQ needs one to keep the bank in.')));
            }
            return;
          }
          final next = s.terms.isEmpty ? null : s.terms.first;
          if (next != null) await s.setTerm(next.id);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Deleted "${current.name}".')));
          }
        } else if (v == 'rename' && current != null) {
          final name = await _askName('Rename semester', current.name,
              initial: current.name);
          if (name != null && name.trim().isNotEmpty)
            await s.renameTerm(current.id, name.trim());
        }
      },
      itemBuilder: (_) => [
        for (final t in s.terms)
          PopupMenuItem(
            value: 'term:${t.id}',
            child: Row(
              children: [
                Icon(
                    t.id == s.currentTermId
                        ? Icons.check
                        : Icons.circle_outlined,
                    size: 14,
                    color: t.id == s.currentTermId ? T.green : T.faint),
                const SizedBox(width: 8),
                Text(t.name, style: const TextStyle(fontSize: 13)),
              ],
            ),
          ),
        const PopupMenuDivider(),
        const PopupMenuItem(
            value: 'all',
            child: Text('All semesters…', style: TextStyle(fontSize: 13))),
        const PopupMenuItem(
            value: 'new',
            child: Text('New semester…', style: TextStyle(fontSize: 13))),
        const PopupMenuItem(
            value: 'copy',
            child: Text('Copy this semester…', style: TextStyle(fontSize: 13))),
        const PopupMenuItem(
            value: 'rename',
            child:
                Text('Rename this semester…', style: TextStyle(fontSize: 13))),
        const PopupMenuItem(
            value: 'delete',
            child:
                Text('Delete this semester…', style: TextStyle(fontSize: 13))),
        const PopupMenuItem(
            value: 'export',
            child:
                Text('Export this semester…', style: TextStyle(fontSize: 13))),
        const PopupMenuItem(
            value: 'import',
            child: Text('Import a semester file…',
                style: TextStyle(fontSize: 13))),
      ],
      child: Container(
        padding: EdgeInsets.symmetric(
            horizontal: compact ? 7 : 10, vertical: compact ? 5 : 7),
        constraints: BoxConstraints(maxWidth: compact ? 118 : double.infinity),
        decoration: BoxDecoration(
          color: const Color(0xFFF7F1E6),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: T.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.calendar_month_outlined, size: 15, color: T.indigoDeep),
            const SizedBox(width: 6),
            Flexible(
              child: Text(current?.name ?? 'All semesters',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: compact ? 11.5 : 12,
                      fontWeight: FontWeight.w600,
                      color: T.inkSoft)),
            ),
            Icon(Icons.expand_more, size: 15, color: T.faint),
          ],
        ),
      ),
    );
  }

  /// A new term carries its own paper header, so every term prints with the
  /// university, faculty and department entered when it was created.
  Future<void> _newTermDialog() async {
    final s = AppState.I;
    final current = s.currentTermId;
    final inherited = current == null
        ? const <String, String>{}
        : await Dao.termHeader(current);
    final name = TextEditingController();
    final university = TextEditingController(
        text: (inherited['university'] ?? '').isNotEmpty
            ? inherited['university']!
            : (await Dao.setting('paper_university') ?? 'Mansoura University'));
    final faculty = TextEditingController(
        text: (inherited['faculty'] ?? '').isNotEmpty
            ? inherited['faculty']!
            : (await Dao.setting('paper_faculty') ?? 'Faculty of Medicine'));
    final year = TextEditingController(text: inherited['year'] ?? '');
    final termCode = TextEditingController(text: inherited['code'] ?? '');
    var startDate =
        DateTime.tryParse(inherited['start_date'] ?? '') ?? DateTime.now();
    final department = TextEditingController(
        text: (inherited['department'] ?? '').isNotEmpty
            ? inherited['department']!
            : (await Dao.setting('paper_department') ??
                'Department of Obstetrics and Gynaecology'));
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: const Text('New semester'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  autofocus: true,
                  decoration: const InputDecoration(
                      labelText: 'Semester name', hintText: 'e.g. Fall 2026'),
                ),
                const SizedBox(height: 12),
                TextField(
                    controller: university,
                    decoration: const InputDecoration(labelText: 'University')),
                const SizedBox(height: 12),
                TextField(
                    controller: faculty,
                    decoration: const InputDecoration(labelText: 'Faculty')),
                const SizedBox(height: 12),
                TextField(
                    controller: department,
                    decoration: const InputDecoration(labelText: 'Department')),
                const SizedBox(height: 12),
                TextField(
                    controller: year,
                    decoration: const InputDecoration(
                        labelText: 'Year', hintText: 'e.g. 2026/2027')),
                const SizedBox(height: 12),
                TextField(
                    controller: termCode,
                    decoration: const InputDecoration(
                        labelText: 'Semester code', hintText: 'e.g. T1-2026')),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text('Semester starts',
                        style: TextStyle(fontSize: 12.5, color: T.muted)),
                    const SizedBox(width: 10),
                    StatefulBuilder(
                      builder: (ctx2, setLocal) => OutlinedButton.icon(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: ctx2,
                            initialDate: startDate,
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2040),
                          );
                          if (picked != null)
                            setLocal(() => startDate = picked);
                        },
                        icon:
                            const Icon(Icons.calendar_month_outlined, size: 16),
                        label: Text(
                            '${startDate.year}-${startDate.month.toString().padLeft(2, '0')}-${startDate.day.toString().padLeft(2, '0')}'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Create')),
        ],
      ),
    );
    if (ok != true) return;
    final termName = name.text.trim();
    if (termName.isEmpty) return;
    await s.newTerm(termName,
        university: university.text.trim(),
        faculty: faculty.text.trim(),
        department: department.text.trim(),
        year: year.text.trim(),
        code: termCode.text.trim(),
        startDate:
            '${startDate.year}-${startDate.month.toString().padLeft(2, '0')}-${startDate.day.toString().padLeft(2, '0')}');
  }

  Future<String?> _askName(String title, String hint, {String? initial}) async {
    final c = TextEditingController(text: initial ?? '');
    return showDialog<String>(
      context: context,
      builder: (ctx) => MedqAlertDialog(
        title: Text(title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: InputDecoration(hintText: initial == null ? hint : null),
          // Enter accepts, so the name can be typed and confirmed in one go.
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, c.text),
              child: const Text('Save')),
        ],
      ),
    );
  }

  Widget _topBar() {
    final s = AppState.I;
    // Each crumb carries the step it goes back to, so a three-level path
    // (Modules > a module > a topic) reads as a path and every level is a tap.
    final crumbs = <(String, VoidCallback?)>[];
    if (s.topicHubId != null) {
      crumbs.add(('Home', () => s.go(0)));
      if (s.weekPageNo != null) {
        crumbs.add(('Week ${s.weekPageNo}', () => s.closeTopicHub()));
      }
      crumbs.add((s.topicHubName ?? 'Topic', null));
    } else if (s.weekPageNo != null) {
      crumbs.add(('Home', () => s.go(0)));
      crumbs.add(('Week ${s.weekPageNo}', null));
    } else if (s.topicQuestionsId != null) {
      crumbs.add(('Modules', () => s.go(1)));
      if (s.moduleTopicsId != null) {
        crumbs.add(
            (s.moduleTopicsName ?? 'Module', () => s.closeTopicQuestions()));
      }
      crumbs.add((s.topicQuestionsName ?? 'Topic', null));
    } else if (s.moduleTopicsId != null) {
      if (s.moduleEditorId != null) {
        crumbs.add(('Modules', () => s.go(1)));
        crumbs.add((s.moduleTopicsName ?? 'Module', () => s.closeEditor()));
        crumbs.add((s.moduleEditorId == 0 ? 'New module' : 'Module details', null));
      } else {
        crumbs.add(('Modules', () => s.go(1)));
        crumbs.add((s.moduleTopicsName ?? 'Module', null));
      }
    } else if (s.bookModuleId != null && s.topicPageId == null) {
      crumbs.addAll([('Semester', null), ('Book', null)]);
    } else if (s.topicPageId != null) {
      crumbs.addAll([
        ('Semester', null),
        ('Book', s.bookModuleId != null ? s.closeTopic : null),
      ]);
    } else if (s.moduleEditorId != null) {
      crumbs.add(('Modules', () => s.closeEditor()));
      crumbs.add((s.moduleEditorId == 0 ? 'New module' : 'Module details', null));
    } else if (s.questionEditorId != null) {
      crumbs.add(('Question bank', () => s.closeEditor()));
      crumbs.add((s.questionEditorId == 0 ? 'New question' : 'Edit question', null));
    } else {
      crumbs.add((AppState.pageTitle(s.nav), null));
    }
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
          color: Colors.white,
          border: Border(bottom: BorderSide(color: T.border))),
      child: Row(
        children: [
          for (var i = 0; i < crumbs.length; i++) ...[
            if (i > 0)
              Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text('/',
                      style: TextStyle(fontSize: 12.5, color: T.faint))),
            if (i == crumbs.length - 1)
              Text(crumbs[i].$1,
                  style: TextStyle(
                      fontSize: 12.5,
                      color: T.ink,
                      fontWeight: FontWeight.w600))
            else
              InkWell(
                onTap: crumbs[i].$2,
                child: Text(crumbs[i].$1,
                    style: TextStyle(fontSize: 12.5, color: T.muted)),
              ),
          ],
          const Spacer(),
          if (s.bookImportAction != null)
            IconButton(
              tooltip: 'Import chapters',
              onPressed: s.bookImportAction,
              icon: Icon(Icons.upload_file_outlined, size: 18, color: T.indigo),
              visualDensity: VisualDensity.compact,
            ),
          if (s.bookExportAction != null)
            IconButton(
              tooltip: 'Export the book',
              onPressed: s.bookExportAction,
              icon: Icon(Icons.ios_share_rounded, size: 18, color: T.indigo),
              visualDensity: VisualDensity.compact,
            ),
          _termSwitcher(s),
          IconButton(
            tooltip: 'New semester',
            onPressed: _newTermDialog,
            icon: Icon(Icons.add, size: 18, color: T.indigo),
            visualDensity: VisualDensity.compact,
          ),
          // The page's own buttons, on this line rather than on a row of
          // their own underneath it.
          ValueListenableBuilder<List<PageBarAction>>(
            valueListenable: pageBarActions,
            builder: (context, acts, _) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final a in acts)
                  Padding(
                    padding: const EdgeInsets.only(left: 2),
                    child: ActionTile(a.icon,
                        tooltip: a.tooltip,
                        onTap: a.onTap,
                        active: a.active,
                        badge: a.badge),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 300,
            child: TextField(
              onSubmitted: (v) {
                s.openSearchAll(v);
              },
              style: TextStyle(fontSize: 12.5, color: T.ink),
              decoration: InputDecoration(
                isDense: true,
                // filled and a visible border, or the field draws as an empty
                // white box with nothing in it but the ⌘K chip.
                filled: true,
                fillColor: const Color(0xFFF3EADA),
                hintText: 'Search modules, questions, exams...',
                hintStyle: TextStyle(fontSize: 12.5, color: T.muted),
                prefixIcon: Icon(Icons.search, size: 16, color: T.muted),
                prefixIconConstraints:
                    const BoxConstraints(minWidth: 34, minHeight: 34),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(9),
                    borderSide: BorderSide(color: T.border)),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(9),
                    borderSide: BorderSide(color: T.indigo, width: 1.2)),
                suffixIcon: Container(
                  margin: const EdgeInsets.all(6),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: T.border)),
                  child: Text('⌘K',
                      style: TextStyle(
                          fontSize: 9.5,
                          color: T.faint,
                          fontWeight: FontWeight.w600)),
                ),
                suffixIconConstraints:
                    const BoxConstraints(minWidth: 40, minHeight: 30),
              ),
            ),
          ),
          const SizedBox(width: 14),
          _TopIcon(icon: Icons.notifications_none_rounded),
          const SizedBox(width: 6),
          _TopIcon(icon: Icons.help_outline_rounded),
          const SizedBox(width: 12),
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
                color: Color(0xFF5F7A6A), shape: BoxShape.circle),
            child: const Text('MA',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  /// The phone app bar is narrow once the term chip, search and account sit
  /// beside the title, so long page names get a short form that never
  /// truncates. The page's own heading still shows the full name.
  static String _shortBarTitle(String t) => switch (t) {
        'Question bank' => 'Bank',
        'Import & Export' => 'Import',
        'Users & roles' => 'Users',
        _ => t,
      };

  String _barTitle(AppState s) {
    if (!s.inEditor) return _shortBarTitle(AppState.pageTitle(s.nav));
    if (s.topicHubId != null) return s.topicHubName ?? 'Topic';
    if (s.weekPageNo != null) return 'Week ${s.weekPageNo}';
    if (s.topicQuestionsId != null) return s.topicQuestionsName ?? 'Questions';
    if (s.moduleTopicsId != null) return s.moduleTopicsName ?? 'Module';
    if (s.topicPageId != null) return s.chapterBook ?? 'Chapter';
    if (s.bookModuleId != null) return 'Book';
    if (s.moduleEditorId != null) return 'Module';
    if (s.paperExamId != null) return 'Exam paper';
    if (s.examEditorId != null) return 'Exam';
    if (s.questionEditorId != null) return 'Question';
    return _shortBarTitle(AppState.pageTitle(s.nav));
  }

  AppBar _mobileBar(BuildContext context) {
    final s = AppState.I;
    final editing = s.inEditor;
    // The lesson screen carries its own "Back to the week" link and its own
    // header card, so it gets no app bar at all: no title to repeat and no
    // action tiles beside it.
    // The lesson screen and the book reader carry their own headers, so the
    // app bar steps out of the way and the page keeps its own chrome.
    final bare = s.lessonSession != null || s.topicPageId != null;
    return AppBar(
      backgroundColor: T.canvas,
      surfaceTintColor: T.canvas,
      elevation: 0,
      scrolledUnderElevation: 0,
      automaticallyImplyLeading: false,
      toolbarHeight: bare ? 0 : 56,
      titleSpacing: editing ? 2 : 16,
      title: bare
          ? null
          : Row(
        children: [
          if (editing)
            IconButton(
              tooltip: 'Back',
              icon: Icon(Icons.arrow_back_rounded, size: 21, color: T.ink),
              onPressed:
                  s.questionEditorId != null ? s.closeQuestion : s.closeEditor,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            ),
          Expanded(
            child: ValueListenableBuilder<String>(
              valueListenable: AppState.headerTitle,
              builder: (context, title, _) {
                final text = title.isEmpty ? _barTitle(s) : title;
                // Two lines at most, never an ellipsis: a long page title wraps
                // instead of turning into "Dashboa...".
                return Text(
                  text,
                  maxLines: 2,
                  overflow: TextOverflow.clip,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: T.ink,
                    height: 1.15,
                    letterSpacing: -0.3,
                  ),
                );
              },
            ),
          ),
        ],
      ),
      actions: bare
          ? const []
          : [
        if (s.bookImportAction != null)
          IconButton(
            tooltip: 'Import chapters',
            onPressed: s.bookImportAction,
            icon: Icon(Icons.upload_file_outlined, size: 20, color: T.ink),
            constraints: const BoxConstraints(minWidth: 40, minHeight: 44),
          ),
        if (s.bookExportAction != null)
          IconButton(
            tooltip: 'Export the book',
            onPressed: s.bookExportAction,
            icon: Icon(Icons.ios_share_rounded, size: 20, color: T.ink),
            constraints: const BoxConstraints(minWidth: 40, minHeight: 44),
          ),
        PopupMenuButton<String>(
          tooltip: 'Account',
          position: PopupMenuPosition.under,
          onSelected: (v) async {
            if (v == 'out') await AppState.I.signOut();
          },
          itemBuilder: (ctx) => [
            PopupMenuItem<String>(
              value: 'name',
              enabled: false,
              child: Text(AppState.I.user?.username ?? '',
                  style: TextStyle(fontSize: 12, color: T.muted)),
            ),
            const PopupMenuDivider(),
            PopupMenuItem<String>(
              value: 'out',
              child: Row(
                children: [
                  Icon(Icons.logout_rounded, size: 17, color: T.muted),
                  const SizedBox(width: 10),
                  const Text('Sign out', style: TextStyle(fontSize: 13)),
                ],
              ),
            ),
          ],
          child: SizedBox(
            width: kTileTarget,
            height: kTileTarget,
            child: Center(
              child: Container(
                width: kTile,
                height: kTile,
                decoration: BoxDecoration(
                    color: T.indigoSoft,
                    borderRadius: BorderRadius.circular(12)),
                child: Icon(Icons.account_circle_outlined,
                    size: kTileIcon, color: T.indigo),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
      ],
      bottom: bare
          ? null
          : PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Divider(height: 1, color: T.border),
            ),
    );
  }

  Widget _mobileNav() {
    final s = AppState.I;
    final items = [
      (Icons.home_outlined, 'Home', 0),
      (Icons.school_outlined, 'Semester', 14),
      (Icons.event_note_outlined, 'Schedule', 12),
      (Icons.view_module_outlined, 'Modules', 1),
      (Icons.quiz_outlined, 'Bank', 2),
      (Icons.more_horiz_rounded, 'More', 11),
    ];
    return Container(
      decoration: BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: T.border))),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 58,
          child: Row(
            children: [
              for (final it in items)
                Expanded(
                  child: InkWell(
                    onTap: () => s.go(it.$3),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(it.$1,
                            size: 20,
                            color: s.nav == it.$3 && !s.inEditor
                                ? T.indigo
                                : T.faint),
                        const SizedBox(height: 3),
                        Text(it.$2,
                            style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: s.nav == it.$3 && !s.inEditor
                                    ? T.indigo
                                    : T.faint)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;

  /// On the rail there is no room for the word: a hairline keeps the groups
  /// apart instead.
  final bool rail;
  const _SectionLabel(this.text, {this.rail = false});
  @override
  Widget build(BuildContext context) {
    if (rail) {
      return Container(
        height: 1,
        margin: const EdgeInsets.fromLTRB(10, 10, 10, 10),
        color: const Color(0x1AFFFFFF),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      child: Text(text,
          style: const TextStyle(
              color: Color(0x66FFFFFF),
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.2)),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final int index;
  final int? count;

  /// On the rail the item is the icon alone, with its name in a tooltip and a
  /// small dot when there is a number behind it.
  final bool rail;
  const _NavItem(
      {required this.icon,
      required this.label,
      required this.index,
      this.count,
      this.rail = false});

  @override
  Widget build(BuildContext context) {
    final s = AppState.I;
    final active = s.nav == index && !s.inEditor;
    final tile = Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: active ? T.sidebarItem : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: () => s.go(index),
          child: rail
              ? SizedBox(
                  height: 40,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(icon,
                          size: 18,
                          color:
                              active ? Colors.white : const Color(0x99FFFFFF)),
                      if (count != null && count! > 0)
                        Positioned(
                          right: 9,
                          top: 9,
                          child: Container(
                            width: 5,
                            height: 5,
                            decoration: const BoxDecoration(
                                color: Color(0xFFE0C08A),
                                shape: BoxShape.circle),
                          ),
                        ),
                    ],
                  ),
                )
              : Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  child: Row(
                    children: [
                      Icon(icon,
                          size: 16,
                          color: active
                              ? Colors.white
                              : const Color(0x99FFFFFF)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: 12.5,
                            color:
                                active ? Colors.white : const Color(0xB3FFFFFF),
                            fontWeight:
                                active ? FontWeight.w600 : FontWeight.w500,
                          ),
                        ),
                      ),
                      if (count != null)
                        Text(formatCount(count!),
                            style: TextStyle(
                                fontSize: 10.5,
                                color: active
                                    ? Colors.white
                                    : const Color(0x66FFFFFF),
                                fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
        ),
      ),
    );
    return rail ? Tooltip(message: label, child: tile) : tile;
  }
}

class _TopIcon extends StatelessWidget {
  final IconData icon;
  const _TopIcon({required this.icon});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
          color: const Color(0xFFF7F1E6),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: T.border)),
      child: Icon(icon, size: 16, color: T.muted),
    );
  }
}
