import 'package:flutter_test/flutter_test.dart';

import '../../tool/check_ui_localization.dart';

void main() {
  test('finds Cyrillic in source and escaped Cyrillic in string literals', () {
    final issues = inspectLocalization(r'''
// Русский комментарий
const escaped = '\u0410';
''');

    expect(issues.map((issue) => issue.line), [1, 2]);
    expect(issues.last.message, 'Escaped Cyrillic in Dart source');
  });

  test('finds locale branches and direct English widget labels', () {
    final issues = inspectLocalization('''
Widget greeting(bool isRu) {
  final title = isRu
      ? 'Greeting'
      : 'Welcome';
  return Tooltip(message: 'Open settings', child: Text('Settings'));
}
''');

    expect(
      issues.map((issue) => issue.message),
      containsAll([
        'Language-specific literal in a locale branch',
        'Hardcoded UI text',
      ]),
    );
    expect(issues.first.lastLine, greaterThan(issues.first.line));
  });

  test('finds literals behind concatenation and case formatting', () {
    final issues = inspectLocalization('''
final title = Text('Settings'.toUpperCase());
final caption = Text('Playing: ' + title);
''');

    expect(issues.map((issue) => issue.line), [1, 2]);
  });

  test(
    'accepts translation keys, locale selection, and numbers with punctuation',
    () {
      const source = r'''
final localeId = isRu ? 'ru_RU' : 'en_US';
final countLabel = Text('· $count');
final title = Tooltip(message: t.settings.title, child: Text(t.navigation.settings));
''';

      expect(inspectLocalization(source), isEmpty);
    },
  );
}
