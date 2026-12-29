import 'package:flutter/foundation.dart';

import 'auth.dart';
import 'db/dao.dart';
import 'models.dart';

/// Minimal app-level navigation and refresh state. Pages read data themselves
/// through [Dao] and rebuild when [tick] changes.
class AppState extends ChangeNotifier {
  static final AppState I = AppState._();
  AppState._();

  /// The page title the app bar shows. Every page publishes it through
  /// PageHeader, so the bar has one source of truth and never truncates it.
  static final ValueNotifier<String> headerTitle = ValueNotifier<String>('');

  static const pages = <String>[
    'Dashboard',
    'Modules',
    'Question bank',
    'Practice',
    'Exams',
    'Import & Export',
    'Materials',
    'Settings',
    'Users & roles',
    'Groups',
    'Teaching schedule',
    'More',
    'Schedule',
    'Semesters',
    'Semester',
    'Teaching schedule',
    'Search',
    'Review plan',
    'Share',
    'This week',
    'Book',
    'Overview',
    'Weeks',
  ];

  /// The title for a navigation index. A value that is not a page (an old
  /// stored index, a tab added later) must never throw, so it is guarded.
  static String pageTitle(int nav) => nav >= 0 && nav < pages.length ? pages[nav] : 'MedQ';

  User? user;
  bool get canEdit => user?.canEdit ?? true;
  bool get isAdmin => user?.isAdmin ?? true;

  void setUser(User u) {
    user = u;
    notifyListeners();
  }

  /// Forget the saved session and go back to the login screen.
  Future<void> signOut() async {
    await AuthService.clearSession();
    user = null;
    nav = 0;
    moduleEditorId = null;
    topicPageId = null;
    moduleTopicsId = null;
    topicQuestionsId = null;
    weekPageNo = null;
    topicHubId = null;
    questionEditorId = null;
    examEditorId = null;
    paperExamId = null;
    searchQuery = '';
    searchAllBooks = false;
    searchQueryModule = null;
    notifyListeners();
  }

  int nav = 0;

  /// null when no editor is open. 0 means "new".
  int? moduleEditorId;

  /// The book whose chapters are open, from the Book card in Semester.
  int? bookModuleId;

  /// The name of the book the open chapter belongs to, for the phone's app bar.
  String? chapterBook;

  /// The book whose search page is open, if any. It is part of the app's own
  /// history, so a chapter opened from a search returns to that search with
  /// its query still in place.
  int? searchModuleId;

  /// The word typed into the book search and the scope it was searched in.
  /// They live here, not in the page, so a chapter opened from a result comes
  /// back to the same results with the query still in the box.
  String searchQuery = '';
  bool searchAllBooks = false;
  int? searchQueryModule;

  /// What the book page offers in the app bar while it is open.
  VoidCallback? bookImportAction;
  VoidCallback? bookExportAction;
  int? questionEditorId;
  int? examEditorId;
  int? paperExamId;
  int? presetModuleId;
  int? presetTopicId;
  String? presetType;

  /// A passage from a chapter, handed to the question editor so a question can
  /// be written straight from the text he is reading.
  String? presetQuestionText;

  /// Set when Import is opened from inside a topic, so every row lands there.
  int? importModuleId;
  int? importTopicId;
  String? importTopicName;

  /// The topic page currently open, if any.
  int? topicPageId;

  /// The module whose topics are open: the second step of
  /// Modules > Topics > Questions.
  int? moduleTopicsId;

  /// The name of that module, for the phone's app bar.
  String? moduleTopicsName;

  /// The week of the term open on its own page, and the topic hub opened from
  /// it. Both are steps in the app's own history, so back walks them.
  int? weekPageNo;
  int? topicHubId;

  /// The name of the topic hub that is open, for the phone's app bar.
  String? topicHubName;

  /// The topic whose questions are open: the third step of the same path.
  int? topicQuestionsId;

  /// The name of that topic, for the phone's app bar.
  String? topicQuestionsName;

  /// Practice started from a topic page: limits the questions to that topic.
  int? practiceTopicId;

  /// Practice started from a week: every question of that week's topics.
  int? practiceWeekNo;
  String? practiceWeekName;

