import 'dart:convert';

import 'models.dart';

/// Builds a Google Apps Script that creates a Google Form quiz in the teacher's
/// own account. Nothing to install and no developer setup: paste it into a
/// Google Sheet's script editor and press Run.
String buildFormScript({
  required String title,
  required List<Question> questions,
  String? description,
}) {
  final payload = {
    'title': title,
    'description': description ?? '',
    'questions': [
      for (final q in questions)
        {
          'text': _questionText(q),
          'kind': _kind(q),
          'marks': q.marks,
          'options': [
            for (final o in q.options) {'text': '${o.label}. ${o.text}', 'correct': o.isCorrect},
          ],
          'answer': _answerText(q),
          'explanation': q.hasExplanation ? q.explanation : '',
        },
    ],
  };
  return _script.replaceFirst('__MEDQ_DATA__', jsonEncode(payload));
}

String _questionText(Question q) {
  final bits = <String>[];
  if ((q.caseText ?? '').trim().isNotEmpty) bits.add(q.caseText!.trim());
  bits.add(q.text.trim());
  return bits.join('\n\n');
}

String _answerText(Question q) {
  final correct = q.options.where((o) => o.isCorrect).map((o) => '${o.label}. ${o.text}').join(', ');
  if (correct.isNotEmpty) return correct;
  return q.modelAnswer ?? '';
}

String _kind(Question q) {
  switch (q.type) {
    case 'mcq':
      return 'choice';
    case 'mr':
      return 'checkbox';
    case 'tf':
      return 'choice';
    case 'short':
    case 'fill':
      return 'text';
    default:
      return 'paragraph';
  }
}

/// The script itself. `__MEDQ_DATA__` is replaced by the exam as JSON.
const _script = r'''/**
 * MedQ -> Google Form
 *
 * 1. Go to sheets.new in the Google account you want the form in.
 * 2. Extensions > Apps Script. Delete what is there and paste this whole file.
 * 3. Save (the disk icon), then Run. Google asks for permission once: allow it.
 * 4. The form is created in your Drive as a quiz with the answers and marks
 *    already filled in. Its links are written in the first cells of the sheet.
 */
function createMedQForm() {
  var data = __MEDQ_DATA__;
  var form = FormApp.create(data.title);
  if (data.description) form.setDescription(data.description);
  form.setIsQuiz(true);
  form.setCollectEmail(false);
  form.setProgressBar(true);

  data.questions.forEach(function (q) {
    var item = null;
    if (q.kind === 'choice' && q.options.length > 0) {
      item = form.addMultipleChoiceItem();
      item.setTitle(q.text);
      item.setChoiceValues(q.options.map(function (o) { return o.text; }));
      item.setPoints(q.marks || 1);
      var correct = q.options.filter(function (o) { return o.correct; }).map(function (o) { return o.text; });
      if (correct.length > 0) {
        item.setChoices(q.options.map(function (o) {
          return item.createChoice(o.text, o.correct);
        }));
      }
    } else if (q.kind === 'checkbox' && q.options.length > 0) {
      item = form.addCheckboxItem();
      item.setTitle(q.text);
      item.setChoiceValues(q.options.map(function (o) { return o.text; }));
      item.setPoints(q.marks || 1);
      item.setChoices(q.options.map(function (o) {
        return item.createChoice(o.text, o.correct);
      }));
    } else if (q.kind === 'text') {
      item = form.addTextItem();
      item.setTitle(q.text);
      item.setPoints(q.marks || 1);
    } else {
      item = form.addParagraphTextItem();
      item.setTitle(q.text);
      item.setPoints(q.marks || 1);
      if (q.options.length > 0) {
        item.setHelpText(q.options.map(function (o) { return o.text; }).join('\n'));
      }
    }
    if (q.explanation) {
      item.setFeedbackForCorrect(FormApp.createFeedback().setText(q.explanation).build());
      item.setFeedbackForIncorrect(FormApp.createFeedback().setText('Answer: ' + q.answer).build());
    }
  });

  var sheet = SpreadsheetApp.getActiveSpreadsheet().getSheets()[0];
  sheet.getRange(1, 1).setValue('MedQ form: ' + data.title);
  sheet.getRange(2, 1).setValue('Edit link');
  sheet.getRange(2, 2).setValue(form.getEditUrl());
  sheet.getRange(3, 1).setValue('Send to students');
  sheet.getRange(3, 2).setValue(form.getPublishedUrl());
  sheet.getRange(4, 1).setValue('Responses');
  sheet.getRange(4, 2).setValue(form.shortenFormUrl(form.getPublishedUrl()));
  Logger.log('Form ready: ' + form.getPublishedUrl());
}
''';
