import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';

void main() {
  group('slang CLDR pluralization (ru: 0, 1, 2, 5, 11, 21, 22; en: 0, 1, 2, 5)', () {
    late Translations en;
    late Translations ru;

    setUpAll(() async {
      en = await AppLocale.en.build();
      ru = await AppLocale.ru.build();
    });

    test('creator.titlesCount & views.listTitles & views.yearSummaryCount', () {
      for (final fn in <String Function({required num count})>[
        ru.creator.titlesCount,
        ru.views.listTitles,
        ru.views.yearSummaryCount,
        ru.importModal.customFolderCountLabel,
      ]) {
        expect(fn(count: 0), '0 тайтлов');
        expect(fn(count: 1), '1 тайтл');
        expect(fn(count: 2), '2 тайтла');
        expect(fn(count: 5), '5 тайтлов');
        expect(fn(count: 11), '11 тайтлов');
        expect(fn(count: 21), '21 тайтл');
        expect(fn(count: 22), '22 тайтла');
      }

      for (final fn in <String Function({required num count})>[
        en.creator.titlesCount,
        en.views.listTitles,
        en.views.yearSummaryCount,
        en.importModal.customFolderCountLabel,
      ]) {
        expect(fn(count: 0), '0 titles');
        expect(fn(count: 1), '1 title');
        expect(fn(count: 2), '2 titles');
        expect(fn(count: 5), '5 titles');
      }
    });

    test('views.smartPreviewCount', () {
      expect(ru.views.smartPreviewCount(n: 0), 'Сейчас подходит: 0 тайтлов');
      expect(ru.views.smartPreviewCount(n: 1), 'Сейчас подходит: 1 тайтл');
      expect(ru.views.smartPreviewCount(n: 2), 'Сейчас подходит: 2 тайтла');
      expect(ru.views.smartPreviewCount(n: 5), 'Сейчас подходит: 5 тайтлов');
      expect(ru.views.smartPreviewCount(n: 11), 'Сейчас подходит: 11 тайтлов');
      expect(ru.views.smartPreviewCount(n: 21), 'Сейчас подходит: 21 тайтл');
      expect(ru.views.smartPreviewCount(n: 22), 'Сейчас подходит: 22 тайтла');

      expect(en.views.smartPreviewCount(n: 0), 'Currently matching: 0 titles');
      expect(en.views.smartPreviewCount(n: 1), 'Currently matching: 1 title');
      expect(en.views.smartPreviewCount(n: 2), 'Currently matching: 2 titles');
      expect(en.views.smartPreviewCount(n: 5), 'Currently matching: 5 titles');
    });

    test(
      'settingsModal.sources.providersCount (источник/источника/источников)',
      () {
        expect(
          ru.settingsModal.sources.providersCount(count: 0),
          '0 источников',
        );
        expect(ru.settingsModal.sources.providersCount(count: 1), '1 источник');
        expect(
          ru.settingsModal.sources.providersCount(count: 2),
          '2 источника',
        );
        expect(
          ru.settingsModal.sources.providersCount(count: 5),
          '5 источников',
        );
        expect(
          ru.settingsModal.sources.providersCount(count: 11),
          '11 источников',
        );
        expect(
          ru.settingsModal.sources.providersCount(count: 21),
          '21 источник',
        );
        expect(
          ru.settingsModal.sources.providersCount(count: 22),
          '22 источника',
        );

        expect(en.settingsModal.sources.providersCount(count: 0), '0 sources');
        expect(en.settingsModal.sources.providersCount(count: 1), '1 source');
        expect(en.settingsModal.sources.providersCount(count: 2), '2 sources');
        expect(en.settingsModal.sources.providersCount(count: 5), '5 sources');
      },
    );

    test('detail.linkedSourcesFieldsCount (поле/поля/полей)', () {
      expect(ru.detail.linkedSourcesFieldsCount(count: 0), '0 полей');
      expect(ru.detail.linkedSourcesFieldsCount(count: 1), '1 поле');
      expect(ru.detail.linkedSourcesFieldsCount(count: 2), '2 поля');
      expect(ru.detail.linkedSourcesFieldsCount(count: 5), '5 полей');
      expect(ru.detail.linkedSourcesFieldsCount(count: 11), '11 полей');
      expect(ru.detail.linkedSourcesFieldsCount(count: 21), '21 поле');
      expect(ru.detail.linkedSourcesFieldsCount(count: 22), '22 поля');

      expect(en.detail.linkedSourcesFieldsCount(count: 0), '0 fields');
      expect(en.detail.linkedSourcesFieldsCount(count: 1), '1 field');
      expect(en.detail.linkedSourcesFieldsCount(count: 2), '2 fields');
      expect(en.detail.linkedSourcesFieldsCount(count: 5), '5 fields');
    });

    test(
      'stats.heatmapTooltip & stats.heatmapTotal (действие/действия/действий)',
      () {
        expect(ru.stats.heatmapTotal(count: 0), '0 действий за год');
        expect(ru.stats.heatmapTotal(count: 1), '1 действие за год');
        expect(ru.stats.heatmapTotal(count: 2), '2 действия за год');
        expect(ru.stats.heatmapTotal(count: 5), '5 действий за год');
        expect(ru.stats.heatmapTotal(count: 11), '11 действий за год');
        expect(ru.stats.heatmapTotal(count: 21), '21 действие за год');
        expect(ru.stats.heatmapTotal(count: 22), '22 действия за год');

        expect(en.stats.heatmapTotal(count: 0), '0 actions this year');
        expect(en.stats.heatmapTotal(count: 1), '1 action this year');
        expect(en.stats.heatmapTotal(count: 2), '2 actions this year');
        expect(en.stats.heatmapTotal(count: 5), '5 actions this year');

        expect(
          ru.stats.heatmapTooltip(date: '2026-01-14', count: 0),
          '2026-01-14: 0 действий',
        );
        expect(
          ru.stats.heatmapTooltip(date: '2026-01-14', count: 1),
          '2026-01-14: 1 действие',
        );
        expect(
          ru.stats.heatmapTooltip(date: '2026-01-14', count: 2),
          '2026-01-14: 2 действия',
        );
        expect(
          ru.stats.heatmapTooltip(date: '2026-01-14', count: 5),
          '2026-01-14: 5 действий',
        );
        expect(
          ru.stats.heatmapTooltip(date: '2026-01-14', count: 11),
          '2026-01-14: 11 действий',
        );
        expect(
          ru.stats.heatmapTooltip(date: '2026-01-14', count: 21),
          '2026-01-14: 21 действие',
        );
        expect(
          ru.stats.heatmapTooltip(date: '2026-01-14', count: 22),
          '2026-01-14: 22 действия',
        );

        expect(
          en.stats.heatmapTooltip(date: '2026-01-14', count: 0),
          '2026-01-14: 0 actions',
        );
        expect(
          en.stats.heatmapTooltip(date: '2026-01-14', count: 1),
          '2026-01-14: 1 action',
        );
        expect(
          en.stats.heatmapTooltip(date: '2026-01-14', count: 2),
          '2026-01-14: 2 actions',
        );
        expect(
          en.stats.heatmapTooltip(date: '2026-01-14', count: 5),
          '2026-01-14: 5 actions',
        );
      },
    );

    test('episodes.seriesHeading (сезон/сезона/сезонов)', () {
      expect(ru.episodes.seriesHeading(n: 0), 'Сериал · 0 сезонов');
      expect(ru.episodes.seriesHeading(n: 1), 'Сериал · 1 сезон');
      expect(ru.episodes.seriesHeading(n: 2), 'Сериал · 2 сезона');
      expect(ru.episodes.seriesHeading(n: 5), 'Сериал · 5 сезонов');
      expect(ru.episodes.seriesHeading(n: 11), 'Сериал · 11 сезонов');
      expect(ru.episodes.seriesHeading(n: 21), 'Сериал · 21 сезон');
      expect(ru.episodes.seriesHeading(n: 22), 'Сериал · 22 сезона');

      expect(en.episodes.seriesHeading(n: 0), 'Series · 0 seasons');
      expect(en.episodes.seriesHeading(n: 1), 'Series · 1 season');
      expect(en.episodes.seriesHeading(n: 2), 'Series · 2 seasons');
      expect(en.episodes.seriesHeading(n: 5), 'Series · 5 seasons');
    });

    test(
      'goals.modal.templateBooks / templateGames / templateRetro & summaryOf',
      () {
        expect(ru.goals.modal.templateBooks(n: 0), 'Прочитать 0 книг');
        expect(ru.goals.modal.templateBooks(n: 1), 'Прочитать 1 книгу');
        expect(ru.goals.modal.templateBooks(n: 2), 'Прочитать 2 книги');
        expect(ru.goals.modal.templateBooks(n: 5), 'Прочитать 5 книг');
        expect(ru.goals.modal.templateBooks(n: 11), 'Прочитать 11 книг');
        expect(ru.goals.modal.templateBooks(n: 21), 'Прочитать 21 книгу');
        expect(ru.goals.modal.templateBooks(n: 22), 'Прочитать 22 книги');

        expect(en.goals.modal.templateBooks(n: 1), 'Read 1 book');
        expect(en.goals.modal.templateBooks(n: 2), 'Read 2 books');

        expect(ru.goals.modal.templateGames(n: 1), 'Пройти 1 игру');
        expect(ru.goals.modal.templateGames(n: 2), 'Пройти 2 игры');
        expect(ru.goals.modal.templateGames(n: 5), 'Пройти 5 игр');
        expect(ru.goals.modal.templateGames(n: 21), 'Пройти 21 игру');
        expect(ru.goals.modal.templateGames(n: 22), 'Пройти 22 игры');

        expect(en.goals.modal.templateGames(n: 1), 'Finish 1 game');
        expect(en.goals.modal.templateGames(n: 5), 'Finish 5 games');

        expect(
          ru.goals.modal.templateRetro(n: 1),
          'Ретро-марафон: 1 фильм до 2000 года',
        );
        expect(
          ru.goals.modal.templateRetro(n: 2),
          'Ретро-марафон: 2 фильма до 2000 года',
        );
        expect(
          ru.goals.modal.templateRetro(n: 5),
          'Ретро-марафон: 5 фильмов до 2000 года',
        );
        expect(
          ru.goals.modal.templateRetro(n: 21),
          'Ретро-марафон: 21 фильм до 2000 года',
        );

        expect(ru.goals.summaryOf(done: 1, total: 1), 'Выполнено 1 из 1 цели');
        expect(ru.goals.summaryOf(done: 1, total: 2), 'Выполнено 1 из 2 целей');
        expect(ru.goals.summaryOf(done: 0, total: 5), 'Выполнено 0 из 5 целей');
        expect(
          ru.goals.summaryOf(done: 3, total: 21),
          'Выполнено 3 из 21 цели',
        );

        expect(en.goals.summaryOf(done: 1, total: 1), '1 of 1 goal completed');
        expect(en.goals.summaryOf(done: 1, total: 2), '1 of 2 goals completed');
      },
    );

    test('backgroundJobs plurals, importModal.skippedDuplicatesWithCount, settingsModal.confirmMemory.hint, staleTriage.triageCompleteText', () {
      expect(
        ru.backgroundJobs.banner(count: 0),
        'Найдено тайтлов, где алгоритм сомневается в точном совпадении: 0',
      );
      expect(
        ru.backgroundJobs.banner(count: 1),
        'Найден 1 тайтл, где алгоритм сомневается в точном совпадении',
      );
      expect(
        ru.backgroundJobs.banner(count: 2),
        'Найдено 2 тайтла, где алгоритм сомневается в точном совпадении',
      );
      expect(
        ru.backgroundJobs.banner(count: 5),
        'Найдено 5 тайтлов, где алгоритм сомневается в точном совпадении',
      );
      expect(
        ru.backgroundJobs.banner(count: 11),
        'Найдено 11 тайтлов, где алгоритм сомневается в точном совпадении',
      );
      expect(
        ru.backgroundJobs.banner(count: 21),
        'Найден 21 тайтл, где алгоритм сомневается в точном совпадении',
      );
      expect(
        ru.backgroundJobs.banner(count: 22),
        'Найдено 22 тайтла, где алгоритм сомневается в точном совпадении',
      );

      expect(
        en.backgroundJobs.banner(count: 0),
        'No titles require match verification',
      );
      expect(
        en.backgroundJobs.banner(count: 1),
        '1 title found where the match algorithm is not fully confident',
      );
      expect(
        en.backgroundJobs.banner(count: 5),
        'Titles found where the match algorithm is not fully confident: 5',
      );

      expect(
        ru.backgroundJobs.keptToast(count: 1),
        'Оставлен без привязки 1 тайтл.',
      );
      expect(
        ru.backgroundJobs.keptToast(count: 2),
        'Оставлено без привязки 2 тайтла.',
      );
      expect(
        ru.backgroundJobs.keptToast(count: 5),
        'Оставлено без привязки 5 тайтлов.',
      );
      expect(
        ru.backgroundJobs.keptToast(count: 21),
        'Оставлен без привязки 21 тайтл.',
      );
      expect(
        ru.backgroundJobs.keptToast(count: 22),
        'Оставлено без привязки 22 тайтла.',
      );

      expect(
        ru.backgroundJobs.resolvedByPriorityToast(applied: 1, skipped: 2),
        contains('применено 1 совпадение.'),
      );
      expect(
        ru.backgroundJobs.resolvedByPriorityToast(applied: 2, skipped: 2),
        contains('применено 2 совпадения.'),
      );
      expect(
        ru.backgroundJobs.resolvedByPriorityToast(applied: 5, skipped: 2),
        contains('применено 5 совпадений.'),
      );
      expect(
        ru.backgroundJobs.resolvedByPriorityToast(applied: 21, skipped: 2),
        contains('применено 21 совпадение.'),
      );

      expect(
        ru.importModal.skippedDuplicatesWithCount(count: 0),
        'Пропущено дубликатов: 0',
      );
      expect(
        ru.importModal.skippedDuplicatesWithCount(count: 1),
        'Пропущен 1 дубликат',
      );
      expect(
        ru.importModal.skippedDuplicatesWithCount(count: 2),
        'Пропущено 2 дубликата',
      );
      expect(
        ru.importModal.skippedDuplicatesWithCount(count: 5),
        'Пропущено 5 дубликатов',
      );
      expect(
        ru.importModal.skippedDuplicatesWithCount(count: 21),
        'Пропущен 21 дубликат',
      );
      expect(
        ru.importModal.skippedDuplicatesWithCount(count: 22),
        'Пропущено 22 дубликата',
      );

      expect(
        en.importModal.skippedDuplicatesWithCount(count: 0),
        'Duplicates skipped: 0',
      );
      expect(
        en.importModal.skippedDuplicatesWithCount(count: 1),
        '1 duplicate skipped',
      );
      expect(
        en.importModal.skippedDuplicatesWithCount(count: 5),
        'Duplicates skipped: 5',
      );

      expect(
        ru.settingsModal.confirmMemory.hint(count: 0),
        startsWith('Нет запомненных решений:'),
      );
      expect(
        ru.settingsModal.confirmMemory.hint(count: 1),
        startsWith('Запомнено 1 решение.'),
      );
      expect(
        ru.settingsModal.confirmMemory.hint(count: 2),
        startsWith('Запомнено 2 решения.'),
      );
      expect(
        ru.settingsModal.confirmMemory.hint(count: 5),
        startsWith('Запомнено 5 решений.'),
      );
      expect(
        ru.settingsModal.confirmMemory.hint(count: 11),
        startsWith('Запомнено 11 решений.'),
      );
      expect(
        ru.settingsModal.confirmMemory.hint(count: 21),
        startsWith('Запомнено 21 решение.'),
      );

      expect(
        en.settingsModal.confirmMemory.hint(count: 0),
        startsWith('No remembered decisions yet:'),
      );
      expect(
        en.settingsModal.confirmMemory.hint(count: 1),
        startsWith('1 remembered decision.'),
      );
      expect(
        en.settingsModal.confirmMemory.hint(count: 2),
        startsWith('2 remembered decisions.'),
      );

      expect(
        ru.staleTriage.triageCompleteText(threshold: 1),
        contains('старше 1 дня.'),
      );
      expect(
        ru.staleTriage.triageCompleteText(threshold: 2),
        contains('старше 2 дней.'),
      );
      expect(
        ru.staleTriage.triageCompleteText(threshold: 21),
        contains('старше 21 дня.'),
      );
      expect(
        en.staleTriage.triageCompleteText(threshold: 1),
        contains('older than 1 day '),
      );
      expect(
        en.staleTriage.triageCompleteText(threshold: 2),
        contains('older than 2 days '),
      );
    });

    test('card zero-fallback plurals & timeBudget.summary & detail.autoRefreshInterval', () {
      expect(ru.card.chapters(current: 3, total: 0), '3 / — гл.');
      expect(ru.card.chapters(current: 3, total: 12), '3 / 12 гл.');
      expect(ru.card.chaptersTotal(total: 0), '— гл.');
      expect(ru.card.chaptersTotal(total: 12), '12 гл.');
      expect(ru.card.episodes(current: 1, total: 0), '1 / — эп.');
      expect(ru.card.episodes(current: 1, total: 24), '1 / 24 эп.');
      expect(ru.card.episodesTotal(total: 0), '— эп.');
      expect(ru.card.episodesTotal(total: 24), '24 эп.');
      expect(ru.card.pagesTotal(total: 0), '—');
      expect(ru.card.pagesTotal(total: 320), '320 стр.');

      expect(en.card.chapters(current: 3, total: 0), '3 / — ch.');
      expect(en.card.pagesTotal(total: 0), '—');
      expect(en.card.pagesTotal(total: 320), '320 pp.');

      expect(
        ru.timeBudget.summary(fitting: 4, finishable: 0),
        'Подходит тайтлов: 4',
      );
      expect(
        ru.timeBudget.summary(fitting: 4, finishable: 2),
        'Подходит тайтлов: 4 • 🔥 Можно добить: 2',
      );
      expect(
        en.timeBudget.summary(fitting: 4, finishable: 0),
        'Matching titles: 4',
      );
      expect(
        en.timeBudget.summary(fitting: 4, finishable: 2),
        'Matching titles: 4 • 🔥 Can finish: 2',
      );

      expect(en.detail.autoRefreshInterval(days: 1), 'every 1 day');
      expect(en.detail.autoRefreshInterval(days: 3), 'every 3 days');
      expect(ru.detail.autoRefreshInterval(days: 3), 'раз в 3 дн.');
    });

    test('translationsFor(locale) matches CLDR plurals synchronously', () {
      final ruDict = translationsFor(Locale.ru);
      final enDict = translationsFor(Locale.en);
      expect(ruDict.creator.titlesCount(count: 1), '1 тайтл');
      expect(ruDict.creator.titlesCount(count: 2), '2 тайтла');
      expect(ruDict.creator.titlesCount(count: 5), '5 тайтлов');
      expect(ruDict.creator.titlesCount(count: 11), '11 тайтлов');
      expect(ruDict.creator.titlesCount(count: 21), '21 тайтл');
      expect(ruDict.creator.titlesCount(count: 22), '22 тайтла');
      expect(enDict.creator.titlesCount(count: 0), '0 titles');
      expect(enDict.creator.titlesCount(count: 1), '1 title');
      expect(enDict.creator.titlesCount(count: 2), '2 titles');
    });
  });

  group('i18n JSON key parity & lazy locale switching', () {
    test('100% совпадение дерева ключей между en и ru .i18n.json файлами', () {
      final enDir = Directory('lib/i18n/en');
      final ruDir = Directory('lib/i18n/ru');
      expect(enDir.existsSync(), isTrue);
      expect(ruDir.existsSync(), isTrue);

      final enFiles = enDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.i18n.json'))
          .map((f) => f.uri.pathSegments.last)
          .toSet();
      final ruFiles = ruDir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.i18n.json'))
          .map((f) => f.uri.pathSegments.last)
          .toSet();

      expect(
        ruFiles,
        enFiles,
        reason: 'en и ru должны иметь одинаковый набор namespace-файлов',
      );

      const pluralKeys = {'zero', 'one', 'two', 'few', 'many', 'other'};

      Set<String> extractStructure(Map<String, dynamic> map, String prefix) {
        final paths = <String>{};
        for (final entry in map.entries) {
          if (entry.key.startsWith('@')) continue;
          final path = prefix.isEmpty ? entry.key : '$prefix.${entry.key}';
          final value = entry.value;
          if (value is Map<String, dynamic>) {
            final isPlural =
                value.isNotEmpty &&
                value.keys.every((k) => pluralKeys.contains(k));
            if (isPlural) {
              paths.add('$path<plural>');
            } else {
              paths.addAll(extractStructure(value, path));
            }
          } else if (value is List) {
            paths.add('$path<list:${value.length}>');
          } else {
            paths.add(path);
          }
        }
        return paths;
      }

      for (final fileName in enFiles) {
        final enJson = jsonDecode(
          File('${enDir.path}/$fileName').readAsStringSync(),
        ) as Map<String, dynamic>;
        final ruJson = jsonDecode(
          File('${ruDir.path}/$fileName').readAsStringSync(),
        ) as Map<String, dynamic>;

        final enPaths = extractStructure(enJson, '');
        final ruPaths = extractStructure(ruJson, '');
        expect(
          ruPaths,
          enPaths,
          reason: 'Дерево ключей в $fileName должно совпадать на 100%',
        );
      }
    });

    test(
      'lazy переключение AppLocale.ru ↔ AppLocale.en через LocaleSettings',
      () async {
        await LocaleSettings.setLocale(AppLocale.en);
        expect(LocaleSettings.currentLocale, AppLocale.en);
        expect(LocaleSettings.instance.isLocaleLoaded(AppLocale.en), isTrue);
        expect(t.common.save, 'Save');
        expect(t.views.listTitles(count: 2), '2 titles');

        await LocaleSettings.setLocale(AppLocale.ru);
        expect(LocaleSettings.currentLocale, AppLocale.ru);
        expect(LocaleSettings.instance.isLocaleLoaded(AppLocale.ru), isTrue);
        expect(t.common.save, 'Сохранить');
        expect(t.views.listTitles(count: 2), '2 тайтла');

        await LocaleSettings.setLocale(AppLocale.en);
        expect(LocaleSettings.currentLocale, AppLocale.en);
        expect(t.common.save, 'Save');
      },
    );
  });
}
