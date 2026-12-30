import 'dart:convert';
import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

import '../answer_sheet.dart';
import '../models.dart';
import 'backend.dart';
import 'db.dart';

class QuestionFilter {
  final String query;
  final int? moduleId;
  final int? topicId;
  final String? type;
  final String? difficulty;
  final String? bloom;
  final String? tag;
  final bool onlyUnused;
  final bool onlyMissingExplanation;
  final int limit;

  const QuestionFilter({
    this.query = '',
    this.moduleId,
    this.topicId,
    this.type,
    this.difficulty,
    this.bloom,
    this.tag,
    this.onlyUnused = false,
    this.onlyMissingExplanation = false,
    this.limit = 400,
  });

  QuestionFilter copyWith({
    String? query,
    int? moduleId,
    int? topicId,
    String? type,
    String? difficulty,
    String? bloom,
    String? tag,
    bool? onlyUnused,
    bool? onlyMissingExplanation,
    bool clearModule = false,
    bool clearTopic = false,
    bool clearType = false,
    bool clearDifficulty = false,
    bool clearBloom = false,
    bool clearTag = false,
  }) {
    return QuestionFilter(
      query: query ?? this.query,
      moduleId: clearModule ? null : (moduleId ?? this.moduleId),
      topicId: clearTopic ? null : (topicId ?? this.topicId),
      type: clearType ? null : (type ?? this.type),
      difficulty: clearDifficulty ? null : (difficulty ?? this.difficulty),
      bloom: clearBloom ? null : (bloom ?? this.bloom),
      tag: clearTag ? null : (tag ?? this.tag),
      onlyUnused: onlyUnused ?? this.onlyUnused,
      onlyMissingExplanation: onlyMissingExplanation ?? this.onlyMissingExplanation,
      limit: limit,
    );
  }

  int get activeCount {
    var n = 0;
    if (moduleId != null) n++;
    if (topicId != null) n++;
    if (type != null) n++;
    if (difficulty != null) n++;
    if (bloom != null) n++;
    if (tag != null) n++;
    if (onlyUnused) n++;
    if (onlyMissingExplanation) n++;
    return n;
  }
}

class QuestionDraft {
  int? id;
  int? moduleId;
  int? topicId;
  String type;
  String? code;
  String text;
  String? textAr;
  String? explanation;
  String difficulty;
  String? bloom;
  double marks;
  double suggestedMin;
  String? caseText;
  String? modelAnswer;
  String? rubric;
  String? tags;
  int? loId;
  List<DraftOption> options;
  List<DraftSubpart> subparts;
  List<int>? imageBytes;

  QuestionDraft({
    this.id,
    this.moduleId,
    this.topicId,
    this.type = 'mcq',
    this.code,
    this.text = '',
    this.textAr,
    this.explanation,
    this.difficulty = 'medium',
    this.bloom = 'Understand',
    this.marks = 1,
    this.suggestedMin = 0,
    this.caseText,
    this.modelAnswer,
    this.rubric,
    this.tags,
    this.loId,
    List<DraftOption>? options,
    List<DraftSubpart>? subparts,
    this.imageBytes,
  })  : options = options ?? [DraftOption('A'), DraftOption('B'), DraftOption('C'), DraftOption('D')],
        subparts = subparts ?? [];
}

class DraftOption {
  String label;
  String text;
  bool correct;
  Uint8List? image;
  DraftOption(this.label, {this.text = '', this.correct = false, this.image});
}

class DraftSubpart {
  String prompt;
  double marks;
  String? modelAnswer;

  /// Choices that turn this sub-part into a multiple choice question.
  List<QOption> options;
  DraftSubpart({this.prompt = '', this.marks = 1, this.modelAnswer, this.options = const []});
}

/// What one search found, kept apart by where it lives so the page can group
/// the hits and open each one in the right place.
class SearchHits {
  final List<Question> questions;
  final List<Map<String, Object?>> chapters;
  final List<Map<String, Object?>> materials;
  final List<Map<String, Object?>> exams;

  const SearchHits({
    this.questions = const [],
    this.chapters = const [],
    this.materials = const [],
    this.exams = const [],
  });

  int get total => questions.length + chapters.length + materials.length + exams.length;
}

class Dao {
  static Future<Backend> get _db async => Db.backend();

  /// The term every screen is scoped to. Null shows every term.
  static int? activeTermId;

  static Future<List<Term>> terms() async {
    final db = await _db;
    final rows = await db.rawQuery('SELECT * FROM terms ORDER BY position ASC, id ASC');
    return rows
        .map((r) => Term(
              id: r['id'] as int,
              name: (r['name'] ?? '') as String,
              position: (r['position'] ?? 0) as int,
            ))
        .toList();
  }

  static Future<int> addTerm(String name,
      {String? university, String? faculty, String? department, String? year, String? code, String? startDate}) async {
    final db = await _db;
    final rows = await db.rawQuery('SELECT COALESCE(MAX(position), -1) + 1 AS p FROM terms');
    final pos = (rows.first['p'] as num).toInt();
    return db.insert('terms', {
      'name': name,
      'position': pos,
      'created_at': DateTime.now().toIso8601String(),
      'university': university,
      'faculty': faculty,
      'department': department,
      'year': year,
      'code': code,
      'start_date': startDate,
    });
  }

  /// The paper header saved on one term, if it has one.
  static Future<Map<String, String>> termHeader(int termId) async {
    final b = await _db;
    final rows = await b.select('terms', where: 'id = ?', whereArgs: [termId]);
    if (rows.isEmpty) return const {};
    final r = rows.first;
    return {
      'university': '${r['university'] ?? ''}',
      'faculty': '${r['faculty'] ?? ''}',
      'department': '${r['department'] ?? ''}',
      'year': '${r['year'] ?? ''}',
      'code': '${r['code'] ?? ''}',
      'start_date': '${r['start_date'] ?? ''}',
    };
  }

  static Future<void> setTermHeader(int termId,
      {String? university, String? faculty, String? department, String? year, String? code}) async {
    final b = await _db;
    await b.update('terms', {
      'university': university,
      'faculty': faculty,
      'department': department,
      'year': year,
      'code': code,
    }, where: 'id = ?', whereArgs: [termId]);
  }

  static Future<void> renameTerm(int id, String name) async {
    final db = await _db;
    await db.update('terms', {'name': name}, where: 'id = ?', whereArgs: [id]);
  }

  /// What a semester holds, so the delete confirmation can say exactly what
  /// will go with it instead of a vague warning.
  static Future<Map<String, int>> termContents(int termId) async {
    final db = await _db;
    Future<int> one(String sql, List<Object?> args) async {
      final r = await db.rawQuery(sql, args);
      if (r.isEmpty) return 0;
      return ((r.first.values.first as num?) ?? 0).toInt();
    }

    return {
      'modules': await one('SELECT COUNT(*) FROM modules WHERE term_id = ?', [termId]),
      'topics': await one(
          'SELECT COUNT(*) FROM topics t JOIN modules m ON m.id = t.module_id WHERE m.term_id = ?', [termId]),
      'questions': await one(
          'SELECT COUNT(*) FROM questions q LEFT JOIN modules m ON m.id = q.module_id '
          'WHERE q.term_id = ? OR m.term_id = ?',
          [termId, termId]),
      'sessions': await one(
          'SELECT COUNT(*) FROM study_sessions s JOIN study_plans p ON p.id = s.plan_id WHERE p.term_id = ?', [termId]),
      'exams': await one('SELECT COUNT(*) FROM exams WHERE term_id = ?', [termId]),
    };
  }

  /// Deleting a semester takes everything that belongs to it: its modules,
  /// topics, questions and their options, its exams and attempts, its plan and
  /// timetable sessions, its week states, course specifications, blueprint and
  /// exam days. Nothing is moved to another semester.
  static Future<void> deleteTerm(int id) async {
    final db = await _db;
    final left = await db.rawQuery('SELECT COUNT(*) AS n FROM terms');
    if (((left.first['n'] as num).toInt()) <= 1) return;
    final mods = await db.rawQuery('SELECT id FROM modules WHERE term_id = ?', [id]);
    final qids = <int>[];
    for (final m in mods) {
      final mid = m['id'] as int;
      final qs = await db.rawQuery('SELECT id FROM questions WHERE module_id = ?', [mid]);
      for (final q in qs) {
        qids.add(q['id'] as int);
      }
      await db.delete('questions', where: 'module_id = ?', whereArgs: [mid]);
      await db.delete('topics', where: 'module_id = ?', whereArgs: [mid]);
      await db.delete('materials', where: 'module_id = ?', whereArgs: [mid]);
    }
    final termQs = await db.rawQuery('SELECT id FROM questions WHERE term_id = ?', [id]);
    for (final q in termQs) {
      qids.add(q['id'] as int);
    }
    for (final qid in qids) {
      await db.delete('question_options', where: 'question_id = ?', whereArgs: [qid]);
      final subs = await db.rawQuery('SELECT id FROM question_subparts WHERE question_id = ?', [qid]);
      for (final sp in subs) {
        await db.delete('subpart_options', where: 'subpart_id = ?', whereArgs: [sp['id'] as int]);
      }
      await db.delete('question_subparts', where: 'question_id = ?', whereArgs: [qid]);
      await db.delete('reviews', where: 'question_id = ?', whereArgs: [qid]);
    }
    final exams = await db.rawQuery('SELECT id FROM exams WHERE term_id = ?', [id]);
    for (final e in exams) {
      final eid = e['id'] as int;
      final attempts = await db.rawQuery('SELECT id FROM attempts WHERE exam_id = ?', [eid]);
      for (final a in attempts) {
        await db.delete('attempt_answers', where: 'attempt_id = ?', whereArgs: [a['id'] as int]);
        await db.delete('attempts', where: 'id = ?', whereArgs: [a['id'] as int]);
      }
      await db.delete('exam_questions', where: 'exam_id = ?', whereArgs: [eid]);
      await db.delete('exam_forms', where: 'exam_id = ?', whereArgs: [eid]);
      await db.delete('exam_assignments', where: 'exam_id = ?', whereArgs: [eid]);
    }
    await db.delete('exams', where: 'term_id = ?', whereArgs: [id]);
    await db.delete('questions', where: 'term_id = ?', whereArgs: [id]);
    final plans = await db.rawQuery('SELECT id FROM study_plans WHERE term_id = ?', [id]);
    for (final p in plans) {
      await db.delete('study_sessions', where: 'plan_id = ?', whereArgs: [p['id'] as int]);
    }
    await db.delete('study_plans', where: 'term_id = ?', whereArgs: [id]);
    for (final qid in qids) {
      await db.delete('osce_stations', where: 'question_id = ?', whereArgs: [qid]);
      await db.delete('osce_checklist', where: 'question_id = ?', whereArgs: [qid]);
    }
    for (final table in const [
      'osce_station_types',
      'class_groups',
      'week_names',
      'term_weeks',
      'course_specs',
      'blueprint_targets',
      'learning_objectives',
      'exam_days',
      'term_files',
    ]) {
      await db.delete(table, where: 'term_id = ?', whereArgs: [id]);
    }
    await db.delete('modules', where: 'term_id = ?', whereArgs: [id]);
    await db.delete('terms', where: 'id = ?', whereArgs: [id]);
  }

  /// One term as plain JSON: its modules, topics, questions, options and
  /// sub-questions. The file can be moved to another machine and imported as a
  /// new term.
  static Future<Map<String, Object?>> exportTerm(int termId) async {
    final db = await _db;
    final term = await db.rawQuery('SELECT * FROM terms WHERE id = ?', [termId]);
    final modules = await db.rawQuery('SELECT * FROM modules WHERE term_id = ? ORDER BY position, id', [termId]);
    final out = <String, Object?>{
      'app': 'MedQ',
      'kind': 'term',
      'version': 1,
      'exported_at': DateTime.now().toIso8601String(),
      'term': term.isEmpty ? {'name': 'Term'} : term.first,
      'modules': <Object?>[],
    };
    final list = out['modules'] as List<Object?>;
    for (final m in modules) {
      final mid = m['id'] as int;
      final topics = await db.rawQuery('SELECT * FROM topics WHERE module_id = ? ORDER BY position, id', [mid]);
      final qs = await db.rawQuery('SELECT * FROM questions WHERE module_id = ? ORDER BY id', [mid]);
      final qList = <Object?>[];
      for (final q in qs) {
        final qid = q['id'] as int;
        final opts = await db.rawQuery('SELECT label, text, is_correct, position FROM question_options WHERE question_id = ? ORDER BY position', [qid]);
        final subs = await db.rawQuery('SELECT prompt, marks, model_answer, position FROM question_subparts WHERE question_id = ? ORDER BY position', [qid]);
        qList.add({...q, 'options': opts, 'subparts': subs});
      }
      list.add({...m, 'topics': topics, 'questions': qList});
    }
    return out;
  }

  /// Writes an exported term back as a brand new term, so the imported copy
  /// never touches the term it came from.
  static Future<int> importTerm(Map<String, Object?> data, String name) async {
    final db = await _db;
    final newId = await addTerm(name);
    final modules = (data['modules'] as List?) ?? const [];
    for (final raw in modules) {
      final m = (raw as Map).cast<String, Object?>();
      final newModuleId = await db.insert('modules', {
        'code': m['code'] ?? '',
        'name': m['name'] ?? 'Module',
        'description': m['description'],
        'color': m['color'] ?? '#8C5A2B',
        'position': m['position'] ?? 0,
        'folder_name': m['folder_name'],
        'created_at': DateTime.now().toIso8601String(),
        'term_id': newId,
      });
      final topicMap = <Object?, int>{};
      for (final rawT in (m['topics'] as List?) ?? const []) {
        final t = (rawT as Map).cast<String, Object?>();
        final id = await db.insert('topics', {
          'module_id': newModuleId,
          'name': t['name'] ?? 'Topic',
          'position': t['position'] ?? 0,
        });
        topicMap[t['id']] = id;
      }
      for (final rawQ in (m['questions'] as List?) ?? const []) {
        final q = (rawQ as Map).cast<String, Object?>();
        final newQid = await db.insert('questions', {
          'module_id': newModuleId,
          'topic_id': topicMap[q['topic_id']],
          'type': q['type'] ?? 'mcq',
          'code': q['code'],
          'text': q['text'] ?? '',
          'text_ar': q['text_ar'],
          'explanation': q['explanation'],
          'difficulty': q['difficulty'] ?? 'medium',
          'bloom': q['bloom'],
          'marks': q['marks'] ?? 1,
          'case_text': q['case_text'],
          'model_answer': q['model_answer'],
          'rubric': q['rubric'],
          'used_count': 0,
          'status': q['status'] ?? 'published',
          'created_at': DateTime.now().toIso8601String(),
          'term_id': newId,
        });
        for (final rawO in (q['options'] as List?) ?? const []) {
          final o = (rawO as Map).cast<String, Object?>();
          await db.insert('question_options', {
            'question_id': newQid,
            'label': o['label'] ?? '',
            'text': o['text'] ?? '',
            'is_correct': o['is_correct'] ?? 0,
            'position': o['position'] ?? 0,
          });
        }
        for (final rawS in (q['subparts'] as List?) ?? const []) {
          final sp = (rawS as Map).cast<String, Object?>();
          await db.insert('question_subparts', {
            'question_id': newQid,
            'prompt': sp['prompt'] ?? '',
            'marks': sp['marks'] ?? 1,
            'model_answer': sp['model_answer'],
            'position': sp['position'] ?? 0,
          });
        }
      }
    }
    return newId;
  }

