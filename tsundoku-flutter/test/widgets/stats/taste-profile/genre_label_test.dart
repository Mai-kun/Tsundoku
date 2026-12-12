import 'package:flutter_test/flutter_test.dart';
import 'package:tsundoku_flutter/entities/media/model/genre_label.dart'
    as entity;
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/widgets/stats/taste-profile/genre_label.dart';

void main() {
  test('реэкспорт genreLabel возвращает локализованные жанры', () {
    final ruT = translationsFor(Locale.ru);
    final enT = translationsFor(Locale.en);
    expect(genreLabel('action', ruT, Locale.ru), 'Боевик');
    expect(genreLabel('action', enT, Locale.en), 'Action');
    expect(genreLabel('comedy', ruT, Locale.ru), 'Комедия');
    expect(
      genreLabel('Board & Card', ruT, Locale.ru),
      'Настольные и карточные',
    );
    expect(genreLabel('Board & Card', enT, Locale.en), 'Board & Card');
    expect(
      genreLabel('custom_unknown_genre', ruT, Locale.ru),
      'custom_unknown_genre',
    );
  });

  test(
    'isMediaTypeGenre распознаёт типы медиа и formatGenresList фильтрует их',
    () {
      final ruT = translationsFor(Locale.ru);
      for (final mediaType in [
        'Аниме',
        'Книга',
        'Манга',
        'Сериал',
        'Фильм',
        'Игра',
        'Anime',
        'Book',
        'Manga',
        'Movie',
        'TV Show',
        'Game',
      ]) {
        expect(isMediaTypeGenre(mediaType), isTrue, reason: mediaType);
      }
      expect(isMediaTypeGenre('Action'), isFalse);
      expect(isMediaTypeGenre('Board & Card'), isFalse);

      expect(
        entity.formatGenresList(
          ['Anime', 'Action', 'Книга', 'Board & Card', 'Игра'],
          ruT,
          Locale.ru,
        ),
        ['Боевик', 'Настольные и карточные'],
      );
    },
  );
}
