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
      'path /unrecognized Hollow',
      'Re:Zero / Starting Life in Another World',
      'Fate/stay night',
      'https://store.steampowered.com/app/367520/Hollow_Knight/',
      '/',
    ]) {
      final parsed = parseSearchCommand(input);
      expect(parsed.prefix, isNull);
      expect(parsed.query, input);
    }
  });

  test('applies trailing, inline and separate command tokens', () {
    final trailing = parseSearchCommand('Hollow /game');
    expect(trailing.mediaType, 'game');
    expect(trailing.query, 'Hollow');

    final combined = parseSearchCommand(r'Hollow \gm-steam');
    expect(combined.mediaType, 'game');
    expect(combined.source, 'steam');
    expect(combined.query, 'Hollow');

    final inline = parseSearchCommand(r'Hollow /game Knight \steam /untitled');
    expect(inline.mediaType, 'game');
    expect(inline.source, 'steam');
    expect(inline.query, 'Hollow Knight /untitled');

    final settings = parseOmniSearchCommand(
      'reading /set',
      defaultSearchAliases,
    );
    expect(settings.settingsOnly, isTrue);
    expect(settings.query, 'reading');
  });

  test('escapes token prefixes and keeps those escapes in the editor', () {
    final escaped = parseSearchCommand(r'//game \\steam // \\');
    expect(escaped.prefix, isNull);
    expect(escaped.query, r'/game \steam / \');

    final mixed = parseSearchCommand(r'//game /an Fate/stay night \\steam');
    expect(mixed.mediaType, 'anime');
    expect(mixed.query, r'/game Fate/stay night \steam');
    expect(mixed.editorText, r'//game Fate/stay night \\steam');
    expect(parseSearchCommand(mixed.editorText).prefix, isNull);
    expect(parseSearchCommand(mixed.editorText).query, mixed.query);
    expect(
      parseSearchCommand(escapeSearchQuery(mixed.query)).query,
      mixed.query,
    );
  });

  test('finds the token at the caret and preserves surrounding words', () {
    const text = 'Hollow /gm- Knight';
    final draft = findSearchCommandDraft(text, 'Hollow /gm-'.length)!;
    expect(draft.token, '/gm-');
    expect(draft.withSuggestion('/gm-steam'), 'Hollow /gm-steam Knight');
    expect(findSearchCommandDraft(text, text.length), isNull);
    expect(findSearchCommandDraft('//game', 6), isNull);
    expect(findSearchCommandDraft('Fate/stay', 9), isNull);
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
