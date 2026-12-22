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
    final backend = SqfliteBackend(db, label);
    _backend = backend;
    return backend;
  }

  static Future<void> _ensureSchema(Backend b) async {
    final rows = await b.rawQuery("SELECT name FROM sqlite_master WHERE type='table' AND name='modules'");
    if (rows.isNotEmpty) return;
    for (final sql in schema) {
      await b.execute(sql);
    }
    await seedDatabase(b);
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

  static const schema = <String>[
    '''CREATE TABLE modules(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      code TEXT NOT NULL,
      name TEXT NOT NULL,
      description TEXT,
      color TEXT NOT NULL DEFAULT '#4F46E5',
      position INTEGER NOT NULL DEFAULT 0,
      created_at TEXT NOT NULL
    )''',
    '''CREATE TABLE topics(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      module_id INTEGER NOT NULL REFERENCES modules(id) ON DELETE CASCADE,
      name TEXT NOT NULL,
      position INTEGER NOT NULL DEFAULT 0
    )''',
    '''CREATE TABLE materials(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      module_id INTEGER NOT NULL REFERENCES modules(id) ON DELETE CASCADE,
      topic_id INTEGER REFERENCES topics(id) ON DELETE SET NULL,
      title TEXT NOT NULL,
      filename TEXT,
      mime_type TEXT,
      size_bytes INTEGER NOT NULL DEFAULT 0,
      data BLOB,
      created_at TEXT NOT NULL
    )''',
    '''CREATE TABLE questions(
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
      image BLOB,
      case_text TEXT,
      model_answer TEXT,
      rubric TEXT,
      used_count INTEGER NOT NULL DEFAULT 0,
      status TEXT NOT NULL DEFAULT 'published',
      created_at TEXT NOT NULL,
      updated_at TEXT
    )''',
    '''CREATE TABLE question_options(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      question_id INTEGER NOT NULL REFERENCES questions(id) ON DELETE CASCADE,
      label TEXT NOT NULL,
      text TEXT NOT NULL,
      is_correct INTEGER NOT NULL DEFAULT 0,
      position INTEGER NOT NULL DEFAULT 0
    )''',
    '''CREATE TABLE question_subparts(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      question_id INTEGER NOT NULL REFERENCES questions(id) ON DELETE CASCADE,
      prompt TEXT NOT NULL,
      marks REAL NOT NULL DEFAULT 1,
      model_answer TEXT,
      position INTEGER NOT NULL DEFAULT 0
    )''',
    '''CREATE TABLE exams(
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
    '''CREATE TABLE exam_questions(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      exam_id INTEGER NOT NULL REFERENCES exams(id) ON DELETE CASCADE,
      question_id INTEGER NOT NULL REFERENCES questions(id) ON DELETE CASCADE,
      position INTEGER NOT NULL DEFAULT 0,
      marks REAL NOT NULL DEFAULT 1
    )''',
    '''CREATE TABLE attempts(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      exam_id INTEGER REFERENCES exams(id) ON DELETE SET NULL,
      mode TEXT NOT NULL DEFAULT 'practice',
      started_at TEXT NOT NULL,
      finished_at TEXT,
      score REAL,
      total REAL,
      question_ids TEXT
    )''',
    '''CREATE TABLE attempt_answers(
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      attempt_id INTEGER NOT NULL REFERENCES attempts(id) ON DELETE CASCADE,
      question_id INTEGER NOT NULL,
      answer TEXT,
      is_correct INTEGER,
      marks_awarded REAL
    )''',
    'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT)',
    'CREATE INDEX idx_questions_module ON questions(module_id)',
    'CREATE INDEX idx_questions_topic ON questions(topic_id)',
    'CREATE INDEX idx_topics_module ON topics(module_id)',
    'CREATE INDEX idx_options_question ON question_options(question_id)',
  ];
}