  /// Copies a whole term: its modules, topics, questions, options and
  /// sub-questions, optionally its exams. The copy is independent afterwards.
  static Future<int> copyTerm(int sourceId, String name, {bool includeExams = false}) async {
    final db = await _db;
    final header = await termHeader(sourceId);
    final newId = await addTerm(name,
        university: header['university'],
        faculty: header['faculty'],
        department: header['department'],
        year: header['year'],
        code: header['code'],
        startDate: header['start_date']);
    final typeRows = await db.rawQuery('SELECT * FROM osce_station_types WHERE term_id = ?', [sourceId]);
    final typeMap = <int, int>{};
    for (final t in typeRows) {
      final newTypeId = await db.insert('osce_station_types', {
        'term_id': newId,
        'name': t['name'],
        'fields': t['fields'],
        'builtin': t['builtin'],
        'hidden': t['hidden'],
        'position': t['position'],
      });
      typeMap[t['id'] as int] = newTypeId;
    }
    final modules = await db.rawQuery('SELECT * FROM modules WHERE term_id = ? ORDER BY position, id', [sourceId]);
    final topicMap = <int, int>{};
    final moduleMap = <int, int>{};
    for (final m in modules) {
      final oldModuleId = m['id'] as int;
      final newModuleId = await db.insert('modules', {
        'code': m['code'],
        'name': m['name'],
        'description': m['description'],
        'color': m['color'],
        'position': m['position'],
        'folder_name': m['folder_name'],
        'created_at': DateTime.now().toIso8601String(),
        'term_id': newId,
      });
      moduleMap[oldModuleId] = newModuleId;
      final topics = await db.rawQuery('SELECT * FROM topics WHERE module_id = ? ORDER BY position, id', [oldModuleId]);
      for (final t in topics) {
        final newTopicId = await db.insert('topics', {
          'module_id': newModuleId,
          'name': t['name'],
          'position': t['position'],
        });
        topicMap[t['id'] as int] = newTopicId;
      }
      final qs = await db.rawQuery('SELECT * FROM questions WHERE module_id = ? ORDER BY id', [oldModuleId]);
      for (final q in qs) {
        final oldQid = q['id'] as int;
        final copy = Map<String, Object?>.from(q)
          ..remove('id')
          ..['module_id'] = newModuleId
          ..['topic_id'] = q['topic_id'] == null ? null : topicMap[q['topic_id'] as int]
          ..['term_id'] = newId
          ..['used_count'] = 0
          ..['created_at'] = DateTime.now().toIso8601String()
          ..['updated_at'] = null;
        final newQid = await db.insert('questions', copy);
        final opts = await db.rawQuery('SELECT * FROM question_options WHERE question_id = ? ORDER BY position', [oldQid]);
        for (final o in opts) {
          await db.insert('question_options', {
            'question_id': newQid,
            'label': o['label'],
            'text': o['text'],
            'is_correct': o['is_correct'],
            'position': o['position'],
          });
        }
        final station = await db.rawQuery('SELECT * FROM osce_stations WHERE question_id = ?', [oldQid]);
        for (final st in station) {
          final copyStation = Map<String, Object?>.from(st)
            ..remove('id')
            ..['question_id'] = newQid
            ..['type_id'] = st['type_id'] == null ? null : typeMap[st['type_id'] as int];
          await db.insert('osce_stations', copyStation);
        }
        final items = await db.rawQuery('SELECT * FROM osce_checklist WHERE question_id = ? ORDER BY position', [oldQid]);
        for (final it in items) {
          await db.insert('osce_checklist', {
            'question_id': newQid,
            'text': it['text'],
            'marks': it['marks'],
            'position': it['position'],
          });
        }
        final subs = await db.rawQuery('SELECT * FROM question_subparts WHERE question_id = ? ORDER BY position', [oldQid]);
        for (final sp in subs) {
          await db.insert('question_subparts', {
            'question_id': newQid,
            'prompt': sp['prompt'],
            'marks': sp['marks'],
            'model_answer': sp['model_answer'],
            'position': sp['position'],
          });
        }
      }
    }

    // Material: the files, links and their stored bytes come with the copy.
    for (final entry in topicMap.entries) {
      final oldTopic = entry.key;
      final newTopic = entry.value;
      final mats = await db.rawQuery('SELECT * FROM materials WHERE topic_id = ?', [oldTopic]);
      for (final mat in mats) {
        final copy = Map<String, Object?>.from(mat)
          ..remove('id')
          ..['topic_id'] = newTopic
          ..['module_id'] = await _moduleForTopic(db, newTopic);
        await db.insert('materials', copy);
      }
    }
    for (final m in modules) {
      final oldModuleId = m['id'] as int;
      final newModuleId = await db.rawQuery(
          'SELECT id FROM modules WHERE term_id = ? AND code = ? ORDER BY id DESC LIMIT 1', [newId, m['code']]);
      if (newModuleId.isEmpty) continue;
      final target = newModuleId.first['id'] as int;
      final moduleLevel = await db.rawQuery('SELECT * FROM materials WHERE module_id = ? AND topic_id IS NULL', [oldModuleId]);
      for (final mat in moduleLevel) {
        final copy = Map<String, Object?>.from(mat)
          ..remove('id')
          ..['module_id'] = target;
        await db.insert('materials', copy);
      }
    }

    // A copy carries the whole semester: its plan and timetable sessions, its
    // week names and week states, its exam days, its course specifications and
    // its blueprint. Each semester keeps its own copy, so editing one never
    // changes the other. Only a brand new semester starts empty.
    final groupRows = await db.rawQuery('SELECT * FROM class_groups WHERE term_id = ?', [sourceId]);
    final groupMap = <int, int>{};
    for (final g in groupRows) {
      final newGroupId = await db.insert('class_groups', {
        'term_id': newId,
        'name': g['name'],
        'student_count': g['student_count'],
        'position': g['position'],
      });
      groupMap[g['id'] as int] = newGroupId;
    }
    final plans = await db.rawQuery('SELECT * FROM study_plans WHERE term_id = ?', [sourceId]);
    for (final pl in plans) {
      final newPlan = await db.insert('study_plans', {
        'name': pl['name'],
        'term_id': newId,
        'created_at': DateTime.now().toIso8601String(),
      });
      final rows = await db.rawQuery('SELECT * FROM study_sessions WHERE plan_id = ?', [pl['id']]);
      for (final r in rows) {
        final copy = Map<String, Object?>.from(r)
          ..remove('id')
          ..['plan_id'] = newPlan
          ..['module_id'] = r['module_id'] == null ? null : moduleMap[r['module_id'] as int]
          ..['group_id'] = r['group_id'] == null ? null : groupMap[r['group_id'] as int];
        await db.insert('study_sessions', copy);
      }
    }
    for (final table in const ['week_names', 'term_weeks']) {
      final rows = await db.rawQuery('SELECT * FROM $table WHERE term_id = ?', [sourceId]);
      for (final r in rows) {
        final copy = Map<String, Object?>.from(r)
          ..remove('id')
          ..['term_id'] = newId;
        await db.insert(table, copy);
      }
    }
    final days = await db.rawQuery('SELECT * FROM exam_days WHERE term_id = ?', [sourceId]);
    for (final d in days) {
      await db.insert('exam_days', {
        'term_id': newId,
        'title': d['title'],
        'date': d['date'],
        'kind': d['kind'],
        'created_at': DateTime.now().toIso8601String(),
      });
    }
    final specs = await db.rawQuery('SELECT * FROM course_specs WHERE term_id = ?', [sourceId]);
    for (final r in specs) {
      final newModuleId = moduleMap[r['module_id'] as int];
      if (newModuleId == null) continue;
      await db.insert('course_specs', {
        'term_id': newId,
        'module_id': newModuleId,
        'objectives': r['objectives'],
        'ilos': r['ilos'],
        'content': r['content'],
        'methods': r['methods'],
        'assessment': r['assessment'],
      });
    }
    final targets = await db.rawQuery('SELECT * FROM blueprint_targets WHERE term_id = ?', [sourceId]);
    for (final r in targets) {
      final newTopicId = topicMap[r['topic_id'] as int];
      if (newTopicId == null) continue;
      await db.insert('blueprint_targets', {'term_id': newId, 'topic_id': newTopicId, 'count': r['count']});
    }
    final los = await db.rawQuery('SELECT * FROM learning_objectives WHERE term_id = ?', [sourceId]);
    for (final r in los) {
      await db.insert('learning_objectives', {
        'term_id': newId,
        'module_id': r['module_id'] == null ? null : moduleMap[r['module_id'] as int],
        'code': r['code'],
        'text': r['text'],
        'position': r['position'],
      });
    }
    final termFileRows = await db.rawQuery('SELECT * FROM term_files WHERE term_id = ?', [sourceId]);
    for (final f in termFileRows) {
      final copy = Map<String, Object?>.from(f)
        ..remove('id')
        ..['term_id'] = newId
        ..['created_at'] = DateTime.now().toIso8601String();
      await db.insert('term_files', copy);
    }
    return newId;
  }

  static Future<int> _moduleForTopic(dynamic db, int topicId) async {
    final rows = await db.rawQuery('SELECT module_id FROM topics WHERE id = ?', [topicId]);
    return rows.isEmpty ? 0 : (rows.first['module_id'] as int);
  }

  /// The three numbers the dashboard's quality card shows: questions with no
  /// explanation, MCQ/true-false with no correct option, and repeated text.
  static Future<Map<String, int>> bankQuality() async {
    final db = await _db;
    final t = activeTermId;
    Future<int> one(String sql) async {
      final rows = await db.rawQuery(sql, [t, t]);
      if (rows.isEmpty) return 0;
      return (rows.first.values.first as num?)?.toInt() ?? 0;
    }

    final noExplanation = await one(
        "SELECT COUNT(*) AS n FROM questions WHERE (? IS NULL OR term_id = ?) AND TRIM(COALESCE(explanation,'')) = ''");
    final noCorrect = await one(
        "SELECT COUNT(*) AS n FROM questions q WHERE (? IS NULL OR q.term_id = ?) AND q.type IN ('mcq','tf') "
        'AND NOT EXISTS (SELECT 1 FROM question_options o WHERE o.question_id = q.id AND o.is_correct = 1)');
    final duplicates = await one(
        'SELECT COUNT(*) AS n FROM (SELECT TRIM(LOWER(text)) x FROM questions WHERE (? IS NULL OR term_id = ?) '
        'GROUP BY x HAVING COUNT(*) > 1)');
    return {'no_explanation': noExplanation, 'no_correct': noCorrect, 'duplicates': duplicates};
  }

  static Future<Stats> stats() async {
    final db = await _db;
    Future<int> count(String sql, [List<Object?>? args]) async {
      final rows = await db.rawQuery(sql, args);
      return Sqflite.firstIntValue(rows) ?? 0;
    }

    final t = activeTermId;
    final questions = await count('SELECT COUNT(*) FROM questions WHERE (? IS NULL OR term_id = ?)', [t, t]);
    final withExpl = await count(
        "SELECT COUNT(*) FROM questions WHERE (? IS NULL OR term_id = ?) AND TRIM(COALESCE(explanation,'')) <> ''", [t, t]);
    final modules = await count('SELECT COUNT(*) FROM modules WHERE (? IS NULL OR term_id = ?)', [t, t]);
    final topics = await count(
        'SELECT COUNT(*) FROM topics tp JOIN modules m ON m.id = tp.module_id WHERE (? IS NULL OR m.term_id = ?)', [t, t]);
    final exams = await count('SELECT COUNT(*) FROM exams WHERE (? IS NULL OR term_id = ?)', [t, t]);
    final materials = await count(
        'SELECT COUNT(*) FROM materials mt JOIN modules m ON m.id = mt.module_id WHERE (? IS NULL OR m.term_id = ?)', [t, t]);

    final typeRows = await db.rawQuery(
        'SELECT type, COUNT(*) AS n FROM questions WHERE (? IS NULL OR term_id = ?) GROUP BY type', [t, t]);
    final diffRows = await db.rawQuery(
        'SELECT difficulty, COUNT(*) AS n FROM questions WHERE (? IS NULL OR term_id = ?) GROUP BY difficulty', [t, t]);
    final moduleRows = await modules_();

    final needsRows = await db.rawQuery('''
      SELECT q.*, m.name AS module_name, m.code AS module_code, t.name AS topic_name
      FROM questions q
      LEFT JOIN modules m ON m.id = q.module_id
      LEFT JOIN topics t ON t.id = q.topic_id
      WHERE (? IS NULL OR q.term_id = ?) AND (TRIM(COALESCE(q.explanation,'')) = '' OR q.topic_id IS NULL OR q.module_id IS NULL)
      ORDER BY q.id DESC LIMIT 8
    ''', [t, t]);

    return Stats(
      questions: questions,
      modules: modules,
      topics: topics,
      exams: exams,
      materials: materials,
      withExplanation: withExpl,
      byType: {for (final r in typeRows) (r['type'] as String): (r['n'] as int)},
      byDifficulty: {for (final r in diffRows) (r['difficulty'] as String): (r['n'] as int)},
      moduleRows: moduleRows,
      needsWork: needsRows.map(_questionFromRow).toList(),
    );
  }

