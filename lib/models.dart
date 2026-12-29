import 'dart:typed_data';

/// Plain data models shared by the DB layer and the UI.
class Module {
  final int id;
  final String code;
  final String name;
  final String? description;
  final String color;
  final int position;
  final int topicCount;
  final int questionCount;
  final int materialCount;
  final int withExplanation;
  final String? folderName;

  /// The weeks of the term this module runs through. Equal numbers mean one
  /// week; null means it has not been placed in the plan yet.
  final int? weekStart;
  final int? weekEnd;

  const Module({
    required this.id,
    required this.code,
    required this.name,
    this.description,
    this.color = '#4F46E5',
    this.position = 0,
    this.topicCount = 0,
    this.questionCount = 0,
    this.materialCount = 0,
    this.withExplanation = 0,
    this.folderName,
    this.weekStart,
    this.weekEnd,
  });

  /// How many weeks the module runs over, at least one.
  int get weekSpan {
    final a = weekStart;
    final b = weekEnd ?? a;
    if (a == null || b == null) return 0;
    return b < a ? 1 : b - a + 1;
  }

  double get coverage => questionCount == 0 ? 0 : withExplanation / questionCount;
  int get missing => questionCount - withExplanation;
}

class Topic {
  final int id;
  final int moduleId;
  final String name;
  final int position;
  final int questionCount;

  /// The chapter text: a topic is the chapter of its module's book, and this
  /// is what the teacher writes inside it.
  final String? body;

  /// Character count for reader-only chapter summaries, where [body] was not
  /// selected from the database.
  final int? bodyLength;

  /// The week this topic was pinned to by hand. When it is null the topic
  /// follows its module's split.
  final int? weekNo;

  const Topic({
    required this.id,
    required this.moduleId,
    required this.name,
    this.position = 0,
    this.questionCount = 0,
    this.body,
    this.bodyLength,
    this.weekNo,
  });
}

/// A table inside a chapter: a header row and the rows under it, kept in the
/// topic so the chapter reads the same from the module and from the book.
class ChapterTable {
  final int id;
  final int topicId;
  final String title;
  final List<String> columns;
  final List<List<String>> rows;
  final int position;

  const ChapterTable({
    required this.id,
    required this.topicId,
    required this.title,
    required this.columns,
    required this.rows,
    this.position = 0,
  });

  bool get isEmpty => columns.isEmpty;
}

class QOption {
  final int id;
  final String label;
  final String text;
  final bool isCorrect;

  /// A picture inside the option itself: an ultrasound, a clinical photo.
  final Uint8List? image;

  const QOption({required this.id, required this.label, required this.text, required this.isCorrect, this.image});
}

class QSubpart {
  final int id;
  final String prompt;
  final String? modelAnswer;
  final double marks;

  /// When not empty, this sub-part is answered by picking an option instead of
  /// writing an answer, and it is marked the same way a multiple choice
  /// question is. Empty means the written answer above is what counts.
  final List<QOption> options;

  const QSubpart({required this.id, required this.prompt, this.modelAnswer, this.marks = 1, this.options = const []});

  bool get isChoice => options.isNotEmpty;
}

class Question {
  final int id;
  final int? moduleId;
  final int? topicId;
  final String type;
  final String? code;
  final String text;
  final String? textAr;
  final String? explanation;
  final String difficulty;
  final String? bloom;
  final double marks;

  /// How long this question should take, in minutes. Zero means not set.
  final double suggestedMin;
  final int usedCount;
  final String status;
  final String? moduleName;
  final String? moduleCode;
  final String? topicName;
  final List<QOption> options;
  final List<QSubpart> subparts;
  final String? caseText;
  final String? modelAnswer;
  final String? rubric;
  final String? tags;

  /// A picture that belongs to the question stem.
  final Uint8List? image;

  /// The learning objective this question serves, when it has one.
  final int? loId;