  /// The week's questions he got wrong, when the run is the review of them.
  List<int> practiceWrongIds = const [];
  String? practiceTopicName;

  int tick = 0;

  // ------------------------------------------------------------- terms
  List<Term> terms = [];
  int? currentTermId;

  Term? get currentTerm {
    for (final t in terms) {
      if (t.id == currentTermId) return t;
    }
    return null;
  }

  Future<void> loadTerms() async {
    terms = await Dao.terms();
    if (terms.isNotEmpty && (currentTermId == null || !terms.any((t) => t.id == currentTermId))) {
      currentTermId = terms.first.id;
    }
    Dao.activeTermId = currentTermId;
    notifyListeners();
  }

  Future<void> setTerm(int id) async {
    currentTermId = id;
    Dao.activeTermId = id;
    refresh();
    await loadTerms();
  }

  Future<int> newTerm(String name,
      {String? university, String? faculty, String? department, String? year, String? code, String? startDate}) async {
    final id = await Dao.addTerm(name,
        university: university, faculty: faculty, department: department, year: year, code: code, startDate: startDate);
    await setTerm(id);
    return id;
  }

  Future<int> copyCurrentTerm(String name) async {
    final source = currentTermId;
    if (source == null) return 0;
    // A copy brings everything: modules, topics, material, questions, exams,
    // the schedule and the exam days.
    final id = await Dao.copyTerm(source, name, includeExams: true);
    await setTerm(id);
    return id;
  }

  Future<void> renameTerm(int id, String name) async {
    await Dao.renameTerm(id, name);
    await loadTerms();
  }

  Future<void> deleteTerm(int id) async {
    await Dao.deleteTerm(id);
    if (currentTermId == id) currentTermId = null;
    await loadTerms();
    refresh();
  }
  String search = '';

  /// What the question bank was showing, kept here so the list comes back with
  /// the same tab, the same filters and the same scroll after a question is
  /// opened and closed.
  QuestionFilter? bankFilter;
  int bankTab = 0;
  double bankScroll = 0;

  /// The pages opened over the current one, newest last. Back pops exactly one
  /// frame and puts the page underneath back as it was, so a second visit to
  /// the same path behaves like the first and back never skips a page.
  final List<NavFrame> _frames = [];

  NavFrame _frame() => NavFrame(
        nav: nav,
        book: bookModuleId,
        topic: topicPageId,
        moduleTopics: moduleTopicsId,
        topicQuestions: topicQuestionsId,
        weekPage: weekPageNo,
        topicHub: topicHubId,
        questionEditor: questionEditorId,
        moduleEditor: moduleEditorId,
        examEditor: examEditorId,
        paperExam: paperExamId,
        lesson: lessonSession,
        practiceTopic: practiceTopicId,
        practiceTopicName: practiceTopicName,
        search: searchModuleId,
      );

  bool _sameFrame(NavFrame a, NavFrame b) =>
      a.nav == b.nav &&
      a.book == b.book &&
      a.topic == b.topic &&
      a.moduleTopics == b.moduleTopics &&
      a.topicQuestions == b.topicQuestions &&
      a.weekPage == b.weekPage &&
      a.topicHub == b.topicHub &&
      a.questionEditor == b.questionEditor &&
      a.moduleEditor == b.moduleEditor &&
      a.examEditor == b.examEditor &&
      a.paperExam == b.paperExam &&
      a.lesson == b.lesson &&
      a.practiceTopic == b.practiceTopic &&
      a.search == b.search;

  /// Remember the page being left. A second tap on the same row must not stack
  /// a second frame, or back would skip a page.
  void _push() {
    final f = _frame();
    if (_frames.isNotEmpty && _sameFrame(_frames.last, f)) return;
    _frames.add(f);
    if (_frames.length > 24) _frames.removeAt(0);
  }

  void _restore(NavFrame f) {
    nav = f.nav;
    bookModuleId = f.book;
    topicPageId = f.topic;
    moduleTopicsId = f.moduleTopics;
    topicQuestionsId = f.topicQuestions;
    weekPageNo = f.weekPage;
    topicHubId = f.topicHub;
    questionEditorId = f.questionEditor;
    moduleEditorId = f.moduleEditor;
    examEditorId = f.examEditor;
    paperExamId = f.paperExam;
    lessonSession = f.lesson;
    practiceTopicId = f.practiceTopic;
    practiceTopicName = f.practiceTopicName;
    searchModuleId = f.search;
  }

