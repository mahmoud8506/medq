import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'backend.dart';
import 'seed_data.dart';

/// One local SQLite database, `medq.db`, is the only source of truth.
///
/// Three places it can live:
///  * Android - the platform SQLite file in the app folder.
///  * Plain browser - the same database compiled to WebAssembly, kept by the
///    browser for this address.
///  * Desktop launcher - a real `medq.db` file next to MedQ.exe, reached
///    through the launcher's bridge.
class Db {
  static Backend? _backend;
  static const dbName = 'medq.db';
  static const schemaVersion = 1;

  /// The SQLite version of the platform that opened the database, empty until
  /// it is opened.
  static String sqliteVersion = '';

  static Future<Backend> backend() async {
    final existing = _backend;
    if (existing != null) return existing;

    final bridge = await findBridge();
    if (bridge != null) {
      await _ensureSchema(bridge);
      _backend = bridge;
      return bridge;
    }

    final Database db;
    final String label;
    if (kIsWeb) {
      databaseFactory = databaseFactoryFfiWeb;
      db = await databaseFactory.openDatabase(
        dbName,
        options: OpenDatabaseOptions(version: schemaVersion, onConfigure: _configure, onCreate: _create),
      );
      label = 'Browser storage for this address (medq.db, sqlite3 wasm)';
    } else {
      final dir = await getDatabasesPath();
      final path = p.join(dir, dbName);
      db = await openDatabase(path, version: schemaVersion, onConfigure: _configure, onCreate: _create);
      label = path;
    }
    // The SQLite this phone runs decides which statements are legal - the
    // upsert that closed the app needs 3.24 - so the number is kept for the
    // crash report and for anything that has to check it.
    try {
      final v = await db.rawQuery('SELECT sqlite_version() AS v');
      sqliteVersion = '${v.first['v'] ?? ''}';
    } catch (_) {}
    final backend = SqfliteBackend(db, label);
    _backend = backend;
    return backend;
  }

  static Future<void> _ensureSchema(Backend b) async {
    final rows = await b.rawQuery("SELECT name FROM sqlite_master WHERE type='table' AND name='modules'");
    final fresh = rows.isEmpty;
    for (final sql in schema) {
      await b.execute(sql);
    }
    if (fresh) await seedDatabase(b);
  }

  static Future<void> _configure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  static Future<void> _create(Database db, int version) async {
    final batch = db.batch();
    for (final sql in schema) {
      batch.execute(sql);
    }
    await batch.commit(noResult: true);
    await seedDatabase(SqfliteBackend(db, dbName));
  }

