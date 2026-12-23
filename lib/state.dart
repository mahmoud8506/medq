import 'package:flutter/foundation.dart';

import 'auth.dart';
import 'db/dao.dart';
import 'models.dart';

/// Minimal app-level navigation and refresh state. Pages read data themselves
/// through [Dao] and rebuild when [tick] changes.
class AppState extends ChangeNotifier {
  static final AppState I = AppState._();
  AppState._();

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
    'Study plan',
    'More',
    'Schedule',
    'Semesters',
    'Semester',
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
    questionEditorId = null;
    examEditorId = null;
    paperExamId = null;
    notifyListeners();
  }

  int nav = 0;

  /// null when no editor is open. 0 means "new".
  int? moduleEditorId;
  int? questionEditorId;
  int? examEditorId;
  int? paperExamId;
  int? presetModuleId;
  int? presetTopicId;

  /// Set when Import is opened from inside a topic, so every row lands there.
  int? importModuleId;
  int? importTopicId;
  String? importTopicName;

  /// The topic page currently open, if any.
  int? topicPageId;

  /// The term page (course specification and teaching schedule).
  bool termPageOpen = false;

  void openTermPage() {
    termPageOpen = true;
    questionEditorId = null;
    moduleEditorId = null;
    examEditorId = null;
    paperExamId = null;
    notifyListeners();
  }

  void closeTermPage() {
    termPageOpen = false;
    notifyListeners();
  }

  /// Practice started from a topic page: limits the questions to that topic.
  int? practiceTopicId;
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

  void go(int index) {
    nav = index;
    moduleEditorId = null;
    topicPageId = null;
    termPageOpen = false;
    questionEditorId = null;
    examEditorId = null;
    paperExamId = null;
    notifyListeners();
  }

  void openImport({int? moduleId, int? topicId, String? topicName}) {
    importModuleId = moduleId;
    importTopicId = topicId;
    importTopicName = topicName;
    go(5);
  }

  void openModule(int id) {
    moduleEditorId = id;
    topicPageId = null;
    questionEditorId = null;
    notifyListeners();
  }

  /// The topic page: opened from a module's topic list.
  void openTopic(int id) {
    topicPageId = id;
    questionEditorId = null;
    moduleEditorId = null;
    notifyListeners();
  }

  void closeTopic() {
    topicPageId = null;
    notifyListeners();
  }

  /// Practice limited to one topic, started from the topic page.
  void practiceTopic(int topicId, String topicName) {
    practiceTopicId = topicId;
    practiceTopicName = topicName;
    nav = 3;
    moduleEditorId = null;
    topicPageId = null;
    questionEditorId = null;
    examEditorId = null;
    paperExamId = null;
    notifyListeners();
  }

  void clearPracticeTopic() {
    practiceTopicId = null;
    practiceTopicName = null;
    notifyListeners();
  }

  void newModule() {
    moduleEditorId = 0;
    notifyListeners();
  }

  void openQuestion(int id) {
    questionEditorId = id;
    notifyListeners();
  }

  void newQuestion({int? moduleId, int? topicId}) {
    questionEditorId = 0;
    presetModuleId = moduleId;
    presetTopicId = topicId;
    // The shell draws an editor above the topic and term pages, so those stay
    // open underneath and back returns to them.
    moduleEditorId = null;
    examEditorId = null;
    paperExamId = null;
    notifyListeners();
  }

  void openExam(int id) {
    examEditorId = id;
    paperExamId = null;
    notifyListeners();
  }

  void newExam() {
    examEditorId = 0;
    paperExamId = null;
    notifyListeners();
  }

  void openPaper(int examId) {
    paperExamId = examId;
    notifyListeners();
  }

  void closePaper() {
    paperExamId = null;
    notifyListeners();
  }

  /// One step back: the editor first, then the topic page, then the term page.
  /// Used by the back arrow and by the phone's own back button.
  void back() {
    if (questionEditorId != null || examEditorId != null || paperExamId != null || moduleEditorId != null) {
      questionEditorId = null;
      examEditorId = null;
      paperExamId = null;
      moduleEditorId = null;
      notifyListeners();
      return;
    }
    if (topicPageId != null) {
      topicPageId = null;
      notifyListeners();
      return;
    }
    if (termPageOpen) {
      termPageOpen = false;
      notifyListeners();
      return;
    }
    closeEditor();
  }

  void closeEditor() {
    moduleEditorId = null;
    topicPageId = null;
    questionEditorId = null;
    examEditorId = null;
    paperExamId = null;
    notifyListeners();
  }

  void refresh() {
    tick++;
    notifyListeners();
  }

  bool get inEditor =>
      termPageOpen ||
      moduleEditorId != null ||
      topicPageId != null ||
      questionEditorId != null ||
      examEditorId != null ||
      paperExamId != null;
}