  /// The pages that sit over a tab, cleared in one place. The shell checks
  /// these before the tab itself, so a tap that changes the tab without
  /// clearing them changes the state and the screen never moves: the button
  /// looks dead. The frame pushed just before holds them all, so back still
  /// returns to exactly the page the tap came from.
  void _clearPages() {
    bookModuleId = null;
    moduleEditorId = null;
    topicPageId = null;
    moduleTopicsId = null;
    topicQuestionsId = null;
    weekPageNo = null;
    topicHubId = null;
    questionEditorId = null;
    examEditorId = null;
    paperExamId = null;
    searchModuleId = null;
    lessonSession = null;
  }

  void go(int index) {
    // A tab is a fresh root: nothing under it to go back to.
    _frames.clear();
    nav = index;
    bookModuleId = null;
    moduleEditorId = null;
    topicPageId = null;
    moduleTopicsId = null;
    topicQuestionsId = null;
    weekPageNo = null;
    topicHubId = null;
    questionEditorId = null;
    examEditorId = null;
    paperExamId = null;
    notifyListeners();
  }

  void openImport({int? moduleId, int? topicId, String? topicName}) {
    _push();
    importModuleId = moduleId;
    importTopicId = topicId;
    importTopicName = topicName;
    nav = 5;
    // The same trap as the practice button: the shell checks the pages over
    // the tab before the tab itself, so the topic page's "Link the book
    // chapter" did nothing until every one of them was cleared.
    _clearPages();
    notifyListeners();
  }

  void openBook(int id) {
    _push();
    bookModuleId = id;
    notifyListeners();
  }

  void closeBook() => back();

  void openSearch(int moduleId) {
    _push();
    // A search opened for another book starts clean; the same book keeps what
    // was typed, so coming back from a result finds the results still there.
    if (searchQueryModule != moduleId) {
      searchQuery = '';
      searchAllBooks = false;
      searchQueryModule = moduleId;
    }
    searchModuleId = moduleId;
    notifyListeners();
  }

  void closeSearch() => back();

  /// One search across questions, chapters, materials and exams.
  void openSearchAll([String? word]) {
    if (word != null) search = word;
    go(16);
  }

  void openModule(int id) {
    _push();
    moduleEditorId = id;
    notifyListeners();
  }

  /// A module's topics: one step in from the module list, one step out to the
  /// questions of any topic on it.
  void openModuleTopics(int id) {
    _push();
    // The module's topics are a page of their own, and the shell checks the
    // topic page, the week and the topic's questions before it: leaving any of
    // them set made the "Open the module" tap do nothing at all.
    _clearPages();
    moduleTopicsId = id;
    moduleTopicsName = null;
    notifyListeners();
  }

  void closeModuleTopics() => back();

  /// One week of the term: its modules, their topics and its sessions.
  void openWeek(int week) {
    _push();
    weekPageNo = week;
    notifyListeners();
  }

  void closeWeek() => back();

  /// The topic hub: the chapter, the material, the questions, the
  /// specification and the blueprint of one topic, in one place.
  void openTopicHub(int id) {
    _push();
    topicHubId = id;
    notifyListeners();
  }

  void closeTopicHub() => back();

  /// One topic's questions: the last step of the path.
  void openTopicQuestions(int id) {
    _push();
    topicQuestionsId = id;
    topicQuestionsName = null;
    notifyListeners();
  }

  void closeTopicQuestions() => back();

  /// The topic page: opened from a module's topic list, the book, search or a
  /// question. Whatever was on screen stays underneath.
  void openTopic(int id, {bool replace = false}) {
    // Turning to the next chapter is not a new step: it replaces the one you
    // were reading, so back still returns to the book.
    if (!replace) _push();
    // A chapter opened from an editor wins over it: the editor is checked
    // first when the page is built, so leaving its id set made a tap on a
    // topic do nothing at all. The frame saved above still holds the editor,
    // so back returns to it.
    moduleEditorId = null;
    questionEditorId = null;
    topicPageId = id;
    notifyListeners();
  }