  /// Runs the schema again on an existing database so a new version adds the
  /// tables it needs without touching the data.
  static Future<void> upgrade() async {
    final b = await backend();
    for (final sql in schema) {
      await b.execute(sql);
    }
    // Columns added after the first release; the ALTER fails harmlessly when
    // the database already has them.
    for (final ddl in const [
      'ALTER TABLE materials ADD COLUMN link TEXT',
      'ALTER TABLE materials ADD COLUMN file_path TEXT',
      'ALTER TABLE modules ADD COLUMN folder_name TEXT',
      'ALTER TABLE modules ADD COLUMN term_id INTEGER',
      'ALTER TABLE questions ADD COLUMN term_id INTEGER',
      'ALTER TABLE exams ADD COLUMN term_id INTEGER',
      'ALTER TABLE questions ADD COLUMN tags TEXT',
      'ALTER TABLE study_plans ADD COLUMN term_id INTEGER',
      'ALTER TABLE exam_questions ADD COLUMN form_id INTEGER',
      "ALTER TABLE exams ADD COLUMN kind TEXT NOT NULL DEFAULT 'exam'",
      'ALTER TABLE question_options ADD COLUMN image BLOB',
      'ALTER TABLE questions ADD COLUMN lo_id INTEGER',
      '''CREATE TABLE IF NOT EXISTS learning_objectives(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        term_id INTEGER,
        module_id INTEGER,
        code TEXT,
        text TEXT NOT NULL,
        position INTEGER NOT NULL DEFAULT 0
      )''',
      'ALTER TABLE exam_forms ADD COLUMN shuffle_questions INTEGER NOT NULL DEFAULT 0',
      'ALTER TABLE exam_forms ADD COLUMN shuffle_options INTEGER NOT NULL DEFAULT 0',
      'ALTER TABLE terms ADD COLUMN university TEXT',
      'ALTER TABLE terms ADD COLUMN faculty TEXT',
      'ALTER TABLE terms ADD COLUMN department TEXT',
      'ALTER TABLE terms ADD COLUMN year TEXT',
      'ALTER TABLE terms ADD COLUMN code TEXT',
      'ALTER TABLE terms ADD COLUMN start_date TEXT',
      'ALTER TABLE study_sessions ADD COLUMN date TEXT',
      'ALTER TABLE study_sessions ADD COLUMN remind_minutes INTEGER NOT NULL DEFAULT 0',
      'ALTER TABLE study_sessions ADD COLUMN group_id INTEGER',
      'ALTER TABLE study_sessions ADD COLUMN topic_id INTEGER',
      'ALTER TABLE study_sessions ADD COLUMN lecturer TEXT',
      'ALTER TABLE week_names ADD COLUMN start_date TEXT',
      'ALTER TABLE topics ADD COLUMN body TEXT',
      'ALTER TABLE questions ADD COLUMN suggested_min REAL NOT NULL DEFAULT 0',
      'ALTER TABLE attempts ADD COLUMN user_id INTEGER',
      'ALTER TABLE modules ADD COLUMN week_start INTEGER',
      'ALTER TABLE modules ADD COLUMN week_end INTEGER',
      'ALTER TABLE topics ADD COLUMN week_no INTEGER',
      'ALTER TABLE course_specs ADD COLUMN topic_id INTEGER',
    ]) {
      try {
        await b.execute(ddl);
      } catch (_) {}
    }
    await _migrateTerms(b);
    await _migrateExamForms(b);
  }

  /// Every exam gets a first form (Form A) and its questions move into it, so
  /// an exam made before forms existed keeps exactly the paper it had.
  static Future<void> _migrateExamForms(Backend b) async {
    final exams = await b.rawQuery('SELECT id, form FROM exams');
    for (final e in exams) {
      final examId = e['id'] as int;
      final existing = await b.rawQuery('SELECT id FROM exam_forms WHERE exam_id = ? LIMIT 1', [examId]);
      var formId = existing.isEmpty ? null : existing.first['id'] as int?;
      if (formId == null) {
        formId = await b.insert('exam_forms', {
          'exam_id': examId,
          'name': 'Form ${(e['form'] ?? 'A')}',
          'position': 0,
        });
      }
      await b.execute('UPDATE exam_questions SET form_id = $formId WHERE exam_id = $examId AND form_id IS NULL');
    }
  }

  /// Every bank belongs to a term. Existing data goes into the first term so
  /// nothing is lost when the term layer is added to a database in use.
  static Future<void> _migrateTerms(Backend b) async {
    final rows = await b.rawQuery('SELECT id FROM terms ORDER BY position ASC, id ASC LIMIT 1');
    var termId = rows.isEmpty ? null : rows.first['id'] as int?;
    if (termId == null) {
      termId = await b.insert('terms', {
        'name': 'First term',
        'position': 0,
        'created_at': DateTime.now().toIso8601String(),
      });
    }
    await b.execute('UPDATE modules SET term_id = $termId WHERE term_id IS NULL');
    await b.execute('UPDATE questions SET term_id = $termId WHERE term_id IS NULL');
    await b.execute('UPDATE exams SET term_id = $termId WHERE term_id IS NULL');
    await b.execute('UPDATE study_plans SET term_id = $termId WHERE term_id IS NULL');
  }

