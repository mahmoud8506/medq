# MedQ

A question bank for medical courses. One Flutter code base builds the web app and the Android APK, and one local
SQLite database (`medq.db`) holds everything.

## What is in this build (0.1)

- **Dashboard** - live counts, per-module explanation coverage, question-type distribution, "needs work" list.
- **Modules** - module cards with topics, question counts and coverage.
- **Module editor** - name, code, description, colour; add / rename / reorder / delete topics; upload material
  (PDF, slides, images) stored inside the database.
- **Question bank** - search plus filters for module, topic, type, difficulty, Bloom, "never used" and "no
  explanation"; bulk select, move to another module and delete.
- **Question editor** - multiple choice (4 or 5 options, one correct), true/false, essay with model answer and
  rubric, case scenario with sub-questions and marks. Every question carries module, topic, difficulty, Bloom,
  marks, an optional Arabic RTL text, an explanation and an optional image.
- **Materials** - list of everything stored, with a text preview.
- **Exams / Practice / Import & Export / Settings** - read real data where there is any, and say plainly what is
  still to come.

Next: Excel import/export (the sheet layout is question in column A, correct answer number in column B, options
in C-G), the exam builder with A4 preview and Word/Excel export, practice mode, and the in-app PDF viewer.

## Database

`lib/db/db.dart` creates `medq.db` with 11 tables: modules, topics, materials, questions, question_options,
question_subparts, exams, exam_questions, attempts, attempt_answers, settings. Android uses sqflite; the web build
runs the same SQL through sqlite3 compiled to WebAssembly (`sqflite_common_ffi_web`).

`lib/db/seed_data.dart` seeds a CMS 241 demo bank: 6 modules, 33 topics, 43 questions, 2 exams and 4 material
files, so the app is usable the moment it opens.

## Build

```bash
flutter pub get
dart run sqflite_common_ffi_web:setup   # copies sqlite3.wasm and sqflite_sw.js into web/
flutter build web --release
flutter build apk --debug
```
