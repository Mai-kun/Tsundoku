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
  'animelib': 'AnimeLib',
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

// Matches the provider capabilities advertised by the server, including the
// individual SocialLib sites. Used for suggestions even while offline.
const _sourceCategories = {
  'steam': {'game'},
  'rawg': {'game'},
  'anilist': {'anime', 'manga', 'book'},
  'animelib': {'anime'},
  'anixart': {'anime'},
  'shikimori': {'anime', 'manga', 'book'},
  'kitsu': {'anime', 'manga', 'book'},
  'mangalib': {'manga'},
  'hentailib': {'manga'},
  'mangadex': {'manga'},
  'mangaupdates': {'manga'},
  'openlibrary': {'book'},
  'livelib': {'book'},
  'tmdb': {'movie', 'tvshow'},
};

Set<String>? searchSourceCategories(String source) =>
    _sourceCategories[source.toLowerCase()];

List<String> searchCommandSuggestions(
  String token,
  Map<String, String> aliases, {
  bool includeSettings = false,
}) {
  final prefix = token[0];
  final segments = token.substring(1).toLowerCase().split('-');
  if (segments.length == 1) {
    final lead = segments.single;
    return [
      if (includeSettings && 'set'.startsWith(lead)) '${prefix}set',
      if (aliases.containsKey(lead) && !(includeSettings && lead == 'set'))
        '$prefix$lead',
      for (final alias in aliases.keys)
        if (alias != lead &&
            alias.startsWith(lead) &&
            !(includeSettings && alias == 'set'))
          '$prefix$alias',
    ];
  }
  if (segments.length != 2 || !aliases.containsKey(segments.first)) return [];

  final [lead, tail] = segments;
  final target = aliases[lead]!;
  final isCategory = searchCategoryTargets.contains(target);
  bool supports(String other) => isCategory
      ? _sourceCategories[other]?.contains(target) == true
      : _sourceCategories[target]?.contains(other) == true;
  return [
    if (aliases[tail] case final exact? when supports(exact))
      '$prefix$lead-$tail',
    for (final entry in aliases.entries)
      if (entry.key != tail &&
          entry.key.startsWith(tail) &&
          supports(entry.value))
        '$prefix$lead-${entry.key}',
  ];
}

final defaultSearchAliases = Map<String, String>.unmodifiable(
  AppLocale.en.translations.searchAliases.defaults,
);

class SearchCommand {
  const SearchCommand({
    required this.query,
    this.mediaType,
    this.source,
    this.prefix,
    this.settingsOnly = false,
  });

  final String query;
  final String? mediaType;
  final String? source;
  final String? prefix;
  final bool settingsOnly;
}

final _commandPattern = RegExp(r'^([\\/])([^\s]+)(?:\s+([\s\S]*))?$');
final _invalidAliasChars = RegExp(r'[\s\\/\-]');

SearchCommand parseOmniSearchCommand(
  String input,
  Map<String, String> aliases,
) {
  final match = _commandPattern.firstMatch(input.trim());
  if (match?[2]?.toLowerCase() == 'set') {
    return SearchCommand(
      query: match?[3]?.trim() ?? '',
      prefix: match?[1],
      settingsOnly: true,
    );
  }
  return parseSearchCommand(input, aliases);
}

SearchCommand parseSearchCommand(String input, [Map<String, String>? aliases]) {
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