  const Question({
    required this.id,
    this.moduleId,
    this.topicId,
    required this.type,
    this.code,
    required this.text,
    this.textAr,
    this.explanation,
    this.difficulty = 'medium',
    this.bloom,
    this.marks = 1,
    this.suggestedMin = 0,
    this.usedCount = 0,
    this.status = 'published',
    this.moduleName,
    this.moduleCode,
    this.topicName,
    this.options = const [],
    this.subparts = const [],
    this.caseText,
    this.modelAnswer,
    this.rubric,
    this.tags,
    this.image,
    this.loId,
  });

  bool get hasExplanation => (explanation ?? '').trim().isNotEmpty;
  String get typeLabel => switch (type) {
        'mcq' => 'Multiple choice',
        'mr' => 'Multiple response',
        'tf' => 'True / False',
        'essay' => 'Essay',
        'short' => 'Short answer',
        'fill' => 'Fill in the blank',
        'ordering' => 'Ordering',
        'matching' => 'Matching',
        'image' => 'Image based',
        'case' => 'Case scenario',
        _ => type,
      };
  String get typeShort => switch (type) {
        'mcq' => 'MCQ',
        'mr' => 'MR',
        'tf' => 'T/F',
        'essay' => 'Essay',
        'short' => 'Short',
        'fill' => 'Fill-in',
        'ordering' => 'Order',
        'matching' => 'Match',
        'image' => 'Image',
        'case' => 'Case',
        _ => type.toUpperCase(),
      };
}

class Term {
  final int id;
  final String name;
  final int position;
  const Term({required this.id, required this.name, this.position = 0});
}

class MaterialItem {
  final int id;
  final int moduleId;
  final int? topicId;
  final String title;
  final String? filename;
  final String? mimeType;
  final int sizeBytes;
  final String? link;
  final String? filePath;
  final String? moduleName;
  final String? topicName;
  const MaterialItem({
    required this.id,
    required this.moduleId,
    this.topicId,
    required this.title,
    this.filename,
    this.mimeType,
    this.sizeBytes = 0,
    this.link,
    this.filePath,
    this.moduleName,
    this.topicName,
  });
}

class ExamRow {
  final int id;
  final String title;
  final String? code;
  final int durationMin;
  final double totalMarks;
  final String form;
  final String status;
  final int questionCount;
  final String createdAt;
  final String kind;
  const ExamRow({
    required this.id,
    required this.title,
    this.code,
    this.durationMin = 60,
    this.totalMarks = 0,
    this.form = 'A',
    this.status = 'draft',
    this.questionCount = 0,
    this.createdAt = '',
    this.kind = 'exam',
  });

  bool get isMock => kind == 'mock';
}

class Stats {
  final int questions;
  final int modules;
  final int topics;
  final int exams;
  final int materials;
  final int withExplanation;
  final Map<String, int> byType;
  final Map<String, int> byDifficulty;
  final List<Module> moduleRows;
  final List<Question> needsWork;
  const Stats({
    this.questions = 0,
    this.modules = 0,
    this.topics = 0,
    this.exams = 0,
    this.materials = 0,
    this.withExplanation = 0,
    this.byType = const {},
    this.byDifficulty = const {},
    this.moduleRows = const [],
    this.needsWork = const [],
  });
  double get coverage => questions == 0 ? 0 : withExplanation / questions;
}

/// A named teaching plan holding a weekly timetable.
class StudyPlan {
  final int id;
  final String name;
  const StudyPlan({required this.id, required this.name});
}

/// One weekly session: a day, a time window and what it covers.
/// A station type: the five standard ones are seeds, and the person can add
/// their own. [fields] says which stem fields the type shows - "patient" for a
/// real or simulated patient, "equipment" for a skills station, "attachment"
/// for an X-ray or a lab report.
class StationType {
  final int id;
  final int? termId;
  final String name;
  final Set<String> fields;
  final bool builtin;
  final bool hidden;

  const StationType({
    required this.id,
    this.termId,
    required this.name,
    required this.fields,
    this.builtin = false,
    this.hidden = false,
  });