  static Future<List<Module>> modules_({String query = ''}) async {
    final db = await _db;
    final conds = <String>[];
    final args = <Object?>[];
    if (activeTermId != null) conds.add('m.term_id = $activeTermId');
    if (query.trim().isNotEmpty) {
      conds.add('(m.name LIKE ? OR m.code LIKE ?)');
      args.addAll(['%${query.trim()}%', '%${query.trim()}%']);
    }
    final where = conds.isEmpty ? '' : 'WHERE ${conds.join(' AND ')}';
    final rows = await db.rawQuery('''
      SELECT m.*,
        (SELECT COUNT(*) FROM topics t WHERE t.module_id = m.id) AS topic_count,
        (SELECT COUNT(*) FROM questions q WHERE q.module_id = m.id) AS question_count,
        (SELECT COUNT(*) FROM materials mt WHERE mt.module_id = m.id) AS material_count,
        (SELECT COUNT(*) FROM questions q WHERE q.module_id = m.id AND TRIM(COALESCE(q.explanation,'')) <> '') AS with_expl
      FROM modules m $where
      ORDER BY m.position ASC, m.id ASC
    ''', args);
    return rows.map((r) => Module(
          id: r['id'] as int,
          code: (r['code'] ?? '') as String,
          name: (r['name'] ?? '') as String,
          description: r['description'] as String?,
          color: (r['color'] ?? '#4F46E5') as String,
          position: (r['position'] ?? 0) as int,
          topicCount: (r['topic_count'] ?? 0) as int,
          questionCount: (r['question_count'] ?? 0) as int,
          materialCount: (r['material_count'] ?? 0) as int,
          withExplanation: (r['with_expl'] ?? 0) as int,
          folderName: r['folder_name'] as String?,
          weekStart: (r['week_start'] as num?)?.toInt(),
          weekEnd: (r['week_end'] as num?)?.toInt(),
        )).toList();
  }

  static Future<List<Topic>> readerChapterSummaries(int moduleId) async {
    final db = await _db;
    final rows = await db.rawQuery('''
      SELECT t.id, t.module_id, t.name, t.position,
        (SELECT COUNT(*) FROM questions q WHERE q.topic_id = t.id) AS question_count
      FROM topics t WHERE t.module_id = ? ORDER BY t.position ASC, t.id ASC
    ''', [moduleId]);
    return rows
        .map((r) => Topic(
              id: r['id'] as int,
              moduleId: r['module_id'] as int,
              name: (r['name'] ?? '') as String,
              position: (r['position'] ?? 0) as int,
              questionCount: (r['question_count'] ?? 0) as int,
            ))
        .toList();
  }

  /// Summaries with body lengths for pagination. Bodies are never returned.
  static Future<List<Topic>> readerChapters(int moduleId) async {
    final db = await _db;
    final rows = await db.rawQuery('''
      SELECT t.id, t.module_id, t.name, t.position,
        length(trim(coalesce(t.body, ''))) AS body_length,
        (SELECT COUNT(*) FROM questions q WHERE q.topic_id = t.id) AS question_count
      FROM topics t WHERE t.module_id = ? ORDER BY t.position ASC, t.id ASC
    ''', [moduleId]);
    return rows
        .map((r) => Topic(
              id: r['id'] as int,
              moduleId: r['module_id'] as int,
              name: (r['name'] ?? '') as String,
              position: (r['position'] ?? 0) as int,
              questionCount: (r['question_count'] ?? 0) as int,
              bodyLength: (r['body_length'] ?? 0) as int,
            ))
        .toList();
  }

  /// Metadata for one chapter, without reading its body.
  static Future<Topic?> readerTopic(int id) async {
    final db = await _db;
    final rows = await db.rawQuery('''
      SELECT t.id, t.module_id, t.name, t.position,
        (SELECT COUNT(*) FROM questions q WHERE q.topic_id = t.id) AS question_count
      FROM topics t WHERE t.id = ?
    ''', [id]);
    if (rows.isEmpty) return null;
    final r = rows.first;
    return Topic(
      id: r['id'] as int,
      moduleId: r['module_id'] as int,
      name: (r['name'] ?? '') as String,
      position: (r['position'] ?? 0) as int,
      questionCount: (r['question_count'] ?? 0) as int,
    );
  }

  /// Read the selected chapter's text after the reader metadata frame appears.
  static Future<String?> topicBody(int id) async {
    final db = await _db;
    final rows = await db.rawQuery('SELECT body FROM topics WHERE id = ?', [id]);
    return rows.isEmpty ? null : rows.first['body'] as String?;
  }

  static Future<List<Topic>> topics(int moduleId) async {
    final db = await _db;
    final rows = await db.rawQuery('''
      SELECT t.*, (SELECT COUNT(*) FROM questions q WHERE q.topic_id = t.id) AS question_count
      FROM topics t WHERE t.module_id = ? ORDER BY t.position ASC, t.id ASC
    ''', [moduleId]);
    return rows
        .map((r) => Topic(
              id: r['id'] as int,
              moduleId: r['module_id'] as int,
              name: (r['name'] ?? '') as String,
              position: (r['position'] ?? 0) as int,
              questionCount: (r['question_count'] ?? 0) as int,
              body: r['body'] as String?,
              weekNo: (r['week_no'] as num?)?.toInt(),
            ))
        .toList();
  }

  /// One topic by id, with its question count.
  static Future<Topic?> topic(int id) async {
    final db = await _db;
    final rows = await db.rawQuery('''
      SELECT t.*, (SELECT COUNT(*) FROM questions q WHERE q.topic_id = t.id) AS question_count
      FROM topics t WHERE t.id = ?
    ''', [id]);
    if (rows.isEmpty) return null;
    final r = rows.first;
    return Topic(
      id: r['id'] as int,
      moduleId: r['module_id'] as int,
      name: (r['name'] ?? '') as String,
      position: (r['position'] ?? 0) as int,
      questionCount: (r['question_count'] ?? 0) as int,
      body: r['body'] as String?,
      weekNo: (r['week_no'] as num?)?.toInt(),
    );
  }

  /// Spaced repetition: a wrong answer brings the question back tomorrow,
  /// a right one pushes it further out (1, 3, 7, 14, 30 days).
  static const _spacedDays = [1, 3, 7, 14, 30];

  /// The streak after an answer: one step further out when it is right, back
  /// to the start when it is wrong.
  static int nextStreak(int streak, bool correct) => correct ? streak + 1 : 0;

  /// How many days out an answer puts the question, from the streak it leaves.
  static int reviewDays(int streak) =>
      _spacedDays[streak.clamp(0, _spacedDays.length - 1)];

  /// What went wrong the last time the review row could not be written, so the
  /// page can say so instead of the session closing. Null when it went in.
  static String? lastReviewError;

  static Future<void> recordReview(int questionId, bool correct) async {
    final db = await _db;
    final rows = await db.rawQuery('SELECT streak FROM reviews WHERE question_id = ?', [questionId]);
    final streak = nextStreak(
        rows.isEmpty ? 0 : (rows.first['streak'] as num).toInt(), correct);
    final due = DateTime.now()
        .add(Duration(days: correct ? reviewDays(streak) : 1))
        .toIso8601String();
    final now = DateTime.now().toIso8601String();
    // INSERT OR REPLACE, not "INSERT ... ON CONFLICT ... DO UPDATE". The
    // upsert needs SQLite 3.24, and the phone's own SQLite can be older: on
    // 3.22 it is a syntax error at "ON", which closed the app on the first
    // answer of a practice. INSERT OR REPLACE has existed in every SQLite
    // there has ever been, and it loses nothing here: the reviews table is
    // these four columns and all four are written every time. One statement,
    // so it is atomic without needing a transaction.
    await db.rawQuery(
      'INSERT OR REPLACE INTO reviews(question_id, due_at, streak, updated_at) '
      'VALUES(?,?,?,?)',
      [questionId, due, streak, now],
    );
  }

  static Future<int> dueCount() async {
    final db = await _db;
    final t = activeTermId;
    final rows = await db.rawQuery('''
      SELECT COUNT(*) AS n FROM reviews r JOIN questions q ON q.id = r.question_id
      WHERE r.due_at <= ? AND (? IS NULL OR q.term_id = ?)
    ''', [DateTime.now().toIso8601String(), t, t]);
    return (rows.first['n'] as num).toInt();
  }

  static Future<List<Question>> dueQuestions({int limit = 60}) async {
    final db = await _db;
    final t = activeTermId;
    final rows = await db.rawQuery('''
      SELECT q.*, m.name AS module_name, m.code AS module_code, tp.name AS topic_name
      FROM reviews r
      JOIN questions q ON q.id = r.question_id
      LEFT JOIN modules m ON m.id = q.module_id
      LEFT JOIN topics tp ON tp.id = q.topic_id
      WHERE r.due_at <= ? AND (? IS NULL OR q.term_id = ?)
      ORDER BY r.due_at ASC
      LIMIT $limit
    ''', [DateTime.now().toIso8601String(), t, t]);
    return rows.map(_questionFromRow).toList();
  }

  /// One word across the whole app: the questions, the chapter text, the
  /// materials and the exams. A title match comes before a match buried in the
  /// text, and every list is trimmed to [limit] so the page stays quick.
  static Future<SearchHits> searchAll(String query, {int limit = 25}) async {
    final word = query.trim();
    if (word.isEmpty) return const SearchHits();
    final db = await _db;
    final like = '%$word%';
    final t = activeTermId;
    final chapters = await db.rawQuery("""
      SELECT tp.id AS id, tp.name AS name, COALESCE(tp.body,'') AS body,
             COALESCE(m.name,'') AS module_name, COALESCE(m.code,'') AS module_code
      FROM topics tp LEFT JOIN modules m ON m.id = tp.module_id
      WHERE (tp.name LIKE ? OR COALESCE(tp.body,'') LIKE ?)
        AND (? IS NULL OR m.term_id = ? OR m.term_id IS NULL)
      ORDER BY (tp.name LIKE ?) DESC, tp.name ASC
      LIMIT $limit
    """, [like, like, t, t, like]);
    final materials = await db.rawQuery("""
      SELECT mt.id AS id, mt.title AS title, COALESCE(mt.mime_type,'') AS mime_type,
             COALESCE(m.name,'') AS module_name, mt.module_id AS module_id
      FROM materials mt LEFT JOIN modules m ON m.id = mt.module_id
      WHERE mt.title LIKE ? AND (? IS NULL OR m.term_id = ? OR m.term_id IS NULL)
      ORDER BY mt.title ASC
      LIMIT $limit
    """, [like, t, t]);
    final exams = await db.rawQuery("""
      SELECT e.id AS id, e.title AS title, COALESCE(e.code,'') AS code,
             e.duration_min AS duration_min, COALESCE(e.kind,'exam') AS kind
      FROM exams e
      WHERE (e.title LIKE ? OR COALESCE(e.code,'') LIKE ?)
        AND (? IS NULL OR e.term_id = ? OR e.term_id IS NULL)
      ORDER BY e.id DESC
      LIMIT $limit
    """, [like, like, t, t]);
    final found = await questions(QuestionFilter(query: word, limit: limit));
    return SearchHits(
      questions: found,
      chapters: chapters,
      materials: materials,
      exams: exams,
    );
  }

  /// The references printed at the end of a chapter (WHO, RCOG, ACOG, a
  /// textbook), kept per chapter so they travel with it into the exports.
  static Future<String> chapterReferences(int topicId) async =>
      (await setting('chapter_refs_$topicId')) ?? '';

  static Future<void> setChapterReferences(int topicId, String text) =>
      setSetting('chapter_refs_$topicId', text.trim());

  /// Chapters with how many questions each one carries, heaviest first. This
  /// is what the review plan lays out over the days before an exam.
  static Future<List<Map<String, Object?>>> topicsForPlan() async {
    final db = await _db;
    final t = activeTermId;
    return db.rawQuery("""
      SELECT tp.id AS id, tp.name AS name, m.id AS module_id,
             COALESCE(m.name,'') AS module_name, COUNT(q.id) AS n
      FROM topics tp
      LEFT JOIN modules m ON m.id = tp.module_id
      LEFT JOIN questions q ON q.topic_id = tp.id
      WHERE (? IS NULL OR m.term_id = ? OR m.term_id IS NULL)
      GROUP BY tp.id
      HAVING COUNT(q.id) > 0
      ORDER BY n DESC, tp.name ASC
    """, [t, t]);
  }

  /// The questions students get wrong most often, with how many times each was
  /// answered and how many of those were wrong. This is what an exam draws on
  /// when it takes a few from the ones that are missed.
  static Future<List<Map<String, Object?>>> mostMissed({int limit = 20, int? moduleId, int? topicId}) async {
    final db = await _db;
    final t = activeTermId;
    final where = <String>['aa.is_correct IS NOT NULL'];
    final args = <Object?>[];
    if (moduleId != null) {
      where.add('q.module_id = ?');
      args.add(moduleId);
    }
    if (topicId != null) {
      where.add('q.topic_id = ?');
      args.add(topicId);
    }
    if (t != null) {
      where.add('q.term_id = ?');
      args.add(t);
    }
    return db.rawQuery("""
      SELECT q.id AS id, q.text AS text, COALESCE(m.name,'') AS module_name,
             COALESCE(tp.name,'') AS topic_name,
             COUNT(*) AS seen,
             SUM(CASE WHEN aa.is_correct = 0 THEN 1 ELSE 0 END) AS missed
      FROM attempt_answers aa
      JOIN questions q ON q.id = aa.question_id
      LEFT JOIN modules m ON m.id = q.module_id
      LEFT JOIN topics tp ON tp.id = q.topic_id
      WHERE ${where.join(' AND ')}
      GROUP BY q.id
      HAVING SUM(CASE WHEN aa.is_correct = 0 THEN 1 ELSE 0 END) > 0
      ORDER BY missed DESC, seen DESC
      LIMIT $limit
    """, args);
  }

  /// Accuracy per module, per question type and the ten weakest questions,
  /// all from the recorded answers and scoped to the active term.
  static Future<Map<String, Object?>> analytics() async {
    final db = await _db;
    final t = activeTermId;
    Future<List<Map<String, Object?>>> group(String column) => db.rawQuery("""
      SELECT $column AS label, COUNT(*) AS n, SUM(CASE WHEN aa.is_correct = 1 THEN 1 ELSE 0 END) AS correct
      FROM attempt_answers aa
      JOIN questions q ON q.id = aa.question_id
      LEFT JOIN modules m ON m.id = q.module_id
      WHERE (? IS NULL OR q.term_id = ?)
      GROUP BY $column
      ORDER BY n DESC
    """, [t, t]);
    final byModule = await group("COALESCE(m.name, 'No module')");
    final byType = await group("q.type");
    final weak = await db.rawQuery("""
      SELECT q.id, q.text, q.type, COUNT(*) AS n,
             SUM(CASE WHEN aa.is_correct = 1 THEN 1 ELSE 0 END) AS correct
      FROM attempt_answers aa
      JOIN questions q ON q.id = aa.question_id
      WHERE (? IS NULL OR q.term_id = ?)
      GROUP BY q.id
      ORDER BY (CAST(SUM(CASE WHEN aa.is_correct = 1 THEN 1 ELSE 0 END) AS REAL) / COUNT(*)) ASC, n DESC
      LIMIT 10
    """, [t, t]);
    final attempts = await db.rawQuery("""
      SELECT COUNT(*) AS n, COALESCE(AVG(CASE WHEN total > 0 THEN score * 100.0 / total END), 0) AS avg
      FROM attempts WHERE finished_at IS NOT NULL
    """);
    return {
      'byModule': byModule,
      'byType': byType,
      'weak': weak,
      'attempts': attempts.isEmpty ? 0 : (attempts.first['n'] as num).toInt(),
      'average': attempts.isEmpty ? 0.0 : (attempts.first['avg'] as num).toDouble(),
    };
  }

