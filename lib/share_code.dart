import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'db/dao.dart';
import 'models.dart';

/// Sharing without a server. MedQ is offline: there is no address to host a
/// chapter or an exam on, so what travels is a code. The code is the content
/// itself, gzipped and written in base64: the teacher copies it into a message
/// (or a file) and the other device pastes it back and gets the chapter or the
/// exam with its questions. Nothing leaves the two devices.
const shareCodePrefix = 'MEDQ1:';

/// One exam with its questions, ready to paste.
String encodeExamCode(ExamRow exam, List<Question> questions) {
  final data = <String, Object?>{
    'v': 1,
    'kind': 'exam',
    'title': exam.title,
    'code': exam.code,
    'duration': exam.durationMin,
    'questions': [
      for (final q in questions)
        {
          'type': q.type,
          'text': q.text,
          'textAr': q.textAr,
          'explanation': q.explanation,
          'difficulty': q.difficulty,
          'marks': q.marks,
          'suggestedMin': q.suggestedMin,
          'caseText': q.caseText,
          'modelAnswer': q.modelAnswer,
          'rubric': q.rubric,
          'tags': q.tags,
          'options': [
            for (final o in q.options) {'label': o.label, 'text': o.text, 'correct': o.isCorrect},
          ],
        },
    ],
  };
  return _wrap(data);
}

/// One chapter: its name, its text and its references.
String encodeChapterCode(Topic topic, String references) {
  final data = <String, Object?>{
    'v': 1,
    'kind': 'chapter',
    'name': topic.name,
    'body': topic.body,
    'references': references,
  };
  return _wrap(data);
}

String _wrap(Map<String, Object?> data) {
  final bytes = utf8.encode(jsonEncode(data));
  final gz = GZipEncoder().encode(bytes);
  return shareCodePrefix + base64UrlEncode(gz);
}

/// Reads a pasted code back. Returns null when the text is not a MedQ code.
Map<String, Object?>? decodeShareCode(String raw) {
  var text = raw.trim();
  if (text.startsWith(shareCodePrefix)) text = text.substring(shareCodePrefix.length);
  text = text.replaceAll(RegExp(r'\s'), '');
  if (text.isEmpty) return null;
  try {
    final gz = base64Url.decode(base64Url.normalize(text));
    final plain = GZipDecoder().decodeBytes(Uint8List.fromList(gz));
    final data = jsonDecode(utf8.decode(plain));
    return data is Map<String, Object?> ? data : null;
  } catch (_) {
    return null;
  }
}

/// What a code holds, said in one line before anything is imported.
String describeShareCode(Map<String, Object?> data) {
  final kind = data['kind'];
  if (kind == 'exam') {
    final n = (data['questions'] as List?)?.length ?? 0;
    return 'An exam: ${data['title'] ?? ''} · $n questions · ${data['duration'] ?? 0} minutes';
  }
  if (kind == 'chapter') {
    final body = (data['body'] ?? '') as String;
    return 'A chapter: ${data['name'] ?? ''} · ${body.length} characters';
  }
  return 'Not a MedQ code.';
}

/// Writes an imported exam into the bank: the questions first, then the exam
/// that holds them, in the module it was given.
Future<int> importSharedExam(Map<String, Object?> data, {required int moduleId, int? topicId}) async {
  final ids = <int>[];
  for (final raw in (data['questions'] as List? ?? const [])) {
    if (raw is! Map) continue;
    final options = <DraftOption>[];
    for (final o in (raw['options'] as List? ?? const [])) {
      if (o is! Map) continue;
      options.add(DraftOption(
        '${o['label'] ?? ''}',
        text: '${o['text'] ?? ''}',
        correct: o['correct'] == true,
      ));
    }
    final id = await Dao.saveQuestion(QuestionDraft(
      moduleId: moduleId,
      topicId: topicId,
      type: '${raw['type'] ?? 'mcq'}',
      text: '${raw['text'] ?? ''}',
      textAr: raw['textAr'] as String?,
      explanation: raw['explanation'] as String?,
      difficulty: '${raw['difficulty'] ?? 'medium'}',
      marks: ((raw['marks'] ?? 1) as num).toDouble(),
      suggestedMin: ((raw['suggestedMin'] ?? 0) as num).toDouble(),
      caseText: raw['caseText'] as String?,
      modelAnswer: raw['modelAnswer'] as String?,
      rubric: raw['rubric'] as String?,
      tags: raw['tags'] as String?,
      options: options.isEmpty ? null : options,
    ));
    ids.add(id);
  }
  final examId = await Dao.saveExam(
    title: '${data['title'] ?? 'Shared exam'}',
    code: (data['code'] as String?)?.trim().isEmpty ?? true ? null : data['code'] as String?,
    durationMin: ((data['duration'] ?? 60) as num).toInt(),
    totalMarks: ids.isEmpty ? 0 : 0,
  );
  if (ids.isNotEmpty) await Dao.setExamQuestions(examId, ids);
  return examId;
}

/// Writes an imported chapter into a book, references and all.
Future<int> importSharedChapter(Map<String, Object?> data, {required int moduleId}) async {
  final id = await Dao.addTopicWithBody(
    moduleId,
    '${data['name'] ?? 'Shared chapter'}',
    body: (data['body'] as String?)?.trim(),
  );
  final refs = (data['references'] as String?)?.trim() ?? '';
  if (refs.isNotEmpty) await Dao.setChapterReferences(id, refs);
  return id;
}
