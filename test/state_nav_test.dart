import 'package:flutter_test/flutter_test.dart';
import 'package:medq/state.dart';

/// The shell draws a page by asking, in order, whether an editor, a paper, a
/// chapter, the topic page, the week or a topic's questions is open, and only
/// then falls back to the tab. A screen that changes the tab without clearing
/// those ids changes the state and leaves the old page on screen: the button
/// reads as dead. These are the cases that were exactly that, so they cannot
/// come back unnoticed.
void main() {
  final s = AppState.I;

  setUp(() {
    s.go(0);
  });

  test('practice from the topic page leaves the topic page behind', () {
    s.openTopicHub(7);
    expect(s.topicHubId, 7);
    s.practiceTopic(7, 'Heart failure');
    expect(s.nav, 3);
    expect(s.practiceTopicId, 7);
    expect(s.topicHubId, isNull);
  });

  test('practice from a topic\'s questions page leaves that page behind', () {
    s.openTopicQuestions(9);
    expect(s.topicQuestionsId, 9);
    s.practiceTopic(9, 'Heart failure');
    expect(s.nav, 3);
    expect(s.topicQuestionsId, isNull);
  });

  test('practice from the week page leaves the week behind', () {
    s.openWeek(4);
    expect(s.weekPageNo, 4);
    s.practiceWeek(4, 'Week 4');
    expect(s.nav, 3);
    expect(s.weekPageNo, isNull);
    expect(s.topicHubId, isNull);
  });

  test('opening a module from the topic page shows the module', () {
    s.openTopicHub(7);
    s.openModuleTopics(2);
    expect(s.moduleTopicsId, 2);
    expect(s.topicHubId, isNull);
  });

  test('the topic page\'s import goes to the import tab', () {
    s.openTopicHub(7);
    s.openImport(moduleId: 3, topicId: 7, topicName: 'Heart failure');
    expect(s.nav, 5);
    expect(s.topicHubId, isNull);
    expect(s.importTopicId, 7);
  });

  test('a paper opened from the topic page keeps the paper', () {
    s.openTopicHub(7);
    s.openPaper(5);
    expect(s.paperExamId, 5);
  });

  test('back returns to the page the tap came from', () {
    s.openTopicHub(7);
    s.practiceTopic(7, 'Heart failure');
    expect(s.topicHubId, isNull);
    s.back();
    expect(s.topicHubId, 7);
    expect(s.practiceTopicId, isNull);
  });
}
