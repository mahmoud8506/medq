import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:medq/db/dao.dart';

/// The review row is written on every practice answer. It used to be written
/// with "INSERT ... ON CONFLICT ... DO UPDATE", which is a syntax error on any
/// SQLite older than 3.24 - the phone closed on the first answer of a practice
/// at 03:25 on 30 December. These tests pin both halves of the fix: the
/// schedule the row follows, and the statement that may never come back.
void main() {
  test('a new question, then the same question again', () {
    // A question answered right for the first time: one step in, back in 3.
    var streak = Dao.nextStreak(0, true);
    expect(streak, 1);
    expect(Dao.reviewDays(streak), 3);

    // The same question right again: one step further out.
    streak = Dao.nextStreak(streak, true);
    expect(streak, 2);
    expect(Dao.reviewDays(streak), 7);

    // A wrong answer starts the ladder again and comes back tomorrow.
    streak = Dao.nextStreak(streak, false);
    expect(streak, 0);
    expect(Dao.reviewDays(streak), 1);
  });

  test('the ladder stops at its last step', () {
    expect(Dao.reviewDays(99), 30);
    expect(Dao.reviewDays(-4), 1);
  });

  test('nothing in the database layer needs SQLite 3.24', () {
    final source = File('lib/db/dao.dart').readAsStringSync();
    // The clause itself - "ON CONFLICT(" and a target - because the comment
    // above recordReview names it in prose.
    final upsert = RegExp(r'ON\s+CONFLICT\s*\(');
    expect(upsert.hasMatch(source), isFalse,
        reason: 'ON CONFLICT(...) DO UPDATE is a syntax error before SQLite '
            '3.24, which phones still run. Write the row with INSERT OR '
            'REPLACE instead.');
  });
}
