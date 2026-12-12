import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';

/// Полный цикл i18n (на базе slang): resolve ru/en, CLDR plural, функции,
/// массивы, persist-локаль (аналог localStorage).
void main() {
  setUpAll(() async {
    await LocaleSettings.setLocale(AppLocale.ru);
  });

  test(
    'slang: оба языка (en base, ru lazy) содержат единый набор ключей',
    () async {
      final en = await AppLocale.en.build();
      final ru = await AppLocale.ru.build();
      expect(en.common.add, 'Add');
      expect(ru.common.add, 'Добавить');
      expect(en.$meta.locale, AppLocale.en);
      expect(ru.$meta.locale, AppLocale.ru);
    },
  );

  group('Typed slang Translations / flatStringList / locales', () {
    test('типобезопасные строковые геттеры (ru/en)', () {
      final ru = translationsFor(Locale.ru);
      final en = translationsFor(Locale.en);
      expect(ru.common.add, 'Добавить');
      expect(en.common.add, 'Add');
      expect(ru.errors.requestFailed, isNotEmpty);
      expect(ru.common.loading, 'Загрузка…');
      expect(en.common.loading, 'Loading…');
      expect(ru.locale, Locale.ru);
      expect(en.locale, Locale.en);
    });

    test('slang flat_map: неизвестный путь → null, существующий → строка', () {
      final ru = translationsFor(Locale.ru);
      expect(ru['common.noSuchKey'], isNull);
      expect(ru['no.such.section'], isNull);
      expect(ru['common.add'], 'Добавить');
    });

    test('plural-метод full cycle (ru склонения, en plural)', () {
      final ru = translationsFor(Locale.ru);
      final en = translationsFor(Locale.en);
      // Русские CLDR-склонения:
      expect(ru.views.yearSummaryCount(count: 1), '1 тайтл');
      expect(ru.views.yearSummaryCount(count: 3), '3 тайтла');
      expect(ru.views.yearSummaryCount(count: 11), '11 тайтлов');
      expect(ru.views.yearSummaryCount(count: 21), '21 тайтл');
      expect(ru.views.yearSummaryCount(count: 100), '100 тайтлов');
      // Английский plural:
      expect(en.views.yearSummaryCount(count: 1), '1 title');
      expect(en.views.yearSummaryCount(count: 2), '2 titles');
    });

    test(r'интерполяция граничит с литеральной буквой ({sec}s)', () {
      final en = translationsFor(Locale.en);
      expect(en.activity.resetInSeconds(sec: 30), 'Reset in 30s');
    });

    test('flatStringList и списочные геттеры 1-в-1', () {
      final ru = translationsFor(Locale.ru);
      final en = translationsFor(Locale.en);
      expect(flatStringList(ru, 'stats.taste.personas.action_junkie.traits'), [
        'Высокий темп',
        'Драйв и зрелищность',
        'Боевой дух',
      ]);
      expect(flatStringList(en, 'stats.taste.personas.action_junkie.traits'), [
        'High tempo',
        'Kinetic spectacle',
        'Fighting spirit',
      ]);
      expect(ru.detail.readingFormatPresets, [
        'Электронная',
        'Печатная',
        'Аудиокнига',
      ]);
      expect(en.detail.readingFormatPresets, ['E-book', 'Print', 'Audiobook']);
    });

    test('locales: только ru/en (как в исходнике)', () {
      expect(locales.map((l) => l.wire), ['ru', 'en']);
      expect(Locale.tryFromWire('de'), isNull);
    });
  });

  group('I18nController (persist, аналог localStorage)', () {
    test('default ru (нет stored / stored не en)', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final ctrl = container.read(i18nProvider.notifier);
      await ctrl.loadStored();
      expect(container.read(i18nProvider), Locale.ru);
    });

    test('stored en → en; setLocale persist; reload → persisted', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final ctrl = container.read(i18nProvider.notifier);

      await ctrl.loadStored();
      expect(container.read(i18nProvider), Locale.ru);

      await ctrl.setLocale(Locale.en);
      expect(container.read(i18nProvider), Locale.en);

      // Persist произошёл: новый контейнер читает 'en'.
      final container2 = ProviderContainer();
      addTearDown(container2.dispose);
      await container2.read(i18nProvider.notifier).loadStored();
      expect(container2.read(i18nProvider), Locale.en);
    });

    test(
      r'tProvider пересоздаёт словарь при смене локали (аналог $state)',
      () async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final ctrl = container.read(i18nProvider.notifier);
        await ctrl.loadStored();

        expect(container.read(tProvider).common.cancel, 'Отмена');
        await ctrl.setLocale(Locale.en);
        expect(container.read(tProvider).common.cancel, 'Cancel');
      },
    );

    test('stored мусор → ru (localStorage.getItem !== "en")', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        storageKey: 'de',
      });
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await container.read(i18nProvider.notifier).loadStored();
      expect(container.read(i18nProvider), Locale.ru);
    });
  });
}