  static Future<List<Question>> questions(QuestionFilter f) async {
    final db = await _db;
    final where = <String>[];
    final args = <Object?>[];
    if (f.query.trim().isNotEmpty) {
      final q = '%${f.query.trim()}%';
      where.add("(q.text LIKE ? OR q.code LIKE ? OR COALESCE(q.text_ar,'') LIKE ? OR COALESCE(q.explanation,'') LIKE ?)");
      args.addAll([q, q, q, q]);
    }
    if (f.moduleId != null) {
      where.add('q.module_id = ?');
      args.add(f.moduleId);
    }
    if (f.topicId != null) {
      where.add('q.topic_id = ?');
      args.add(f.topicId);
    }
    if (f.type != null) {
      where.add('q.type = ?');
      args.add(f.type);
    }
    if (f.difficulty != null) {
      where.add('q.difficulty = ?');
      args.add(f.difficulty);
    }
    if (f.bloom != null) {
      where.add('q.bloom = ?');
      args.add(f.bloom);
    }
    if (f.tag != null) {
      where.add("(',' || REPLACE(COALESCE(q.tags,''), ' ', '') || ',') LIKE ?");
      args.add('%,${f.tag},');
    }
    if (activeTermId != null) {
      where.add('q.term_id = ?');
      args.add(activeTermId);
    }
    if (f.onlyUnused) where.add('q.used_count = 0');
    if (f.onlyMissingExplanation) where.add("TRIM(COALESCE(q.explanation,'')) = ''");
    final clause = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final rows = await db.rawQuery('''
      SELECT q.*, m.name AS module_name, m.code AS module_code, t.name AS topic_name
      FROM questions q
      LEFT JOIN modules m ON m.id = q.module_id
      LEFT JOIN topics t ON t.id = q.topic_id
      $clause
      ORDER BY q.id DESC
      LIMIT ${f.limit}
    ''', args);
    return rows.map(_questionFromRow).toList();
  }

  static Future<Question?> question(int id) async {
    final db = await _db;
    final rows = await db.rawQuery('''
      SELECT q.*, m.name AS module_name, m.code AS module_code, t.name AS topic_name
      FROM questions q
      LEFT JOIN modules m ON m.id = q.module_id
      LEFT JOIN topics t ON t.id = q.topic_id
      WHERE q.id = ?
    ''', [id]);
    if (rows.isEmpty) return null;
    final q = _questionFromRow(rows.first);
    final optionRows = await db.select('question_options', where: 'question_id = ?', whereArgs: [id], orderBy: 'position ASC');
    final subRows = await db.select('question_subparts', where: 'question_id = ?', whereArgs: [id], orderBy: 'position ASC');
    return Question(
      id: q.id,
      moduleId: q.moduleId,
      topicId: q.topicId,
      type: q.type,
      code: q.code,
      text: q.text,
      textAr: q.textAr,
      explanation: q.explanation,
      difficulty: q.difficulty,
      bloom: q.bloom,
      marks: q.marks,
      suggestedMin: q.suggestedMin,
      usedCount: q.usedCount,
      status: q.status,
      moduleName: q.moduleName,
      moduleCode: q.moduleCode,
      topicName: q.topicName,
      caseText: q.caseText,
      modelAnswer: q.modelAnswer,
      rubric: q.rubric,
      tags: q.tags,
      image: q.image,
      options: optionRows
          .map((r) => QOption(
                id: r['id'] as int,
                label: (r['label'] ?? '') as String,
                text: (r['text'] ?? '') as String,
                isCorrect: (r['is_correct'] ?? 0) == 1,
                image: _bytes(r['image']),
              ))
          .toList(),
      subparts: [
        for (final r in subRows)
          QSubpart(
            id: r['id'] as int,
            prompt: (r['prompt'] ?? '') as String,
            modelAnswer: r['model_answer'] as String?,
            marks: ((r['marks'] ?? 1) as num).toDouble(),
            options: await _subpartOptions(db, r['id'] as int),
          )
      ],
    );
  }

  /// The choices of one sub-part, in the order they were written.
  static Future<List<QOption>> _subpartOptions(dynamic db, int subpartId) async {
    final rows = await db.rawQuery(
        'SELECT id, label, text, is_correct FROM subpart_options WHERE subpart_id = ? ORDER BY position, id', [subpartId]);
    return [
      for (final r in rows)
        QOption(
          id: r['id'] as int,
          label: (r['label'] ?? '') as String,
          text: (r['text'] ?? '') as String,
          isCorrect: (r['is_correct'] ?? 0) == 1,
        )
    ];
  }

  /// sqlite hands a BLOB back as bytes; keep it in one shape for the UI.
  static Uint8List? _bytes(Object? v) {
    if (v == null) return null;
    if (v is Uint8List) return v;
    if (v is List<int>) return Uint8List.fromList(v);
    return null;
  }

  static Question _questionFromRow(Map<String, Object?> r) {
    return Question(
      image: _bytes(r['image']),
      id: r['id'] as int,
      moduleId: r['module_id'] as int?,
      topicId: r['topic_id'] as int?,
      type: (r['type'] ?? 'mcq') as String,
      code: r['code'] as String?,
      text: (r['text'] ?? '') as String,
      textAr: r['text_ar'] as String?,
      explanation: r['explanation'] as String?,
      difficulty: (r['difficulty'] ?? 'medium') as String,
      bloom: r['bloom'] as String?,
      marks: ((r['marks'] ?? 1) as num).toDouble(),
      suggestedMin: ((r['suggested_min'] ?? 0) as num).toDouble(),
      usedCount: (r['used_count'] ?? 0) as int,
      status: (r['status'] ?? 'published') as String,
      moduleName: r['module_name'] as String?,
      moduleCode: r['module_code'] as String?,
      topicName: r['topic_name'] as String?,
      caseText: r['case_text'] as String?,
      modelAnswer: r['model_answer'] as String?,
      rubric: r['rubric'] as String?,
      tags: r['tags'] as String?,
      loId: r['lo_id'] as int?,
    );
  }

  /// Every tag in use in the active term, sorted, for the bank filter.
  // ------------------------------------------------------------- study plan

  static Future<List<StudyPlan>> studyPlans() async {
    final b = await _db;
    // Each term has its own table, so the plan list follows the active term.
    final rows = await b.select(
      'study_plans',
      where: activeTermId == null ? null : 'term_id = ?',
      whereArgs: activeTermId == null ? null : [activeTermId],
      orderBy: 'id ASC',
    );
    return [for (final r in rows) StudyPlan(id: r['id'] as int, name: (r['name'] ?? '') as String)];
  }

