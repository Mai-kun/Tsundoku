import 'package:flutter_test/flutter_test.dart';
import 'package:tsundoku_flutter/shared/search/search_commands.dart';

void main() {
  test(
    'suggests only compatible sources and categories for combined aliases',
    () {
      expect(
        searchCommandSuggestions('/an-', defaultSearchAliases),
        unorderedEquals([
          '/an-anilist',
          '/an-animelib',
          '/an-shikimori',
          '/an-anixart',
          '/an-kitsu',
        ]),
      );
      expect(
        searchCommandSuggestions(r'\gm-', defaultSearchAliases),
        unorderedEquals([r'\gm-steam', r'\gm-rawg']),
      );
      expect(
        searchCommandSuggestions('/mg-', defaultSearchAliases),
        containsAll([
          '/mg-mangalib',
          '/mg-hentailib',
          '/mg-mangadex',
          '/mg-mangaupdates',
        ]),
      );
      expect(
        searchCommandSuggestions('/steam-', {
          'steam': 'steam',
          'g': 'game',
          'a': 'anime',
        }),
        ['/steam-g'],
      );
    },
  );
  test('parses category and source commands with either prefix', () {
    final combined = parseSearchCommand(r'\GM-sTeaM   Hollow Knight');
    expect(combined.mediaType, 'game');
    expect(combined.source, 'steam');
    expect(combined.query, 'Hollow Knight');
    expect(combined.prefix, r'\');
    final manga = parseSearchCommand('/mg-anilist villain');
    expect(manga.mediaType, 'manga');
    expect(manga.source, 'anilist');
    expect(manga.query, 'villain');
    final category = parseSearchCommand('/anime');
    expect(category.mediaType, 'anime');
    expect(category.query, isEmpty);
    expect(parseSearchCommand('/ИГРЫ Hollow').mediaType, 'game');
    final source = parseSearchCommand(r'\steam');
    expect(source.source, 'steam');
    expect(source.mediaType, isNull);
    expect(source.query, isEmpty);
  });

  test('unknown and conflicting commands remain searchable text', () {
    for (final input in [
      '/unknown Hollow',
      '/anime-book Frieren',
      r'\gm- Hollow',
      'path /steam Hollow',
      '/',
    ]) {
      final parsed = parseSearchCommand(input);
      expect(parsed.prefix, isNull);
      expect(parsed.query, input);
    }
  });

  test('saved aliases replace their previous names and accept Cyrillic', () {
    final aliases = readSearchAliases([
      {'alias': 'МА', 'target': 'MANGA'},
      {'alias': 'st', 'target': 'steam'},
    ])!;
    final parsed = parseSearchCommand(r'\мА-ST title', aliases);
    expect(parsed.mediaType, 'manga');
    expect(parsed.source, 'steam');
    expect(parsed.query, 'title');
    expect(parseSearchCommand(r'\steam title', aliases).prefix, isNull);
    expect(readSearchAliases([]), isEmpty);
  });

  test(
    'rejects invalid names and case-insensitive collisions across targets',
    () {
      for (final name in ['', 'tw o', 'x-y', r'x\y', 'x/y']) {
        expect(
          validateSearchAlias(name, defaultSearchAliases),
          SearchAliasError.invalid,
        );
      }
      expect(
        validateSearchAlias('Steam', defaultSearchAliases),
        SearchAliasError.duplicate,
      );
      expect(
        validateSearchAlias('Steam', defaultSearchAliases, editing: 'steam'),
        isNull,
      );
      expect(
        readSearchAliases([
          {'alias': 'st', 'target': 'steam'},
          {'alias': 'ST', 'target': 'game'},
        ]),
        isNull,
      );
    },
  );
}
