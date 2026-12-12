import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tsundoku_flutter/entities/media/model/genre_label.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';

/// Жёсткий контракт «серверная таксономия ↔ клиентские переводы жанров».
///
/// Сервер ([MediaTracker.Server/Resources/genres-dictionary.json]) хранит жанры
/// только каноническими латинскими слагами (`taxonomy`, kind != format). Клиент
/// обязан иметь непустой перевод **каждого** слага в обоих локалях — иначе новый
/// жанр, добавленный на сервер, рендерится в UI сырым слагом. Тест падает со
/// списком всех недостающих слагов сразу, а не по одному.
void main() {
  // JSONC: серверный словарь правится руками (комментарии пропускаются так же,
  // как их пропускает GenreResolver при загрузке).
  Map<String, dynamic> readJsonc(String path) {
    final raw = File(path).readAsStringSync();
    final withoutComments = raw.replaceAll(
      RegExp(r'^\s*//.*$', multiLine: true),
      '',
    );
    return jsonDecode(withoutComments) as Map<String, dynamic>;
  }

  final serverTaxonomy =
      readJsonc(
            '../MediaTracker.Server/Resources/genres-dictionary.json',
          )['taxonomy']
          as Map<String, dynamic>;

  /// Жанровые слаги таксономии: форматы (anime, manga, book...) в жанры тайтла
  /// не попадают и в жёсткое покрытие не входят.
  final genreSlugs = serverTaxonomy.entries
      .where((e) => (e.value as Map<String, dynamic>)['kind'] != 'format')
      .map((e) => e.key)
      .toSet();

  final enJson =
      readJsonc('lib/i18n/en/genres.i18n.json')['genres(map)']
          as Map<String, dynamic>;
  final ruJson =
      readJsonc('lib/i18n/ru/genres.i18n.json')['genres(map)']
          as Map<String, dynamic>;

  group('Контракт: сервер taxonomy ↔ genres_*.i18n.json', () {
    test('серверный словарь содержит таксономию (sanity: тест не против пустой секции)', () {
      expect(
        genreSlugs,
        isNotEmpty,
        reason: 'taxonomy сервера не может быть пустой',
      );
      expect(genreSlugs, containsAll(['action', 'sci_fi', 'fantasy']));
    });

    test('каждый жанровый слаг таксономии переведён в en и ru (100%)', () {
      final missingEn = genreSlugs.where((s) => enJson[s] is! String).toList();
      final missingRu = genreSlugs.where((s) => ruJson[s] is! String).toList();

      expect(
        missingEn,
        isEmpty,
        reason:
            'Отсутствуют переводы в lib/i18n/en/genres.i18n.json '
            '(добавьте слаги в секцию genres(map)): ${missingEn.join(', ')}',
      );
      expect(
        missingRu,
        isEmpty,
        reason:
            'Отсутствуют переводы в lib/i18n/ru/genres.i18n.json '
            '(добавьте слаги в секцию genres(map)): ${missingRu.join(', ')}',
      );

      final emptyEn = genreSlugs
          .where((s) => (enJson[s] as String).trim().isEmpty)
          .toList();
      final emptyRu = genreSlugs
          .where((s) => (ruJson[s] as String).trim().isEmpty)
          .toList();
      expect(
        emptyEn,
        isEmpty,
        reason: 'Пустые en-переводы: ${emptyEn.join(', ')}',
      );
      expect(
        emptyRu,
        isEmpty,
        reason: 'Пустые ru-переводы: ${emptyRu.join(', ')}',
      );
    });

    test(
      'ru-переводы не содержат латинских заглушек (всякая ru-метка кириллична)',
      () {
        final stubs = <String>[];
        for (final slug in genreSlugs) {
          final label = ruJson[slug] as String?;
          if (label == null) continue; // ловится предыдущим тестом
          final hasCyrillic = label.runes.any(
            (r) => r >= 0x0400 && r <= 0x04FF,
          );
          if (!hasCyrillic) stubs.add('$slug -> "$label"');
        }

        expect(
          stubs,
          isEmpty,
          reason:
              'ru-переводы с непереведёнными латинскими заглушками '
              '(как "Board & Card"): ${stubs.join(', ')}',
        );
      },
    );

    test('en и ru карты покрывают один и тот же набор слагов', () {
      expect(
        ruJson.keys.toSet(),
        enJson.keys.toSet(),
        reason: 'genres(map) в en и ru должны покрывать одинаковые слаги',
      );
    });

    test('карты включают и форматы (для отображения значений Book_Format)', () {
      final formatSlugs = serverTaxonomy.entries
          .where((e) => (e.value as Map<String, dynamic>)['kind'] == 'format')
          .map((e) => e.key)
          .toSet();
      expect(formatSlugs, isNotEmpty);
      expect(enJson.keys.toSet(), containsAll(formatSlugs));
      expect(ruJson.keys.toSet(), containsAll(formatSlugs));
    });
  });

  group('Контракт: сгенерированный slang ↔ серверная таксономия', () {
    test('AppLocale.en.build() и AppLocale.ru.build() несут полную карту жанров', () async {
      final enMap = (await AppLocale.en.build()).genres.genres;
      final ruMap = (await AppLocale.ru.build()).genres.genres;

      final missingEn = genreSlugs.where((s) => enMap[s] == null).toList();
      final missingRu = genreSlugs.where((s) => ruMap[s] == null).toList();

      expect(
        missingEn,
        isEmpty,
        reason:
            'strings.g.dart (en) не содержит слагов: ${missingEn.join(', ')} — '
            'запустите dart run slang после правки genres.i18n.json',
      );
      expect(
        missingRu,
        isEmpty,
        reason:
            'strings.g.dart (ru) не содержит слагов: ${missingRu.join(', ')} — '
            'запустите dart run slang после правки genres.i18n.json',
      );

      // Сгенерированная карта синхронна с исходными JSON.
      expect(enMap.keys.toSet(), enJson.keys.toSet());
      expect(ruMap.keys.toSet(), ruJson.keys.toSet());
    });

    test(
      'genreLabel переводит каждый таксономический слаг в обеих локалях',
      () {
        final ruT = translationsFor(Locale.ru);
        final enT = translationsFor(Locale.en);

        final untranslated = <String>[];
        for (final slug in genreSlugs) {
          // genreLabel должен вернуть ровно карту: слаг канонический → без алиасов.
          final en = genreLabel(slug, enT, Locale.en);
          final ru = genreLabel(slug, ruT, Locale.ru);
          if (en != enT.genres.genres[slug]) untranslated.add('en:$slug');
          if (ru != ruT.genres.genres[slug]) untranslated.add('ru:$slug');
          if (en == slug || ru == slug) {
            untranslated.add('raw:$slug');
          }
        }

        expect(
          untranslated,
          isEmpty,
          reason:
              'genreLabel не локализует слаги через t.genres.genres: '
              '${untranslated.join(', ')}',
        );
      },
    );

    test('resolveGenreSlug резолвит legacy-алиасы в канонические слаги', () {
      // Немигрированные display names из старых строк БД / офлайн-дампов.
      expect(resolveGenreSlug('Board & Card'), 'board_and_card');
      expect(resolveGenreSlug('Sci-Fi'), 'sci_fi');
      expect(resolveGenreSlug('Slice of Life'), 'slice_of_life');
      expect(resolveGenreSlug('Боевик'), 'action');
      expect(resolveGenreSlug('Научная фантастика'), 'sci_fi');
      expect(resolveGenreSlug('Тёмное фэнтези'), 'dark_fantasy');
      // Канонический слаг идемпотентен.
      expect(resolveGenreSlug('sci_fi'), 'sci_fi');
      expect(resolveGenreSlug('  ACTION  '), 'action');
    });
  });
}