  bool get showsPatient => fields.contains('patient');
  bool get showsEquipment => fields.contains('equipment');
  bool get showsAttachment => fields.contains('attachment');
}

/// One OSCE station attached to an OSCE question: the profile the examiner
/// reads, the stem the student meets, and the checklist the station is marked
/// against.
class OsceStation {
  final int questionId;
  final String stationNo;
  final int? typeId;
  final String objective;
  final String venue;
  final int minutes;
  final double totalMarks;
  final String resources;
  final String opening;
  final String scenario;
  final String patientName;
  final String patientAge;
  final String complaint;
  final String setting;
  final String examinerInstructions;
  final String studentInstructions;
  final String attachmentName;
  final Uint8List? attachment;
  final List<OsceItem> checklist;

  const OsceStation({
    required this.questionId,
    this.stationNo = '',
    this.typeId,
    this.objective = '',
    this.venue = '',
    this.minutes = 0,
    this.totalMarks = 0,
    this.resources = '',
    this.opening = '',
    this.scenario = '',
    this.patientName = '',
    this.patientAge = '',
    this.complaint = '',
    this.setting = '',
    this.examinerInstructions = '',
    this.studentInstructions = '',
    this.attachmentName = '',
    this.attachment,
    this.checklist = const [],
  });

  double get checklistMarks => checklist.fold<double>(0, (a, b) => a + b.marks);

  /// The share of the station's marks the checklist accounts for, so a
  /// mismatch shows before the sheet is printed.
  double get coverage => totalMarks <= 0 ? 0 : checklistMarks / totalMarks;
}

/// One observable item on the checklist, with its own mark.
class OsceItem {
  final int id;
  final String text;
  final double marks;
  const OsceItem({this.id = 0, required this.text, this.marks = 0});
}

/// A teaching group of one semester: Group A, Group B, and how many students
/// sit in it. Sessions point at one, so the same lecture can run for several
/// groups at the same hour in different rooms.
class ClassGroup {
  final int id;
  final int? termId;
  final String name;
  final int studentCount;

  const ClassGroup({required this.id, this.termId, required this.name, this.studentCount = 0});
}

class StudySession {
  final int id;
  final int planId;
  final int weekday; // 1 = Monday ... 7 = Sunday
  final String start; // HH:MM
  final String end; // HH:MM
  final String topic;
  final String? place;
  final String? university;
  final int? moduleId;
  final bool done;
  /// A real calendar day (yyyy-mm-dd) for a session that belongs to one week;
  /// null for a session that repeats every week on its weekday.
  final String? date;

  /// Minutes before the session when the reminder shows. 0 means no reminder.
  final int remindMinutes;

  /// The teaching group that attends this session, when it is a group session.
  final int? groupId;

  /// The topic this session teaches, when it is tied to one. The topic's
  /// material and questions are what the lesson screen shows.
  final int? topicId;

  /// Who teaches the lesson, as written on the lesson.
  final String? lecturer;


  const StudySession({
    required this.id,
    required this.planId,
    required this.weekday,
    required this.start,
    required this.end,
    required this.topic,
    this.place,
    this.university,
    this.moduleId,
    this.done = false,
    this.date,
    this.remindMinutes = 0,
    this.groupId,
    this.topicId,
    this.lecturer,
  });
}

/// A dated exam day inside a term: a real exam or a mock exam.
class ExamDay {
  final int id;
  final String title;
  final String date; // yyyy-mm-dd
  final String kind; // exam | mock
  const ExamDay({required this.id, required this.title, required this.date, this.kind = 'exam'});

  bool get isMock => kind == 'mock';
  DateTime? get day => DateTime.tryParse(date);

  int get daysLeft {
    final d = day;
    if (d == null) return 0;
    final today = DateTime.now();
    return DateTime(d.year, d.month, d.day).difference(DateTime(today.year, today.month, today.day)).inDays;
  }
}