  void closeTopic() => back();

  /// The lesson screen: a session opened from the Teaching schedule page.
  StudySession? lessonSession;

  void openLesson(StudySession session) {
    _push();
    lessonSession = session;
    notifyListeners();
  }

  void closeLesson() => back();

  /// Practice limited to one topic, started from the topic page or a chapter.
  void practiceTopic(int topicId, String topicName) {
    _push();
    practiceTopicId = topicId;
    practiceTopicName = topicName;
    nav = 3;
    // The practice screen replaces the view; the page it came from is kept in
    // the frame, so back returns to it. Every page over the tab is cleared,
    // not just the editors: leaving the topic page set made this button do
    // nothing at all when it was tapped from the topic page itself.
    _clearPages();
    practiceWeekNo = null;
    practiceWeekName = null;
    practiceWrongIds = const [];
    notifyListeners();
  }

  /// The week's review: one run over every question of the week's topics.
  void practiceWeek(int week, String label) {
    _push();
    practiceWeekNo = week;
    practiceWeekName = label;
    practiceTopicId = null;
    practiceTopicName = null;
    nav = 3;
    bookModuleId = null;
    moduleEditorId = null;
    topicPageId = null;
    topicHubId = null;
    weekPageNo = null;
    questionEditorId = null;
    examEditorId = null;
    paperExamId = null;
    notifyListeners();
  }

  /// Only the week's questions he answered wrong.
  void practiceWrong(int week, String label, List<int> ids) {
    practiceWeek(week, label);
    practiceWrongIds = ids;
    notifyListeners();
  }

  void clearPracticeWeek() {
    practiceWeekNo = null;
    practiceWeekName = null;
    practiceWrongIds = const [];
    notifyListeners();
  }

  void clearPracticeTopic() {
    practiceTopicId = null;
    practiceTopicName = null;
    notifyListeners();
  }

  void newModule() {
    _push();
    moduleEditorId = 0;
    notifyListeners();
  }

  void openQuestion(int id) {
    _push();
    questionEditorId = id;
    notifyListeners();
  }

  void newQuestion({int? moduleId, int? topicId, String? type}) {
    _push();
    questionEditorId = 0;
    presetModuleId = moduleId;
    presetTopicId = topicId;
    presetType = type;
    notifyListeners();
  }

  void openExam(int id) {
    _push();
    examEditorId = id;
    notifyListeners();
  }

  void newExam() {
    _push();
    examEditorId = 0;
    notifyListeners();
  }

  void openPaper(int examId) {
    _push();
    paperExamId = examId;
    notifyListeners();
  }

  void closePaper() => back();

  /// One step back, exactly: the page that was open before the current one.
  /// Used by every back arrow and by the phone's own back button.
  void back() {
    if (_frames.isNotEmpty) {
      _restore(_frames.removeLast());
      notifyListeners();
      return;
    }
    if (nav != 0) go(0);
  }

  void closeQuestion() => back();

  void closeEditor() => back();

  void refresh() {
    tick++;
    notifyListeners();
  }

  bool get inEditor =>
      bookModuleId != null ||
      moduleTopicsId != null ||
      topicQuestionsId != null ||
      weekPageNo != null ||
      topicHubId != null ||
      moduleEditorId != null ||
      topicPageId != null ||
      questionEditorId != null ||
      examEditorId != null ||
      paperExamId != null;
}

/// One page in the app's own history: everything needed to put it back exactly
/// as it was when the page above it closes.
class NavFrame {
  final int nav;
  final int? book;
  final int? topic;
  final int? moduleTopics;
  final int? topicQuestions;
  final int? weekPage;
  final int? topicHub;
  final int? questionEditor;
  final int? moduleEditor;
  final int? examEditor;
  final int? paperExam;
  final StudySession? lesson;
  final int? practiceTopic;
  final String? practiceTopicName;
  final int? search;
  const NavFrame({
    required this.nav,
    this.book,
    this.topic,
    this.moduleTopics,
    this.topicQuestions,
    this.weekPage,
    this.topicHub,
    this.questionEditor,
    this.moduleEditor,
    this.examEditor,
    this.paperExam,
    this.lesson,
    this.practiceTopic,
    this.practiceTopicName,
    this.search,
  });
}
