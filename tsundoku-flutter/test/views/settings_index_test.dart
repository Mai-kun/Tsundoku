import 'package:flutter_test/flutter_test.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/views/settings_view.dart';

void main() {
  test(
    'F13c appearance indexes localized controls and blur synonyms',
    () async {
      final index = SettingsSearchIndex();
      for (final (locale, words) in [
        (AppLocale.en, ['quotes', 'notes', 'blurred covers']),
        (AppLocale.ru, ['цитаты', 'заметки', 'размытие обложек', 'обложки']),
      ]) {
        final t = await locale.build();
        index.update(t);
        for (final term in [
          ...words,
          t.settingsModal.appearance.blurredCoverSources,
          t.settingsModal.appearance.quotesNotesTitle,
        ]) {
          expect(
            index.match(term),
            contains(SettingsTab.appearance),
            reason: term,
          );
        }
      }
      expect(index.match('quotes'), isNot(contains(SettingsTab.appearance)));
    },
  );
}