  static Future<int> createStudyPlan(String name) async {
    final b = await _db;
    return b.insert('study_plans', {
      'name': name,
      'term_id': activeTermId,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  static Future<void> renameStudyPlan(int id, String name) async {
    final b = await _db;
    await b.update('study_plans', {'name': name}, where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> deleteStudyPlan(int id) async {
    final b = await _db;
    await b.delete('study_sessions', where: 'plan_id = ?', whereArgs: [id]);
    await b.delete('study_plans', where: 'id = ?', whereArgs: [id]);
  }

  // ------------------------------------------------------ course specification

  /// Files attached to a term itself (the course specification and friends).
  static Future<List<Map<String, Object?>>> termFiles(int termId) async {
    final b = await _db;
    return b.select('term_files', where: 'term_id = ?', whereArgs: [termId], orderBy: 'id DESC');
  }

  static Future<int> addTermFile({
    required int termId,
    required String title,
    String? filename,
    String? mimeType,
    List<int> bytes = const [],
    String? filePath,
  }) async {
    final b = await _db;
    return b.insert('term_files', {
      'term_id': termId,
      'title': title,
      'filename': filename,
      'mime_type': mimeType,
      'size_bytes': bytes.length,
      'data': bytes.isEmpty ? null : bytes,
      'file_path': filePath,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  static Future<List<int>?> termFileBytes(int id) async {
    final b = await _db;
    final rows = await b.select('term_files', columns: ['data'], where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    final data = rows.first['data'];
    return data is List<int> ? data : null;
  }

  static Future<void> setTermStart(int termId, String isoDate) async {
    final b = await _db;
    await b.update('terms', {'start_date': isoDate}, where: 'id = ?', whereArgs: [termId]);
  }

  static Future<Map<int, String>> weekNames(int termId) async {
    final b = await _db;
    final rows = await b.select('week_names', where: 'term_id = ?', whereArgs: [termId]);
    return {for (final r in rows) (r['week_no'] as int): (r['name'] ?? '') as String};
  }

  static Future<void> setWeekName(int termId, int weekNo, String name) async {
    final b = await _db;
    final rows = await b.select('week_names', where: 'term_id = ? AND week_no = ?', whereArgs: [termId, weekNo]);
    if (rows.isEmpty) {
      if (name.trim().isEmpty) return;
      await b.insert('week_names', {'term_id': termId, 'week_no': weekNo, 'name': name.trim()});
      return;
    }
    await b.update('week_names', {'name': name.trim()}, where: 'id = ?', whereArgs: [rows.first['id']]);
  }

  // ------------------------------------------------------------------ osce

  static const osceSeedTypes = <(String, String)>[
    ('Consultation / history', 'patient'),
    ('Clinical examination', 'patient'),
    ('Practical / procedural skills', 'equipment'),
    ('Data interpretation', 'attachment'),
    ('Static question', ''),
  ];

  /// The semester's station types: the five standard ones are written once,
  /// and anything the person adds or hides sits beside them.
  static Future<List<StationType>> stationTypes([int? termId]) async {
    final b = await _db;
    final id = termId ?? activeTermId;
    if (id == null) return const [];
    final existing = await b.select('osce_station_types', where: 'term_id = ?', whereArgs: [id], orderBy: 'position ASC, id ASC');
    if (existing.isEmpty) {
      var position = 0;
      for (final (name, fields) in osceSeedTypes) {
        await b.insert('osce_station_types', {
          'term_id': id,
          'name': name,
          'fields': fields,
          'builtin': 1,
          'hidden': 0,
          'position': position++,
        });
      }
      return stationTypes(id);
    }
    return [
      for (final r in existing)
        StationType(
          id: r['id'] as int,
          termId: r['term_id'] as int?,
          name: (r['name'] ?? '') as String,
          fields: ((r['fields'] ?? '') as String).split(',').where((f) => f.trim().isNotEmpty).toSet(),
          builtin: (r['builtin'] ?? 0) == 1,
          hidden: (r['hidden'] ?? 0) == 1,
        ),
    ];
  }

  static Future<int> saveStationType({
    int? id,
    int? termId,
    required String name,
    Set<String> fields = const {},
    bool hidden = false,
  }) async {
    final b = await _db;
    final tid = termId ?? activeTermId;
    final csv = fields.where((f) => f.trim().isNotEmpty).join(',');
    if (id == null || id == 0) {
      final rows = tid == null ? <Map<String, Object?>>[] : await b.select('osce_station_types', where: 'term_id = ?', whereArgs: [tid]);
      return b.insert('osce_station_types', {
        'term_id': tid,
        'name': name.trim(),
        'fields': csv,
        'builtin': 0,
        'hidden': hidden ? 1 : 0,
        'position': rows.length,
      });
    }
    await b.update('osce_station_types', {'name': name.trim(), 'fields': csv, 'hidden': hidden ? 1 : 0},
        where: 'id = ?', whereArgs: [id]);
    return id;
  }

  static Future<void> deleteStationType(int id) async {
    final b = await _db;
    final rows = await b.select('osce_station_types', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return;
    if ((rows.first['builtin'] ?? 0) == 1) {
      // A standard type is hidden, never removed, so old stations keep meaning.
      await b.update('osce_station_types', {'hidden': 1}, where: 'id = ?', whereArgs: [id]);
      return;
    }
    await b.update('osce_stations', {'type_id': null}, where: 'type_id = ?', whereArgs: [id]);
    await b.delete('osce_station_types', where: 'id = ?', whereArgs: [id]);
  }

  static Future<OsceStation?> osceStation(int questionId) async {
    final b = await _db;
    final rows = await b.select('osce_stations', where: 'question_id = ?', whereArgs: [questionId]);
    final items = await b.select('osce_checklist', where: 'question_id = ?', whereArgs: [questionId], orderBy: 'position ASC, id ASC');
    final checklist = [
      for (final r in items)
        OsceItem(id: r['id'] as int, text: (r['text'] ?? '') as String, marks: ((r['marks'] ?? 0) as num).toDouble()),
    ];
    if (rows.isEmpty) return null;
    final r = rows.first;
    return OsceStation(
      questionId: questionId,
      stationNo: '${r['station_no'] ?? ''}',
      typeId: r['type_id'] as int?,
      objective: '${r['objective'] ?? ''}',
      venue: '${r['venue'] ?? ''}',
      minutes: (r['minutes'] ?? 0) as int,
      totalMarks: ((r['total_marks'] ?? 0) as num).toDouble(),
      resources: '${r['resources'] ?? ''}',
      opening: '${r['opening'] ?? ''}',
      scenario: '${r['scenario'] ?? ''}',
      patientName: '${r['patient_name'] ?? ''}',
      patientAge: '${r['patient_age'] ?? ''}',
      complaint: '${r['complaint'] ?? ''}',
      setting: '${r['setting'] ?? ''}',
      examinerInstructions: '${r['examiner_instructions'] ?? ''}',
      studentInstructions: '${r['student_instructions'] ?? ''}',
      attachmentName: '${r['attachment_name'] ?? ''}',
      attachment: _bytes(r['attachment']),
      checklist: checklist,
    );
  }

  static Future<void> saveOsceStation(OsceStation s) async {
    final b = await _db;
    final values = <String, Object?>{
      'question_id': s.questionId,
      'station_no': s.stationNo,
      'type_id': s.typeId,
      'objective': s.objective,
      'venue': s.venue,
      'minutes': s.minutes,
      'total_marks': s.totalMarks,
      'resources': s.resources,
      'opening': s.opening,
      'scenario': s.scenario,
      'patient_name': s.patientName,
      'patient_age': s.patientAge,
      'complaint': s.complaint,
      'setting': s.setting,
      'examiner_instructions': s.examinerInstructions,
      'student_instructions': s.studentInstructions,
      'attachment_name': s.attachmentName,
      'attachment': s.attachment,
    };
    final rows = await b.select('osce_stations', where: 'question_id = ?', whereArgs: [s.questionId]);
    if (rows.isEmpty) {
      await b.insert('osce_stations', values);
    } else {
      await b.update('osce_stations', values, where: 'id = ?', whereArgs: [rows.first['id']]);
    }
    await b.delete('osce_checklist', where: 'question_id = ?', whereArgs: [s.questionId]);
    var position = 0;
    for (final item in s.checklist) {
      await b.insert('osce_checklist', {
        'question_id': s.questionId,
        'text': item.text,
        'marks': item.marks,
        'position': position++,
      });
    }
  }

  /// The teaching groups of one semester, in the order they were added.
  static Future<List<ClassGroup>> classGroups([int? termId]) async {
    final b = await _db;
    final id = termId ?? activeTermId;
    final rows = id == null
        ? <Map<String, Object?>>[]
        : await b.select('class_groups', where: 'term_id = ?', whereArgs: [id], orderBy: 'position ASC, id ASC');
    return [
      for (final r in rows)
        ClassGroup(
          id: r['id'] as int,
          termId: r['term_id'] as int?,
          name: (r['name'] ?? '') as String,
          studentCount: (r['student_count'] ?? 0) as int,
        ),
    ];
  }

  static Future<int> saveClassGroup({int? id, int? termId, required String name, int studentCount = 0}) async {
    final b = await _db;
    final tid = termId ?? activeTermId;
    if (id == null || id == 0) {
      final rows = tid == null
          ? <Map<String, Object?>>[]
          : await b.select('class_groups', where: 'term_id = ?', whereArgs: [tid]);
      return b.insert('class_groups', {
        'term_id': tid,
        'name': name.trim(),
        'student_count': studentCount,
        'position': rows.length,
      });
    }
    await b.update('class_groups', {'name': name.trim(), 'student_count': studentCount},
        where: 'id = ?', whereArgs: [id]);
    return id;
  }

  static Future<void> deleteClassGroup(int id) async {
    final b = await _db;
    await b.update('study_sessions', {'group_id': null}, where: 'group_id = ?', whereArgs: [id]);
    await b.delete('class_groups', where: 'id = ?', whereArgs: [id]);
  }

  /// The course specification of one module in one semester: what the module
  /// promises to teach and how it is marked. Empty when nobody filled it in.
  static Future<Map<String, String>> courseSpec(int termId, int moduleId) async {
    final b = await _db;
    final rows = await b.select('course_specs', where: 'term_id = ? AND module_id = ?', whereArgs: [termId, moduleId]);
    if (rows.isEmpty) return const {};
    final r = rows.first;
    return {
      for (final k in const ['objectives', 'ilos', 'content', 'methods', 'assessment']) k: '${r[k] ?? ''}',
    };
  }

  static Future<void> saveCourseSpec(int termId, int moduleId, Map<String, String> spec) async {
    final b = await _db;
    final rows = await b.select('course_specs', where: 'term_id = ? AND module_id = ?', whereArgs: [termId, moduleId]);
    final values = {
      'term_id': termId,
      'module_id': moduleId,
      'objectives': spec['objectives'] ?? '',
      'ilos': spec['ilos'] ?? '',
      'content': spec['content'] ?? '',
      'methods': spec['methods'] ?? '',
      'assessment': spec['assessment'] ?? '',
    };
    if (rows.isEmpty) {
      await b.insert('course_specs', values);
      return;
    }
    await b.update('course_specs', values, where: 'id = ?', whereArgs: [rows.first['id']]);
  }

  /// Every week's state - teaching, exam or holiday - for this semester only.
  static Future<Map<int, String>> weekKinds(int termId) async {
    final b = await _db;
    final rows = await b.select('term_weeks', where: 'term_id = ?', whereArgs: [termId]);
    return {for (final r in rows) (r['week_no'] as int): (r['kind'] ?? 'teaching') as String};
  }

  static Future<void> setWeekKind(int termId, int weekNo, String kind) async {
    final b = await _db;
    final rows = await b.select('term_weeks', where: 'term_id = ? AND week_no = ?', whereArgs: [termId, weekNo]);
    if (rows.isEmpty) {
      await b.insert('term_weeks', {'term_id': termId, 'week_no': weekNo, 'kind': kind});
      return;
    }
    await b.update('term_weeks', {'kind': kind}, where: 'id = ?', whereArgs: [rows.first['id']]);
  }

  /// The weeks whose dates were moved by hand, week number -> yyyy-mm-dd.
  static Future<Map<int, String>> weekStarts(int termId) async {
    final b = await _db;
    final rows = await b.select('week_names', where: 'term_id = ?', whereArgs: [termId]);
    return {
      for (final r in rows)
        if (((r['start_date'] as String?) ?? '').isNotEmpty) (r['week_no'] as int): r['start_date'] as String,
    };
  }

  /// Saves a week's own name and start date without touching the other weeks.
  static Future<void> setWeek(int termId, int weekNo, {String? name, String? startDate}) async {
    final b = await _db;
    final rows = await b.select('week_names', where: 'term_id = ? AND week_no = ?', whereArgs: [termId, weekNo]);
    if (rows.isEmpty) {
      await b.insert('week_names', {
        'term_id': termId,
        'week_no': weekNo,
        'name': (name ?? '').trim(),
        'start_date': startDate,
      });
      return;
    }
    await b.update(
      'week_names',
      {
        if (name != null) 'name': name.trim(),
        if (startDate != null) 'start_date': startDate,
      },
      where: 'id = ?',
      whereArgs: [rows.first['id']],
    );
  }

  /// Removes a week's own name and date, so it goes back to following the
  /// semester start date.
  static Future<void> clearWeek(int termId, int weekNo) async {
    final b = await _db;
    await b.delete('week_names', where: 'term_id = ? AND week_no = ?', whereArgs: [termId, weekNo]);
  }

  static Future<int?> planWeekCount(int termId) async => int.tryParse(await setting('plan_weeks_$termId') ?? '');

  static Future<void> setPlanWeekCount(int termId, int count) => setSetting('plan_weeks_$termId', '$count');

  static Future<void> updateExamDay(int id, {required String title, required String date, String kind = 'exam'}) async {
    final b = await _db;
    await b.update('exam_days', {'title': title, 'date': date, 'kind': kind}, where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> deleteTermFile(int id) async {
    final b = await _db;
    await b.delete('term_files', where: 'id = ?', whereArgs: [id]);
  }

  // ------------------------------------------------- learning objectives

  /// The term's learning objectives, with how many questions each one has.
  static Future<List<Map<String, Object?>>> learningObjectives({int? termId}) async {
    final db = await _db;
    final t = termId ?? activeTermId;
    final rows = await db.rawQuery('''
      SELECT lo.*, (SELECT COUNT(*) FROM questions q WHERE q.lo_id = lo.id) AS question_count
      FROM learning_objectives lo
      ${t == null ? '' : 'WHERE lo.term_id = $t'}
      ORDER BY lo.module_id ASC, lo.position ASC, lo.id ASC
    ''');
    return rows;
  }

  static Future<int> saveLearningObjective({int? id, int? termId, int? moduleId, String? code, required String text}) async {
    final db = await _db;
    final values = {
      'term_id': termId ?? activeTermId,
      'module_id': moduleId,
      'code': code,
      'text': text.trim(),
    };
    if (id == null) {
      final rows = await db.rawQuery('SELECT COALESCE(MAX(position), 0) + 1 AS p FROM learning_objectives');
      values['position'] = (rows.first['p'] as int?) ?? 1;
      return db.insert('learning_objectives', values);
    }
    await db.update('learning_objectives', values, where: 'id = ?', whereArgs: [id]);
    return id;
  }

  static Future<void> deleteLearningObjective(int id) async {
    final db = await _db;
    await db.update('questions', {'lo_id': null}, where: 'lo_id = ?', whereArgs: [id]);
    await db.delete('learning_objectives', where: 'id = ?', whereArgs: [id]);
  }

  /// Questions in this term that still have no objective.
  static Future<int> questionsWithoutObjective({int? termId}) async {
    final db = await _db;
    final t = termId ?? activeTermId;
    final rows = await db.rawQuery(
        'SELECT COUNT(*) AS c FROM questions WHERE lo_id IS NULL ${t == null ? '' : 'AND (term_id = $t OR term_id IS NULL)'}');
    return (rows.first['c'] as int?) ?? 0;
  }

  // ------------------------------------------------------------- blueprint

  /// How many questions the term's blueprint asks for, per topic.
  static Future<Map<int, int>> blueprintTargets(int termId) async {
    final b = await _db;
    final rows = await b.select('blueprint_targets', where: 'term_id = ?', whereArgs: [termId]);
    return {for (final r in rows) (r['topic_id'] as int): (r['count'] ?? 0) as int};
  }

  static Future<void> saveBlueprintTargets(int termId, Map<int, int> counts) async {
    final b = await _db;
    await b.delete('blueprint_targets', where: 'term_id = ?', whereArgs: [termId]);
    for (final entry in counts.entries) {
      if (entry.value <= 0) continue;
      await b.insert('blueprint_targets', {'term_id': termId, 'topic_id': entry.key, 'count': entry.value});
    }
  }

  // ------------------------------------------------------------------ weeks

  /// The modules of one week, each with the topics that fall in it and where
  /// the module sits in the term: a module that runs over two weeks shows the
  /// part this week is.
  static Future<List<WeekModule>> weekModules(int termId, int week) async {
    final mods = await modules_();
    final out = <WeekModule>[];
    for (final m in mods) {
      final start = m.weekStart;
      if (start == null) continue;
      final end = m.weekEnd ?? start;
      if (week < start || week > end) continue;
      final all = await topics(m.id);
      final parts = end < start ? 1 : end - start + 1;
      final part = week - start + 1;
      out.add(WeekModule(
        module: m,
        topics: _topicsInWeek(all, start, end, week),
        parts: parts,
        part: part,
        totalTopics: all.length,
        nextTopics: week < end ? _topicsInWeek(all, start, end, week + 1).length : 0,
      ));
    }
    return out;
  }

  /// A module's topics divided across the weeks it runs over: by their order,
  /// in equal parts, unless a topic was pinned to a week by hand.
  static List<Topic> _topicsInWeek(
      List<Topic> all, int start, int end, int week) {
    if (all.isEmpty) return const [];
    final parts = end < start ? 1 : end - start + 1;
    if (parts == 1) return all;
    final n = all.length;
    return [
      for (var i = 0; i < n; i++)
        if ((all[i].weekNo ?? (start + (i * parts ~/ n))) == week) all[i]
    ];
  }

  /// Every week of the term with what it holds, for the plan on Home.
  static Future<Map<int, WeekSummary>> weekSummaries(int termId) async {
    final mods = await modules_();
    final out = <int, WeekSummary>{};
    for (final m in mods) {
      final start = m.weekStart;
      if (start == null) continue;
      final end = m.weekEnd ?? start;
      final all = await topics(m.id);
      for (var w = start; w <= end; w++) {
        final inWeek = _topicsInWeek(all, start, end, w);
        final s = out.putIfAbsent(w, () => WeekSummary());
        s.modules += 1;
        s.topics += inWeek.length;
        s.questions += inWeek.fold<int>(0, (a, t) => a + t.questionCount);
        for (final t in inWeek) {
          if (await topicDone(t.id)) s.done += 1;
        }
        if (s.firstModule == null) s.firstModule = m.name;
      }
    }
    return out;
  }

  /// Places a module in the plan: the first and last week it runs through.
  static Future<void> saveModuleWeeks(int moduleId,
      {required int start, int? end}) async {
    final b = await _db;
    final last = end ?? start;
    await b.update('modules', {'week_start': start, 'week_end': last},
        where: 'id = ?', whereArgs: [moduleId]);
  }

  /// Pins a topic to a week, or lets it follow its module again when [week] is
  /// null.
  static Future<void> setTopicWeek(int topicId, int? week) async {
    final b = await _db;
    await b.update('topics', {'week_no': week},
        where: 'id = ?', whereArgs: [topicId]);
  }

  /// The course specification of one topic: the rows written for the topic
  /// itself, and the module's row under them wherever the topic has none.
  static Future<Map<String, String>> specForTopic(
      int termId, int moduleId, int topicId) async {
    final module = await courseSpec(termId, moduleId);
    final b = await _db;
    final rows = await b.select('course_specs',
        where: 'term_id = ? AND topic_id = ?', whereArgs: [termId, topicId]);
    if (rows.isEmpty) return module;
    final merged = Map<String, String>.from(module);
    for (final field in const ['objectives', 'ilos', 'content', 'methods', 'assessment']) {
      final value = (rows.first[field] ?? '') as String?;
      if (value != null && value.trim().isNotEmpty) merged[field] = value;
    }
    return merged;
  }

  /// The specification row written for the topic itself, without the module's
  /// values mixed in: this is what the topic editor shows and writes back.
  static Future<Map<String, String>> topicSpecRaw(
      int termId, int topicId) async {
    final b = await _db;
    final rows = await b.select('course_specs',
        where: 'term_id = ? AND topic_id = ?', whereArgs: [termId, topicId]);
    if (rows.isEmpty) return <String, String>{};
    final r = rows.first;
    return {
      for (final f in const ['objectives', 'ilos', 'content', 'methods', 'assessment'])
        f: ((r[f] ?? '') as String?) ?? '',
    };
  }

  /// Saves the specification rows of one topic.
  static Future<void> saveTopicSpec(
      int termId, int moduleId, int topicId, Map<String, String> values) async {
    final b = await _db;
    final rows = await b.select('course_specs',
        where: 'term_id = ? AND topic_id = ?', whereArgs: [termId, topicId]);
    final data = {
      'term_id': termId,
      'module_id': moduleId,
      'topic_id': topicId,
      'objectives': values['objectives'] ?? '',
      'ilos': values['ilos'] ?? '',
      'content': values['content'] ?? '',
      'methods': values['methods'] ?? '',
      'assessment': values['assessment'] ?? '',
    };
    if (rows.isEmpty) {
      await b.insert('course_specs', data);
    } else {
      await b.update('course_specs', data, where: 'id = ?', whereArgs: [rows.first['id']]);
    }
  }

  /// The questions of these topics that he has answered wrong at least once:
  /// what "review what you got wrong" runs on.
  static Future<List<int>> wrongQuestionIds(List<int> topicIds) async {
    if (topicIds.isEmpty) return const [];
    final b = await _db;
    final rows = await b.rawQuery(
        'SELECT DISTINCT aa.question_id AS id FROM attempt_answers aa '
        'JOIN questions q ON q.id = aa.question_id '
        'WHERE aa.is_correct = 0 AND q.topic_id IN (${topicIds.join(',')})');
    return [for (final r in rows) (r['id'] as num).toInt()];
  }

  /// Whether he has finished a topic: set when a practice run on it ends.
  static Future<bool> topicDone(int topicId) async =>
      (await setting('topic_done_$topicId')) == '1';

  static Future<void> setTopicDone(int topicId, bool done) =>
      setSetting('topic_done_$topicId', done ? '1' : '0');

  /// Places every module that has no week yet across the weeks in order, one
  /// module a week, and stops when the weeks run out. Modules already placed
  /// are left alone.
  static Future<int> planModulesInOrder(int termId, int weeks) async {
    final mods = await modules_();
    var week = 1;
    var placed = 0;
    for (final m in mods) {
      if (m.weekStart != null) continue;
      if (week > weeks) break;
      await saveModuleWeeks(m.id, start: week, end: week);
      week++;
      placed++;
    }
    return placed;
  }

  /// How many questions the blueprint asks of one topic.
  static Future<int> blueprintTargetFor(int termId, int topicId) async {
    final b = await _db;
    final rows = await b.select('blueprint_targets',
        where: 'term_id = ? AND topic_id = ?', whereArgs: [termId, topicId]);
    if (rows.isEmpty) return 0;
    return (rows.first['count'] as num?)?.toInt() ?? 0;
  }

  // ------------------------------------------------------------- settings

  static Future<String?> setting(String key) async {
    final b = await _db;
    final rows = await b.select('settings', columns: ['value'], where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  static Future<void> setSetting(String key, String value) async {
    final b = await _db;
    final rows = await b.select('settings', columns: ['key'], where: 'key = ?', whereArgs: [key]);
    if (rows.isEmpty) {
      await b.insert('settings', {'key': key, 'value': value});
    } else {
      await b.update('settings', {'value': value}, where: 'key = ?', whereArgs: [key]);
    }
  }

  // ------------------------------------------------------------- exam days

  /// Exam and mock-exam days for the active term, nearest first.
  static Future<List<ExamDay>> examDays() async {
    final b = await _db;
    final rows = await b.select(
      'exam_days',
      where: activeTermId == null ? null : 'term_id = ?',
      whereArgs: activeTermId == null ? null : [activeTermId],
      orderBy: 'date ASC',
    );
    return [
      for (final r in rows)
        ExamDay(
          id: r['id'] as int,
          title: (r['title'] ?? '') as String,
          date: (r['date'] ?? '') as String,
          kind: (r['kind'] ?? 'exam') as String,
        ),
    ];
  }

  static Future<int> addExamDay({required String title, required String date, String kind = 'exam'}) async {
    final b = await _db;
    return b.insert('exam_days', {
      'term_id': activeTermId,
      'title': title,
      'date': date,
      'kind': kind,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  static Future<void> deleteExamDay(int id) async {
    final b = await _db;
    await b.delete('exam_days', where: 'id = ?', whereArgs: [id]);
  }

  static Future<List<StudySession>> studySessions(int planId) async {
    final b = await _db;
    final rows = await b.select('study_sessions', where: 'plan_id = ?', whereArgs: [planId], orderBy: 'weekday ASC, start_time ASC');
    return [
      for (final r in rows)
        StudySession(
          id: r['id'] as int,
          planId: (r['plan_id'] ?? planId) as int,
          weekday: (r['weekday'] ?? 1) as int,
          start: (r['start_time'] ?? '00:00') as String,
          end: (r['end_time'] ?? '00:00') as String,
          topic: (r['topic'] ?? '') as String,
          place: r['place'] as String?,
          university: r['university'] as String?,
          moduleId: r['module_id'] as int?,
          done: (r['done'] ?? 0) == 1,
          date: r['date'] as String?,
          remindMinutes: (r['remind_minutes'] ?? 0) as int,
          groupId: r['group_id'] as int?,
          topicId: r['topic_id'] as int?,
          lecturer: r['lecturer'] as String?,
        ),
    ];
  }

  static Future<int> saveStudySession(StudySession s) async {
    final b = await _db;
    final values = <String, Object?>{
      'plan_id': s.planId,
      'weekday': s.weekday,
      'start_time': s.start,
      'end_time': s.end,
      'topic': s.topic,
      'place': s.place,
      'university': s.university,
      'module_id': s.moduleId,
      'done': s.done ? 1 : 0,
      'date': s.date,
      'remind_minutes': s.remindMinutes,
      'group_id': s.groupId,
      'topic_id': s.topicId,
      'lecturer': s.lecturer,
    };
    if (s.id == 0) {
      values['created_at'] = DateTime.now().toIso8601String();
      return b.insert('study_sessions', values);
    }
    await b.update('study_sessions', values, where: 'id = ?', whereArgs: [s.id]);
    return s.id;
  }

  static Future<void> setSessionDone(int id, bool done) async {
    final b = await _db;
    await b.update('study_sessions', {'done': done ? 1 : 0}, where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> deleteStudySession(int id) async {
    final b = await _db;
    await b.delete('study_sessions', where: 'id = ?', whereArgs: [id]);
  }

  static Future<List<String>> allTags({int? termId}) async {
    final db = await _db;
    final rows = await db.rawQuery(
        "SELECT tags FROM questions WHERE TRIM(COALESCE(tags,'')) <> '' AND (? IS NULL OR term_id = ?)",
        [termId, termId]);
    final set = <String>{};
    for (final r in rows) {
      final raw = (r['tags'] ?? '') as String;
      for (final t in raw.split(',')) {
        final v = t.trim();
        if (v.isNotEmpty) set.add(v);
      }
    }
    final list = set.toList()..sort();
    return list;
  }

  static Future<int> saveQuestion(QuestionDraft d, {List<int>? image}) async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();
    final values = <String, Object?>{
      'module_id': d.moduleId,
      'topic_id': d.topicId,
      'type': d.type,
      'code': d.code,
      'text': d.text,
      'text_ar': d.textAr,
      'explanation': d.explanation,
      'difficulty': d.difficulty,
      'bloom': d.bloom,
      'marks': d.marks,
      'suggested_min': d.suggestedMin,
      'case_text': d.caseText,
      'model_answer': d.modelAnswer,
      'rubric': d.rubric,
      'tags': d.tags,
      'lo_id': d.loId,
      'updated_at': now,
      if (image != null) 'image': image,
      if (image == null && d.imageBytes != null) 'image': d.imageBytes,
      if (image == null && d.imageBytes == null) 'image': null,
    };
    int id;
    if (d.id == null) {
      values['created_at'] = now;
      id = await db.insert('questions', values);
    } else {
      id = d.id!;
      await db.update('questions', values, where: 'id = ?', whereArgs: [id]);
      await db.delete('question_options', where: 'question_id = ?', whereArgs: [id]);
      await db.delete('question_subparts', where: 'question_id = ?', whereArgs: [id]);
    }
    for (var i = 0; i < d.options.length; i++) {
      final o = d.options[i];
      if (o.text.trim().isEmpty) continue;
      await db.insert('question_options', {
        'question_id': id,
        'label': o.label,
        'text': o.text.trim(),
        'is_correct': o.correct ? 1 : 0,
        'position': i,
        if (o.image != null) 'image': o.image,
      });
    }
    for (var i = 0; i < d.subparts.length; i++) {
      final s = d.subparts[i];
      if (s.prompt.trim().isEmpty) continue;
      final subId = await db.insert('question_subparts', {
        'question_id': id,
        'prompt': s.prompt.trim(),
        'marks': s.marks,
        'model_answer': s.modelAnswer,
        'position': i,
      });
      for (var j = 0; j < s.options.length; j++) {
        final o = s.options[j];
        if (o.text.trim().isEmpty) continue;
        await db.insert('subpart_options', {
          'subpart_id': subId,
          'label': o.label,
          'text': o.text.trim(),
          'is_correct': o.isCorrect ? 1 : 0,
          'position': j,
        });
      }
    }
    return id;
  }

  static Future<void> deleteQuestions(List<int> ids) async {
    if (ids.isEmpty) return;
    final db = await _db;
    // Every delete keeps a copy in the trash, so a question can come back.
    for (final id in ids) {
      await _moveToTrash(db, id);
    }
    final marks = List.filled(ids.length, '?').join(',');
    await db.delete('questions', where: 'id IN ($marks)', whereArgs: ids);
  }

  static Future<void> _moveToTrash(dynamic db, int questionId) async {
    final rows = await db.rawQuery('SELECT * FROM questions WHERE id = ?', [questionId]);
    if (rows.isEmpty) return;
    final q = Map<String, Object?>.from(rows.first);
    final opts = await db.rawQuery('SELECT * FROM question_options WHERE question_id = ? ORDER BY position', [questionId]);
    final subs = await db.rawQuery('SELECT * FROM question_subparts WHERE question_id = ? ORDER BY position', [questionId]);
    final payload = jsonEncode({
      'question': q,
      'options': opts.map((e) => Map<String, Object?>.from(e)).toList(),
      'subparts': subs.map((e) => Map<String, Object?>.from(e)).toList(),
    });
    final title = (q['text'] ?? '').toString();
    await db.insert('trash', {
      'kind': 'question',
      'title': title.length > 160 ? title.substring(0, 160) : title,
      'payload': payload,
      'deleted_at': DateTime.now().toIso8601String(),
    });
  }

  static Future<List<Map<String, Object?>>> trash() async {
    final db = await _db;
    return db.select('trash', orderBy: 'id DESC');
  }

  static Future<void> restoreTrash(int trashId) async {
    final db = await _db;
    final rows = await db.select('trash', where: 'id = ?', whereArgs: [trashId]);
    if (rows.isEmpty) return;
    final data = jsonDecode(rows.first['payload'] as String) as Map<String, Object?>;
    final q = Map<String, Object?>.from(data['question'] as Map);
    final oldId = q.remove('id');
    final newId = await db.insert('questions', q);
    for (final o in (data['options'] as List)) {
      final opt = Map<String, Object?>.from(o as Map)
        ..remove('id')
        ..['question_id'] = newId;
      await db.insert('question_options', opt);
    }
    for (final sp in (data['subparts'] as List)) {
      final sub = Map<String, Object?>.from(sp as Map)
        ..remove('id')
        ..['question_id'] = newId;
      await db.insert('question_subparts', sub);
    }
    await db.delete('trash', where: 'id = ?', whereArgs: [trashId]);
    if (oldId == null) return;
  }

  static Future<void> purgeTrash(int trashId) async {
    final db = await _db;
    await db.delete('trash', where: 'id = ?', whereArgs: [trashId]);
  }

  /// How often each question was answered, and how often the answer was right.
  static Future<Map<int, List<int>>> questionStats(List<int> ids) async {
    if (ids.isEmpty) return const {};
    final db = await _db;
    final marks = List.filled(ids.length, '?').join(',');
    final rows = await db.rawQuery('''
      SELECT question_id, COUNT(*) AS n, SUM(CASE WHEN is_correct = 1 THEN 1 ELSE 0 END) AS c
      FROM attempt_answers WHERE question_id IN ($marks) GROUP BY question_id
    ''', ids);
    return {
      for (final r in rows)
        (r['question_id'] as int): [(r['n'] ?? 0) as int, (r['c'] ?? 0) as int],
    };
  }

  /// Copy questions (with options and subparts) into another topic.
  static Future<int> copyQuestions(List<int> ids, {required int moduleId, int? topicId}) async {
    if (ids.isEmpty) return 0;
    final db = await _db;
    var made = 0;
    for (final id in ids) {
      final rows = await db.rawQuery('SELECT * FROM questions WHERE id = ?', [id]);
      if (rows.isEmpty) continue;
      final copy = Map<String, Object?>.from(rows.first)
        ..remove('id')
        ..['module_id'] = moduleId
        ..['topic_id'] = topicId
        ..['used_count'] = 0
        ..['created_at'] = DateTime.now().toIso8601String()
        ..['updated_at'] = null;
      final newId = await db.insert('questions', copy);
      final opts = await db.rawQuery('SELECT * FROM question_options WHERE question_id = ? ORDER BY position', [id]);
      for (final o in opts) {
        await db.insert('question_options', {
          'question_id': newId,
          'label': o['label'],
          'text': o['text'],
          'is_correct': o['is_correct'],
          'position': o['position'],
        });
      }
      final subs = await db.rawQuery('SELECT * FROM question_subparts WHERE question_id = ? ORDER BY position', [id]);
      for (final sp in subs) {
        await db.insert('question_subparts', {
          'question_id': newId,
          'prompt': sp['prompt'],
          'marks': sp['marks'],
          'model_answer': sp['model_answer'],
          'position': sp['position'],
        });
      }
      made++;
    }
    return made;
  }

  /// One file holding every term, for a full backup of the bank.
  static Future<Map<String, Object?>> backupAll() async {
    final terms = await Dao.terms();
    final out = <Map<String, Object?>>[];
    for (final t in terms) {
      out.add(await exportTerm(t.id));
    }
    return {
      'app': 'medq',
      'exported_at': DateTime.now().toIso8601String(),
      'terms': out,
    };
  }

  static Future<void> bulkSetModule(List<int> ids, int moduleId, {int? topicId}) async {
    if (ids.isEmpty) return;
    final db = await _db;
    final marks = List.filled(ids.length, '?').join(',');
    await db.update('questions', {'module_id': moduleId, 'topic_id': topicId},
        where: 'id IN ($marks)', whereArgs: ids);
  }

  static Future<int> saveModule(
      {int? id,
      required String code,
      required String name,
      String? description,
      String color = '#4F46E5',
      String? folderName}) async {
    final db = await _db;
    if (id == null) {
      final maxPos = Sqflite.firstIntValue(await db.rawQuery('SELECT COALESCE(MAX(position),0) FROM modules')) ?? 0;
      return db.insert('modules', {
        'code': code,
        'name': name,
        'description': description,
        'color': color,
        'folder_name': folderName,
        'position': maxPos + 1,
        'created_at': DateTime.now().toIso8601String(),
      });
    }
    await db.update(
        'modules',
        {'code': code, 'name': name, 'description': description, 'color': color, 'folder_name': folderName},
        where: 'id = ?',
        whereArgs: [id]);
    return id;
  }

  static Future<void> deleteModule(int id) async {
    final db = await _db;
    await db.delete('modules', where: 'id = ?', whereArgs: [id]);
  }

  static Future<int> addTopic(int moduleId, String name) async {
    final db = await _db;
    final maxPos = Sqflite.firstIntValue(
            await db.rawQuery('SELECT COALESCE(MAX(position),0) FROM topics WHERE module_id = ?', [moduleId])) ??
        0;
    return db.insert('topics', {'module_id': moduleId, 'name': name, 'position': maxPos + 1});
  }

  static Future<void> renameTopic(int id, String name) async {
    final db = await _db;
    await db.update('topics', {'name': name}, where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> deleteTopic(int id) async {
    final db = await _db;
    await db.delete('topics', where: 'id = ?', whereArgs: [id]);
  }

  /// The chapter text of a topic.
  static Future<void> setTopicBody(int id, String? body) async {
    final db = await _db;
    await db.update('topics', {'body': (body ?? '').trim().isEmpty ? null : body},
        where: 'id = ?', whereArgs: [id]);
  }

  /// A topic added with its chapter text, used by the chapter import.
  static Future<int> addTopicWithBody(int moduleId, String name, {String? body}) async {
    final db = await _db;
    final maxPos = Sqflite.firstIntValue(
            await db.rawQuery('SELECT COALESCE(MAX(position),0) FROM topics WHERE module_id = ?', [moduleId])) ??
        0;
    return db.insert('topics', {
      'module_id': moduleId,
      'name': name,
      'body': (body ?? '').trim().isEmpty ? null : body,
      'position': maxPos + 1,
    });
  }

  /// The tables of one chapter, in the order they were added.
  static Future<List<ChapterTable>> chapterTables(int topicId) async {
    final db = await _db;
    final rows = await db.rawQuery(
        'SELECT * FROM chapter_tables WHERE topic_id = ? ORDER BY position ASC, id ASC', [topicId]);
    return rows.map(_chapterTableFrom).toList();
  }

  static ChapterTable _chapterTableFrom(Map<String, Object?> r) {
    List<String> cols = const [];
    List<List<String>> data = const [];
    try {
      cols = (jsonDecode((r['columns_json'] ?? '[]') as String) as List)
          .map((e) => '$e')
          .toList();
      data = (jsonDecode((r['rows_json'] ?? '[]') as String) as List)
          .map((row) => (row as List).map((e) => '$e').toList())
          .toList();
    } catch (_) {}
    return ChapterTable(
      id: r['id'] as int,
      topicId: r['topic_id'] as int,
      title: (r['title'] ?? '') as String,
      columns: cols,
      rows: data,
      position: (r['position'] ?? 0) as int,
    );
  }

  static Future<int> addChapterTable(int topicId, {required List<String> columns, String title = ''}) async {
    final db = await _db;
    final maxPos = Sqflite.firstIntValue(await db.rawQuery(
            'SELECT COALESCE(MAX(position),0) FROM chapter_tables WHERE topic_id = ?', [topicId])) ??
        0;
    final rows = <List<String>>[
      for (var i = 1; i < 3; i++) [for (final _ in columns) ''],
    ];
    return db.insert('chapter_tables', {
      'topic_id': topicId,
      'title': title,
      'columns_json': jsonEncode(columns),
      'rows_json': jsonEncode(rows),
      'position': maxPos + 1,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  static Future<void> saveChapterTable(
    int id, {
    String? title,
    List<String>? columns,
    List<List<String>>? rows,
  }) async {
    final db = await _db;
    await db.update(
      'chapter_tables',
      {
        if (title != null) 'title': title,
        if (columns != null) 'columns_json': jsonEncode(columns),
        if (rows != null) 'rows_json': jsonEncode(rows),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  static Future<void> deleteChapterTable(int id) async {
    final db = await _db;
    await db.delete('chapter_tables', where: 'id = ?', whereArgs: [id]);
  }

  /// The pictures kept inside a chapter: image files filed against the topic,
  /// stored the same way as every other uploaded file.
  static Future<List<MaterialItem>> topicImages(int topicId) async {
    final db = await _db;
    final rows = await db.rawQuery('''
      SELECT mt.*, m.name AS module_name, t.name AS topic_name
      FROM materials mt
      LEFT JOIN modules m ON m.id = mt.module_id
      LEFT JOIN topics t ON t.id = mt.topic_id
      WHERE mt.topic_id = ? AND LOWER(COALESCE(mt.mime_type, '')) LIKE 'image/%'
      ORDER BY mt.id ASC
    ''', [topicId]);
    return rows
        .map((r) => MaterialItem(
              id: r['id'] as int,
              moduleId: r['module_id'] as int,
              topicId: r['topic_id'] as int?,
              title: (r['title'] ?? '') as String,
              filename: r['filename'] as String?,
              mimeType: r['mime_type'] as String?,
              sizeBytes: (r['size_bytes'] ?? 0) as int,
              link: r['link'] as String?,
              filePath: r['file_path'] as String?,
              moduleName: r['module_name'] as String?,
              topicName: r['topic_name'] as String?,
            ))
        .toList();
  }

  /// The files and links saved against one chapter, at the end of its text.
  /// Pictures are left out: they are the chapter's figures and are shown
  /// inside the text, not as material.
  static Future<List<MaterialItem>> topicMaterials(int topicId) async {
    final db = await _db;
    final rows = await db.rawQuery('''
      SELECT mt.*, m.name AS module_name, t.name AS topic_name
      FROM materials mt
      LEFT JOIN modules m ON m.id = mt.module_id
      LEFT JOIN topics t ON t.id = mt.topic_id
      WHERE mt.topic_id = ? AND LOWER(COALESCE(mt.mime_type, '')) NOT LIKE 'image/%'
      ORDER BY mt.id ASC
    ''', [topicId]);
    return rows
        .map((r) => MaterialItem(
              id: r['id'] as int,
              moduleId: r['module_id'] as int,
              topicId: r['topic_id'] as int?,
              title: (r['title'] ?? '') as String,
              filename: r['filename'] as String?,
              mimeType: r['mime_type'] as String?,
              sizeBytes: (r['size_bytes'] ?? 0) as int,
              link: r['link'] as String?,
              filePath: r['file_path'] as String?,
              moduleName: r['module_name'] as String?,
              topicName: r['topic_name'] as String?,
            ))
        .toList();
  }

  static Future<void> moveTopic(int moduleId, int id, int delta) async {
    final list = await topics(moduleId);
    final index = list.indexWhere((t) => t.id == id);
    final target = index + delta;
    if (index < 0 || target < 0 || target >= list.length) return;
    final db = await _db;
    final a = list[index];
    final b = list[target];
    await db.update('topics', {'position': b.position}, where: 'id = ?', whereArgs: [a.id]);
    await db.update('topics', {'position': a.position}, where: 'id = ?', whereArgs: [b.id]);
  }

  static Future<List<MaterialItem>> materials({int? moduleId}) async {
    final db = await _db;
    final where = moduleId == null ? '' : 'WHERE mt.module_id = ?';
    final rows = await db.rawQuery('''
      SELECT mt.*, m.name AS module_name, t.name AS topic_name
      FROM materials mt
      LEFT JOIN modules m ON m.id = mt.module_id
      LEFT JOIN topics t ON t.id = mt.topic_id
      $where
      ORDER BY mt.id DESC
    ''', moduleId == null ? const [] : [moduleId]);
    return rows
        .map((r) => MaterialItem(
              id: r['id'] as int,
              moduleId: r['module_id'] as int,
              topicId: r['topic_id'] as int?,
              title: (r['title'] ?? '') as String,
              filename: r['filename'] as String?,
              mimeType: r['mime_type'] as String?,
              sizeBytes: (r['size_bytes'] ?? 0) as int,
              link: r['link'] as String?,
              filePath: r['file_path'] as String?,
              moduleName: r['module_name'] as String?,
              topicName: r['topic_name'] as String?,
            ))
        .toList();
  }

  static Future<List<int>?> materialBytes(int id) async {
    final db = await _db;
    final rows = await db.select('materials', columns: ['data'], where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return rows.first['data'] as List<int>?;
  }

  static Future<int> addMaterial({
    required int moduleId,
    int? topicId,
    required String title,
    String? filename,
    String? mimeType,
    List<int> bytes = const [],
    String? link,
    String? filePath,
  }) async {
    final db = await _db;
    return db.insert('materials', {
      'module_id': moduleId,
      'topic_id': topicId,
      'title': title,
      'filename': filename,
      'mime_type': mimeType,
      'size_bytes': bytes.length,
      'data': bytes.isEmpty ? null : bytes,
      'link': link,
      'file_path': filePath,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  static Future<void> setMaterialPath(int id, String path) async {
    final db = await _db;
    await db.update('materials', {'file_path': path}, where: 'id = ?', whereArgs: [id]);
  }

  static Future<List<Map<String, Object?>>> materialPaths(int moduleId) async {
    final db = await _db;
    return db.rawQuery('SELECT id, file_path FROM materials WHERE module_id = ? AND file_path IS NOT NULL', [moduleId]);
  }

  /// Renames a file or link, or points a link at a new address.
  static Future<void> updateMaterial(int id, {String? title, String? link}) async {
    final b = await _db;
    await b.update(
      'materials',
      {
        if (title != null) 'title': title.trim(),
        if (link != null) 'link': link.trim(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  static Future<void> deleteMaterial(int id) async {
    final db = await _db;
    await db.delete('materials', where: 'id = ?', whereArgs: [id]);
  }

  static Future<List<ExamRow>> exams() async {
    final db = await _db;
    final rows = await db.rawQuery('''
      SELECT e.*, (SELECT COUNT(*) FROM exam_questions eq WHERE eq.exam_id = e.id) AS question_count
      FROM exams e ORDER BY e.id DESC
    ''');
    return rows
        .map((r) => ExamRow(
              id: r['id'] as int,
              title: (r['title'] ?? '') as String,
              code: r['code'] as String?,
              durationMin: (r['duration_min'] ?? 60) as int,
              totalMarks: ((r['total_marks'] ?? 0) as num).toDouble(),
              form: (r['form'] ?? 'A') as String,
              status: (r['status'] ?? 'draft') as String,
              questionCount: (r['question_count'] ?? 0) as int,
              createdAt: (r['created_at'] ?? '') as String,
              kind: (r['kind'] ?? 'exam') as String,
            ))
        .toList();
  }

  static Future<ExamRow?> exam(int id) async {
    final list = await exams();
    for (final e in list) {
      if (e.id == id) return e;
    }
    return null;
  }

  /// The forms of an exam. An exam always has at least one.
  static Future<List<Map<String, Object?>>> examForms(int examId) async {
    final db = await _db;
    var rows = await db.select('exam_forms', where: 'exam_id = ?', whereArgs: [examId], orderBy: 'position ASC, id ASC');
    if (rows.isEmpty) {
      final e = await db.select('exams', where: 'id = ?', whereArgs: [examId]);
      final letter = e.isEmpty ? 'A' : '${e.first['form'] ?? 'A'}';
      await db.insert('exam_forms', {'exam_id': examId, 'name': 'Form $letter', 'position': 0});
      rows = await db.select('exam_forms', where: 'exam_id = ?', whereArgs: [examId], orderBy: 'position ASC, id ASC');
    }
    return rows;
  }

  static Future<int> addExamForm(int examId, String name) async {
    final db = await _db;
    final rows = await db.select('exam_forms', where: 'exam_id = ?', whereArgs: [examId]);
    return db.insert('exam_forms', {'exam_id': examId, 'name': name, 'position': rows.length});
  }

  static Future<void> setExamFormShuffle(int id, {bool? questions, bool? options}) async {
    final db = await _db;
    final values = <String, Object?>{};
    if (questions != null) values['shuffle_questions'] = questions ? 1 : 0;
    if (options != null) values['shuffle_options'] = options ? 1 : 0;
    if (values.isEmpty) return;
    await db.update('exam_forms', values, where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> renameExamForm(int id, String name) async {
    final db = await _db;
    await db.update('exam_forms', {'name': name}, where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> deleteExamForm(int id) async {
    final db = await _db;
    await db.delete('exam_questions', where: 'form_id = ?', whereArgs: [id]);
    await db.delete('exam_forms', where: 'id = ?', whereArgs: [id]);
  }

  /// Copy a form's question list into a new form, so a second paper starts from
  /// the first one instead of from nothing.
  static Future<int> duplicateExamForm(int examId, int formId, String name) async {
    final db = await _db;
    final newId = await addExamForm(examId, name);
    final rows = await db.select('exam_questions', where: 'form_id = ?', whereArgs: [formId], orderBy: 'position ASC, id ASC');
    for (final r in rows) {
      await db.insert('exam_questions', {
        'exam_id': examId,
        'question_id': r['question_id'],
        'position': r['position'],
        'marks': r['marks'],
        'form_id': newId,
      });
    }
    return newId;
  }

  /// The questions of an exam, in the order they were placed.
  /// Writes a marked group into the results tables, so the dashboard and the
  /// per-question statistics see it like any other sitting.
  static Future<int> saveGroupAttempts(
      int examId, List<Question> questions, List<StudentAnswers> rows, Map<int, Set<String>> keys) async {
    final db = await _db;
    final now = DateTime.now().toIso8601String();
    var saved = 0;
    for (final row in rows) {
      var score = 0.0;
      var total = 0.0;
      final answers = <Map<String, Object?>>[];
      for (var i = 0; i < questions.length; i++) {
        final q = questions[i];
        final key = keys[i + 1] ?? const <String>{};
        final given = row.answers[i + 1] ?? const <String>{};
        total += q.marks;
        final got = given.isNotEmpty && key.isNotEmpty && given.length == key.length && given.containsAll(key);
        if (got) score += q.marks;
        answers.add({
          'question_id': q.id,
          'answer': given.toList().join(','),
          'is_correct': got ? 1 : 0,
          'marks_awarded': got ? q.marks : 0,
        });
      }
      final attemptId = await db.insert('attempts', {
        'exam_id': examId,
        'mode': 'exam',
        'started_at': now,
        'finished_at': now,
        'score': score,
        'total': total,
        'question_ids': jsonEncode([for (final q in questions) q.id]),
      });
      for (final a in answers) {
        await db.insert('attempt_answers', {'attempt_id': attemptId, ...a});
      }
      saved++;
    }
    return saved;
  }

  static Future<List<Question>> examQuestions(int examId, {int? formId}) async {
    final db = await _db;
    final rows = formId == null
        ? await db.rawQuery(
            'SELECT question_id FROM exam_questions WHERE exam_id = ? ORDER BY position ASC, id ASC',
            [examId],
          )
        : await db.rawQuery(
            'SELECT question_id FROM exam_questions WHERE exam_id = ? AND form_id = ? ORDER BY position ASC, id ASC',
            [examId, formId],
          );
    final out = <Question>[];
    for (final r in rows) {
      final q = await question(r['question_id'] as int);
      if (q != null) out.add(q);
    }
    return out;
  }

  static Future<int> saveExam({
    int? id,
    required String title,
    String? code,
    int durationMin = 60,
    String form = 'A',
    String status = 'draft',
    double totalMarks = 0,
    String kind = 'exam',
  }) async {
    final db = await _db;
    final values = {
      'title': title,
      'code': code,
      'duration_min': durationMin,
      'form': form,
      'status': status,
      'total_marks': totalMarks,
      'kind': kind,
    };
    if (id == null) {
      values['created_at'] = DateTime.now().toIso8601String();
      return db.insert('exams', values);
    }
    await db.update('exams', values, where: 'id = ?', whereArgs: [id]);
    return id;
  }

  static Future<void> setExamQuestions(int examId, List<int> questionIds, {List<double>? marks, int? formId}) async {
    final db = await _db;
    if (formId == null) {
      await db.delete('exam_questions', where: 'exam_id = ?', whereArgs: [examId]);
    } else {
      await db.delete('exam_questions', where: 'form_id = ?', whereArgs: [formId]);
    }
    for (var i = 0; i < questionIds.length; i++) {
      await db.insert('exam_questions', {
        'exam_id': examId,
        'question_id': questionIds[i],
        'position': i,
        'marks': (marks != null && i < marks.length) ? marks[i] : 1,
        'form_id': formId,
      });
    }
  }

  /// The papers that carry this topic's questions, with how many of the
  /// topic's own questions each one holds. Mock exams and formal exams come
  /// back together; the caller splits them by kind.
  static Future<List<(ExamRow, int)>> examsForTopic(int topicId) async {
    final db = await _db;
    final rows = await db.rawQuery('''
      SELECT e.*,
             (SELECT COUNT(*) FROM exam_questions eq WHERE eq.exam_id = e.id) AS question_count,
             (SELECT COUNT(*) FROM exam_questions eq2
                JOIN questions q2 ON q2.id = eq2.question_id
               WHERE eq2.exam_id = e.id AND q2.topic_id = ?) AS topic_count
      FROM exams e
      WHERE EXISTS (
        SELECT 1 FROM exam_questions eq3
          JOIN questions q3 ON q3.id = eq3.question_id
         WHERE eq3.exam_id = e.id AND q3.topic_id = ?)
      ORDER BY e.id DESC
    ''', [topicId, topicId]);
    return [
      for (final r in rows)
        (
          ExamRow(
            id: r['id'] as int,
            title: (r['title'] ?? '') as String,
            code: r['code'] as String?,
            durationMin: (r['duration_min'] ?? 60) as int,
            totalMarks: ((r['total_marks'] ?? 0) as num).toDouble(),
            form: (r['form'] ?? 'A') as String,
            status: (r['status'] ?? 'draft') as String,
            questionCount: (r['question_count'] ?? 0) as int,
            createdAt: (r['created_at'] ?? '') as String,
            kind: (r['kind'] ?? 'exam') as String,
          ),
          (r['topic_count'] ?? 0) as int,
        ),
    ];
  }

  /// The papers each of these questions already sits in: question id to the
  /// papers' id, title and kind. One query for a whole list, so a question can
  /// say which papers it is in without asking the database one at a time.
  static Future<Map<int, List<(int, String, String)>>> examPapersFor(
      List<int> questionIds) async {
    if (questionIds.isEmpty) return const {};
    final db = await _db;
    final marks = List.filled(questionIds.length, '?').join(',');
    final rows = await db.rawQuery('''
      SELECT eq.question_id AS qid, e.id AS eid, e.title AS title, e.kind AS kind
      FROM exam_questions eq JOIN exams e ON e.id = eq.exam_id
      WHERE eq.question_id IN ($marks)
      ORDER BY e.id DESC
    ''', questionIds);
    final out = <int, List<(int, String, String)>>{};
    for (final r in rows) {
      final qid = r['qid'] as int;
      final ref = (
        r['eid'] as int,
        (r['title'] ?? '') as String,
        (r['kind'] ?? 'exam') as String,
      );
      final list = out.putIfAbsent(qid, () => []);
      if (!list.any((x) => x.$1 == ref.$1)) list.add(ref);
    }
    return out;
  }

  /// Puts a question at the end of a paper, unless the paper already has it.
  /// Returns false when it was already there.
  static Future<bool> addQuestionToExam(int examId, int questionId,
      {double marks = 1, int? formId}) async {
    final db = await _db;
    final already = formId == null
        ? await db.rawQuery(
            'SELECT id FROM exam_questions WHERE exam_id = ? AND question_id = ? LIMIT 1',
            [examId, questionId])
        : await db.rawQuery(
            'SELECT id FROM exam_questions WHERE exam_id = ? AND question_id = ? AND form_id = ? LIMIT 1',
            [examId, questionId, formId]);
    if (already.isNotEmpty) return false;
    final last = await db.rawQuery(
        'SELECT COALESCE(MAX(position), -1) AS p FROM exam_questions WHERE exam_id = ?',
        [examId]);
    final position = ((last.first['p'] as num?) ?? -1).toInt() + 1;
    await db.insert('exam_questions', {
      'exam_id': examId,
      'question_id': questionId,
      'position': position,
      'marks': marks,
      'form_id': formId,
    });
    return true;
  }

  static Future<void> deleteExam(int id) async {
    final db = await _db;
    await db.delete('exam_questions', where: 'exam_id = ?', whereArgs: [id]);
    await db.delete('exams', where: 'id = ?', whereArgs: [id]);
  }

  /// Random questions for practice: filters by module, type and difficulty.
  static Future<List<Question>> randomQuestions({
    List<int>? topicIds,
    List<int> moduleIds = const [],
    int? topicId,
    int count = 20,
    String? type,
    String? difficulty,
    /// Count every question type, not only the ones that can be marked on the
    /// spot. The chapter footer counts them all.
    bool anyType = false,
  }) async {
    final db = await _db;
    final where = <String>[];
    final args = <Object?>[];
    if (activeTermId != null) {
      where.add('q.term_id = ?');
      args.add(activeTermId);
    }
    if (topicIds != null && topicIds.isNotEmpty) {
      where.add('q.topic_id IN (${topicIds.join(',')})');
    }
    if (topicId != null) {
      where.add('q.topic_id = ?');
      args.add(topicId);
    } else if (moduleIds.isNotEmpty) {
      where.add('q.module_id IN (${List.filled(moduleIds.length, '?').join(',')})');
      args.addAll(moduleIds);
    }
    if (type != null) {
      where.add('q.type = ?');
      args.add(type);
    } else if (!anyType) {
      where.add("q.type IN ('mcq','tf')");
    }
    if (difficulty != null) {
      where.add('q.difficulty = ?');
      args.add(difficulty);
    }
    final clause = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final rows = await db.rawQuery('''
      SELECT q.*, m.name AS module_name, m.code AS module_code, t.name AS topic_name
      FROM questions q
      LEFT JOIN modules m ON m.id = q.module_id
      LEFT JOIN topics t ON t.id = q.topic_id
      $clause
      ORDER BY RANDOM()
      LIMIT $count
    ''', args);
    final list = <Question>[];
    for (final r in rows) {
      final q = await question(r['id'] as int);
      if (q != null) list.add(q);
    }
    return list;
  }

  static Future<int> countQuestions(
      {List<int> moduleIds = const [],
      int? topicId,
      List<int>? topicIds,
      String? type,
      String? difficulty}) async {
    final db = await _db;
    final where = <String>[];
    final args = <Object?>[];
    if (activeTermId != null) {
      where.add('term_id = ?');
      args.add(activeTermId);
    }
    if (topicIds != null && topicIds.isNotEmpty) {
      where.add('q.topic_id IN (${topicIds.join(',')})');
    }
    if (topicId != null) {
      where.add('topic_id = ?');
      args.add(topicId);
    } else if (moduleIds.isNotEmpty) {
      where.add('module_id IN (${List.filled(moduleIds.length, '?').join(',')})');
      args.addAll(moduleIds);
    }
    if (type != null) {
      where.add('type = ?');
      args.add(type);
    } else {
      where.add("type IN ('mcq','tf')");
    }
    if (difficulty != null) {
      where.add('difficulty = ?');
      args.add(difficulty);
    }
    final clause = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    final rows = await db.rawQuery('SELECT COUNT(*) AS n FROM questions $clause', args);
    return (rows.first['n'] as num).toInt();
  }

  static Future<int> startAttempt({
    int? examId,
    required String mode,
    required List<int> questionIds,
    int? userId,
  }) async {
    final db = await _db;
    return db.insert('attempts', {
      'exam_id': examId,
      'user_id': userId,
      'mode': mode,
      'started_at': DateTime.now().toIso8601String(),
      'question_ids': questionIds.join(','),
    });
  }

  /// The last seven days, account by account: how many sittings each one
  /// finished, the share of correct answers, and when they last sat anything.
  /// An account with no sittings this week is the one who stopped.
  static Future<List<Map<String, Object?>>> weeklyReport({int days = 7}) async {
    final db = await _db;
    final from = DateTime.now().subtract(Duration(days: days)).toIso8601String();
    return db.rawQuery('''
      SELECT u.id AS id, u.username AS who, u.role AS role,
             (SELECT COUNT(*) FROM attempts a
               WHERE a.user_id = u.id AND a.finished_at IS NOT NULL AND a.finished_at >= ?) AS attempts,
             (SELECT AVG(a.score * 100.0 / NULLIF(a.total, 0)) FROM attempts a
               WHERE a.user_id = u.id AND a.finished_at IS NOT NULL AND a.finished_at >= ?) AS average,
             (SELECT SUM(a.total) FROM attempts a
               WHERE a.user_id = u.id AND a.finished_at IS NOT NULL AND a.finished_at >= ?) AS marks,
             (SELECT MAX(a.finished_at) FROM attempts a WHERE a.user_id = u.id) AS last_at
      FROM users u
      ORDER BY attempts DESC, u.username ASC
    ''', [from, from, from]);
  }

  static Future<void> finishAttempt(int attemptId, {required double score, required double total}) async {
    final db = await _db;
    await db.update('attempts', {
      'finished_at': DateTime.now().toIso8601String(),
      'score': score,
      'total': total,
    }, where: 'id = ?', whereArgs: [attemptId]);
  }

  static Future<void> recordAnswer(int attemptId, int questionId, {String? answer, bool? correct, double? marks}) async {
    final db = await _db;
    await db.insert('attempt_answers', {
      'attempt_id': attemptId,
      'question_id': questionId,
      'answer': answer,
      'is_correct': correct == null ? null : (correct ? 1 : 0),
      'marks_awarded': marks,
    });
    if (correct != null) {
      // The answer itself is already saved. A review row that cannot be
      // written must not take the session down with it: it is remembered and
      // the page says so in a line.
      try {
        await recordReview(questionId, correct);
        lastReviewError = null;
      } catch (e) {
        lastReviewError = '$e';
      }
    }
  }

  // ------------------------------------------------------------- groups

  static Future<List<Map<String, Object?>>> groups() async {
    final db = await _db;
    return db.rawQuery('''
      SELECT g.*, (SELECT COUNT(*) FROM group_members m WHERE m.group_id = g.id) AS member_count
      FROM groups g ORDER BY g.name COLLATE NOCASE
    ''');
  }

  static Future<int> createGroup(String name) async {
    final db = await _db;
    return db.insert('groups', {'name': name, 'created_at': DateTime.now().toIso8601String()});
  }

  static Future<void> deleteGroup(int id) async {
    final db = await _db;
    await db.delete('groups', where: 'id = ?', whereArgs: [id]);
  }

  static Future<List<int>> groupMemberIds(int groupId) async {
    final db = await _db;
    final rows = await db.rawQuery('SELECT user_id FROM group_members WHERE group_id = ?', [groupId]);
    return rows.map((r) => (r['user_id'] as num).toInt()).toList();
  }

  static Future<void> setGroupMembers(int groupId, List<int> userIds) async {
    final db = await _db;
    await db.delete('group_members', where: 'group_id = ?', whereArgs: [groupId]);
    for (final id in userIds) {
      await db.insert('group_members', {'group_id': groupId, 'user_id': id});
    }
  }

  // -------------------------------------------------------- assignments

  static Future<List<Map<String, Object?>>> assignments() async {
    final db = await _db;
    return db.rawQuery('''
      SELECT a.*, e.title AS exam_title,
        u.username AS username, g.name AS group_name
      FROM exam_assignments a
      LEFT JOIN exams e ON e.id = a.exam_id
      LEFT JOIN users u ON u.id = a.user_id
      LEFT JOIN groups g ON g.id = a.group_id
      ORDER BY a.id DESC
    ''');
  }

  static Future<int> createAssignment({
    required int examId,
    int? userId,
    int? groupId,
    String? availableFrom,
    String? deadline,
    int attemptsAllowed = 1,
  }) async {
    final db = await _db;
    return db.insert('exam_assignments', {
      'exam_id': examId,
      'user_id': userId,
      'group_id': groupId,
      'available_from': availableFrom,
      'deadline': deadline,
      'attempts_allowed': attemptsAllowed,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  static Future<void> deleteAssignment(int id) async {
    final db = await _db;
    await db.delete('exam_assignments', where: 'id = ?', whereArgs: [id]);
  }
}

/// One module as it appears in a week of the plan.
class WeekModule {
  final Module module;
  final List<Topic> topics;

  /// How many weeks the module runs over, and which of them this is.
  final int parts;
  final int part;

  /// Topics in the whole module, and how many come in its next week.
  final int totalTopics;
  final int nextTopics;

  const WeekModule({
    required this.module,
    required this.topics,
    required this.parts,
    required this.part,
    required this.totalTopics,
    this.nextTopics = 0,
  });

  bool get spans => parts > 1;
  int get questionCount => topics.fold<int>(0, (a, t) => a + t.questionCount);
}

/// What one week holds, for the plan on Home.
class WeekSummary {
  int modules = 0;
  int topics = 0;
  int questions = 0;
  int done = 0;
  String? firstModule;

  /// "3 of 6 topics done", the week's own progress.
  String get progress => '$done of $topics topics done';
}