  static const schema = <String>[
    '''CREATE TABLE IF NOT EXISTS terms(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      position INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL,
      university TEXT,
      faculty TEXT,
      department TEXT,
      year TEXT,
      code TEXT,
      start_date TEXT
    )''',
    '''CREATE TABLE IF NOT EXISTS term_files(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      term_id INTEGER,
      title TEXT NOT NULL,
      filename TEXT,
      mime_type TEXT,
      size_bytes INTEGER NOT NULL DEFAULT 0,
      data BLOB,
      file_path TEXT,
      created_at TEXT NOT NULL
    )''',
    '''CREATE TABLE IF NOT EXISTS week_names(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      term_id INTEGER,
      week_no INTEGER NOT NULL,
      name TEXT NOT NULL
    )''',
    '''CREATE TABLE IF NOT EXISTS term_weeks(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      term_id INTEGER,
      week_no INTEGER NOT NULL,
      kind TEXT NOT NULL DEFAULT 'teaching'
    )''',
    '''CREATE TABLE IF NOT EXISTS osce_station_types(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      term_id INTEGER,
      name TEXT NOT NULL,
      fields TEXT NOT NULL DEFAULT 'patient',
      builtin INTEGER NOT NULL DEFAULT 0,
      hidden INTEGER NOT NULL DEFAULT 0,
      position INTEGER NOT NULL DEFAULT 0
    )''',
    '''CREATE TABLE IF NOT EXISTS osce_stations(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      question_id INTEGER NOT NULL,
      station_no TEXT,
      type_id INTEGER,
      objective TEXT,
      venue TEXT,
      minutes INTEGER NOT NULL DEFAULT 0,
      total_marks REAL NOT NULL DEFAULT 0,
      resources TEXT,
      opening TEXT,
      scenario TEXT,
      patient_name TEXT,
      patient_age TEXT,
      complaint TEXT,
      setting TEXT,
      examiner_instructions TEXT,
      student_instructions TEXT,
      attachment_name TEXT,
      attachment BLOB
    )''',
    '''CREATE TABLE IF NOT EXISTS osce_checklist(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      question_id INTEGER NOT NULL,
      text TEXT NOT NULL,
      marks REAL NOT NULL DEFAULT 0,
      position INTEGER NOT NULL DEFAULT 0
    )''',
    '''CREATE TABLE IF NOT EXISTS course_specs(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      term_id INTEGER,
      module_id INTEGER NOT NULL,
      objectives TEXT,
      ilos TEXT,
      content TEXT,
      methods TEXT,
      assessment TEXT
    )''',
    '''CREATE TABLE IF NOT EXISTS blueprint_targets(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      term_id INTEGER,
      topic_id INTEGER NOT NULL,
      count INTEGER NOT NULL DEFAULT 0
    )''',
    '''CREATE TABLE IF NOT EXISTS modules(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      code TEXT NOT NULL,
      name TEXT NOT NULL,
      description TEXT,
      color TEXT NOT NULL DEFAULT '#4F46E5',
      position INTEGER NOT NULL DEFAULT 0,
      folder_name TEXT,
      created_at TEXT NOT NULL
    )''',
    '''CREATE TABLE IF NOT EXISTS topics(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      module_id INTEGER NOT NULL REFERENCES modules(id) ON DELETE CASCADE,
      name TEXT NOT NULL,
      position INTEGER NOT NULL DEFAULT 0
    )''',
    '''CREATE TABLE IF NOT EXISTS chapter_tables(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      topic_id INTEGER NOT NULL REFERENCES topics(id) ON DELETE CASCADE,
      title TEXT,
      columns_json TEXT NOT NULL DEFAULT '[]',
      rows_json TEXT NOT NULL DEFAULT '[]',
      position INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL
    )''',
    '''CREATE TABLE IF NOT EXISTS materials(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      module_id INTEGER NOT NULL REFERENCES modules(id) ON DELETE CASCADE,
      topic_id INTEGER REFERENCES topics(id) ON DELETE SET NULL,
      title TEXT NOT NULL,
      filename TEXT,
      mime_type TEXT,
      size_bytes INTEGER NOT NULL DEFAULT 0,
      data BLOB,
      link TEXT,
      file_path TEXT,
      created_at TEXT NOT NULL
    )''',
    '''CREATE TABLE IF NOT EXISTS questions(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      module_id INTEGER REFERENCES modules(id) ON DELETE SET NULL,
      topic_id INTEGER REFERENCES topics(id) ON DELETE SET NULL,
      type TEXT NOT NULL,
      code TEXT,
      text TEXT NOT NULL,
      text_ar TEXT,
      explanation TEXT,
      difficulty TEXT NOT NULL DEFAULT 'medium',
      bloom TEXT,
      marks REAL NOT NULL DEFAULT 1,
      suggested_min REAL NOT NULL DEFAULT 0,
      image BLOB,
      case_text TEXT,
      model_answer TEXT,
      rubric TEXT,
      used_count INTEGER NOT NULL DEFAULT 0,
      status TEXT NOT NULL DEFAULT 'published',
      tags TEXT,
      created_at TEXT NOT NULL,
      updated_at TEXT
    )''',
    '''CREATE TABLE IF NOT EXISTS question_options(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      question_id INTEGER NOT NULL REFERENCES questions(id) ON DELETE CASCADE,
      label TEXT NOT NULL,
      text TEXT NOT NULL,
      is_correct INTEGER NOT NULL DEFAULT 0,
      position INTEGER NOT NULL DEFAULT 0
    )''',
    '''CREATE TABLE IF NOT EXISTS question_subparts(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      question_id INTEGER NOT NULL REFERENCES questions(id) ON DELETE CASCADE,
      prompt TEXT NOT NULL,
      marks REAL NOT NULL DEFAULT 1,
      model_answer TEXT,
      position INTEGER NOT NULL DEFAULT 0
    )''',
    '''CREATE TABLE IF NOT EXISTS subpart_options(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      subpart_id INTEGER NOT NULL REFERENCES question_subparts(id) ON DELETE CASCADE,
      label TEXT NOT NULL DEFAULT '',
      text TEXT NOT NULL,
      is_correct INTEGER NOT NULL DEFAULT 0,
      position INTEGER NOT NULL DEFAULT 0
    )''',
    '''CREATE TABLE IF NOT EXISTS exams(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      title TEXT NOT NULL,
      code TEXT,
      duration_min INTEGER NOT NULL DEFAULT 60,
      total_marks REAL NOT NULL DEFAULT 0,
      form TEXT NOT NULL DEFAULT 'A',
      status TEXT NOT NULL DEFAULT 'draft',
      notes TEXT,
      created_at TEXT NOT NULL
    )''',
    '''CREATE TABLE IF NOT EXISTS exam_questions(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      exam_id INTEGER NOT NULL REFERENCES exams(id) ON DELETE CASCADE,
      question_id INTEGER NOT NULL REFERENCES questions(id) ON DELETE CASCADE,
      position INTEGER NOT NULL DEFAULT 0,
      marks REAL NOT NULL DEFAULT 1,
      form_id INTEGER
    )''',
    '''CREATE TABLE IF NOT EXISTS exam_forms(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      exam_id INTEGER NOT NULL REFERENCES exams(id) ON DELETE CASCADE,
      name TEXT NOT NULL,
      position INTEGER NOT NULL DEFAULT 0,
      shuffle_questions INTEGER NOT NULL DEFAULT 0,
      shuffle_options INTEGER NOT NULL DEFAULT 0
    )''',
    '''CREATE TABLE IF NOT EXISTS attempts(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      exam_id INTEGER REFERENCES exams(id) ON DELETE SET NULL,
      user_id INTEGER,
      mode TEXT NOT NULL DEFAULT 'practice',
      started_at TEXT NOT NULL,
      finished_at TEXT,
      score REAL,
      total REAL,
      question_ids TEXT
    )''',
    '''CREATE TABLE IF NOT EXISTS attempt_answers(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      attempt_id INTEGER NOT NULL REFERENCES attempts(id) ON DELETE CASCADE,
      question_id INTEGER NOT NULL,
      answer TEXT,
      is_correct INTEGER,
      marks_awarded REAL
    )''',
    '''CREATE TABLE IF NOT EXISTS reviews(
      question_id INTEGER PRIMARY KEY,
      due_at TEXT NOT NULL,
      streak INTEGER NOT NULL DEFAULT 0,
      updated_at TEXT NOT NULL
    )''',
    '''CREATE TABLE IF NOT EXISTS users(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      username TEXT NOT NULL UNIQUE,
      password_hash TEXT NOT NULL,
      salt TEXT NOT NULL,
      role TEXT NOT NULL DEFAULT 'viewer',
      active INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL
    )''',
    '''CREATE TABLE IF NOT EXISTS class_groups(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      term_id INTEGER,
      name TEXT NOT NULL,
      student_count INTEGER NOT NULL DEFAULT 0,
      position INTEGER NOT NULL DEFAULT 0
    )''',
    '''CREATE TABLE IF NOT EXISTS groups(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      created_at TEXT NOT NULL
    )''',
    '''CREATE TABLE IF NOT EXISTS group_members(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      group_id INTEGER NOT NULL REFERENCES groups(id) ON DELETE CASCADE,
      user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE
    )''',
    '''CREATE TABLE IF NOT EXISTS exam_assignments(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      exam_id INTEGER NOT NULL REFERENCES exams(id) ON DELETE CASCADE,
      user_id INTEGER REFERENCES users(id) ON DELETE CASCADE,
      group_id INTEGER REFERENCES groups(id) ON DELETE CASCADE,
      available_from TEXT,
      deadline TEXT,
      attempts_allowed INTEGER NOT NULL DEFAULT 1,
      created_at TEXT NOT NULL
    )''',
    '''CREATE TABLE IF NOT EXISTS study_plans(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      term_id INTEGER,
      created_at TEXT NOT NULL
    )''',
    '''CREATE TABLE IF NOT EXISTS study_sessions(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      plan_id INTEGER NOT NULL REFERENCES study_plans(id) ON DELETE CASCADE,
      weekday INTEGER NOT NULL,
      start_time TEXT NOT NULL,
      end_time TEXT NOT NULL,
      topic TEXT NOT NULL,
      place TEXT,
      university TEXT,
      module_id INTEGER REFERENCES modules(id) ON DELETE SET NULL,
      topic_id INTEGER,
      lecturer TEXT,
      done INTEGER NOT NULL DEFAULT 0,
      date TEXT,
      remind_minutes INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL
    )''',
    '''CREATE TABLE IF NOT EXISTS trash(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      kind TEXT NOT NULL DEFAULT 'question',
      title TEXT NOT NULL,
      payload TEXT NOT NULL,
      deleted_at TEXT NOT NULL
    )''',
    'CREATE TABLE IF NOT EXISTS settings(key TEXT PRIMARY KEY, value TEXT)',
    '''CREATE TABLE IF NOT EXISTS exam_days(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      term_id INTEGER,
      title TEXT NOT NULL,
      date TEXT NOT NULL,
      kind TEXT NOT NULL DEFAULT 'exam',
      exam_id INTEGER REFERENCES exams(id) ON DELETE SET NULL,
      created_at TEXT NOT NULL
    )''',
    'CREATE INDEX IF NOT EXISTS idx_questions_module ON questions(module_id)',
    'CREATE INDEX IF NOT EXISTS idx_questions_topic ON questions(topic_id)',
    'CREATE INDEX IF NOT EXISTS idx_topics_module ON topics(module_id)',
    'CREATE INDEX IF NOT EXISTS idx_options_question ON question_options(question_id)',
  ];
}
