import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tsundoku_flutter/features/goals/goal_conditions.dart';

void main() {
  test('release edits retain case, sort order and unknown conditions', () {
    const original =
        '{"ReleaseYearTo":1999,"sortOrder":"desc","future":{"id":1}}';
    final conditions = GoalConditions(original);
    expect(conditions.to, '1999');
    expect(conditions.encode('', '1999'), original);
    expect(jsonDecode(conditions.encode('1998', '2000')!), {
      'releaseYearFrom': 1998,
      'ReleaseYearTo': 2000,
      'sortOrder': 'desc',
      'future': {'id': 1},
    });
    expect(jsonDecode(conditions.encode('', '')!), {
      'sortOrder': 'desc',
      'future': {'id': 1},
    });
  });

  test('custom filters validate and can be removed', () {
    final conditions = GoalConditions(null);
    expect(conditions.encode('', ''), isNull);
    expect(conditions.encode('', '1900'), '{"releaseYearTo":1900}');
    expect(() => conditions.encode('1999', '1998'), throwsFormatException);
    expect(() => conditions.encode('', 'abc'), throwsFormatException);
    expect(() => conditions.encode('0', ''), throwsFormatException);
    expect(GoalConditions('{"releaseYearTo":1999}').encode('', ''), isNull);
  });

  test('legacy filters are never silently dropped', () {
    for (final json in ['broken', '[]', '{"releaseYearFrom":"unknown"}']) {
      final conditions = GoalConditions(json);
      expect(conditions.editable, isFalse);
      expect(conditions.encode('', ''), json);
    }
  });
}
