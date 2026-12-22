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
  ];

  User? user;
  bool get canEdit => user?.canEdit ?? true;
  bool get isAdmin => user?.isAdmin ?? true;

  void setUser(User u) {
    user = u;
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

  Future<int> newTerm(String name) async {
    final id = await Dao.addTerm(name);
    await setTerm(id);
    return id;
  }

  Future<int> copyCurrentTerm(String name) async {
    final source = currentTermId;
    if (source == null) return 0;
    final id = await Dao.copyTerm(source, name);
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

  void closeEditor() {
    moduleEditorId = null;
    questionEditorId = null;
    examEditorId = null;
    paperExamId = null;
    notifyListeners();
  }

  void refresh() {
    tick++;
    notifyListeners();
  }

  bool get inEditor => moduleEditorId != null || questionEditorId != null || examEditorId != null || paperExamId != null;
}
