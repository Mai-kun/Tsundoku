import '../i18n/generated/strings.g.dart';

const searchCategoryTargets = {
  'game',
  'anime',
  'manga',
  'book',
  'movie',
  'tvshow',
};

const searchSourceLabels = {
  'steam': 'Steam',
  'anilist': 'AniList',
  'mangalib': 'MangaLib',
  'hentailib': 'HentaiLib',
  'shikimori': 'Shikimori',
  'anixart': 'Anixart',
  'rawg': 'RAWG',
  'tmdb': 'TMDB',
  'openlibrary': 'Open Library',
  'livelib': 'LiveLib',
  'kitsu': 'Kitsu',
  'mangadex': 'MangaDex',
  'mangaupdates': 'MangaUpdates',
};

final defaultSearchAliases = Map<String, String>.unmodifiable(
  AppLocale.en.translations.searchAliases.defaults,
);

class SearchCommand {
  const SearchCommand({
    required this.query,
    this.mediaType,
    this.source,
    this.prefix,
  });

  final String query;
  final String? mediaType;
  final String? source;
  final String? prefix;
}

final _commandPattern = RegExp(r'^([\\/])([^\s]+)(?:\s+([\s\S]*))?$');
final _invalidAliasChars = RegExp(r'[\s\\/\-]');

SearchCommand parseSearchCommand(
  String input, [
  Map<String, String>? aliases,
]) {
  final text = input.trim();
  final match = _commandPattern.firstMatch(text);
  if (match == null) return SearchCommand(query: text);

  String? mediaType;
  String? source;
  final activeAliases = aliases ?? defaultSearchAliases;
  for (final name in match[2]!.toLowerCase().split('-')) {
    final target = activeAliases[name];
    if (searchCategoryTargets.contains(target) && mediaType == null) {
      mediaType = target;
    } else if (searchSourceLabels.containsKey(target) && source == null) {
      source = target;
    } else {
      return SearchCommand(query: text);
    }
  }
  return SearchCommand(
    query: match[3]?.trim() ?? '',
    mediaType: mediaType,
    source: source,
    prefix: match[1],
  );
}

enum SearchAliasError { invalid, duplicate }

SearchAliasError? validateSearchAlias(
  String name,
  Map<String, String> aliases, {
  String? editing,
}) {
  if (name.isEmpty || _invalidAliasChars.hasMatch(name)) {
    return SearchAliasError.invalid;
  }
  final normalized = name.toLowerCase();
  if (normalized != editing?.toLowerCase() && aliases.containsKey(normalized)) {
    return SearchAliasError.duplicate;
  }
  return null;
}

Map<String, String>? readSearchAliases(Object? value) {
  if (value is! List) return null;
  final aliases = <String, String>{};
  for (final entry in value) {
    if (entry is! Map ||
        entry['alias'] is! String ||
        entry['target'] is! String) {
      return null;
    }
    final name = (entry['alias'] as String).toLowerCase();
    final target = (entry['target'] as String).toLowerCase();
    if (validateSearchAlias(name, aliases) != null ||
        !(searchCategoryTargets.contains(target) ||
            searchSourceLabels.containsKey(target))) {
      return null;
    }
    aliases[name] = target;
  }
  return Map.unmodifiable(aliases);
}
