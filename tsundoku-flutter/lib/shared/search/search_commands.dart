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
    this._editorText,
  });

  final String query;
  final String? mediaType;
  final String? source;
  final String? prefix;
  final bool settingsOnly;
  final String? _editorText;

  // Keep the escape syntax in the input so submitting or editing it again is safe.
  String get editorText => _editorText ?? query;
}

const _commandStart = r'(?<!\S)([/\\])';
// Match the whole token so configured aliases can keep their existing spelling.
const _commandChars = r'[^/\\\s]';
final _commandPattern = RegExp('$_commandStart($_commandChars+)(?=\\s|\$)\\s*');
final _draftPattern = RegExp('$_commandStart$_commandChars*(?=\\s|\$)');
final _escapedPrefix = RegExp(r'(?<!\S)(//|\\\\)');
final _literalPrefix = RegExp(_commandStart);
final _invalidAliasChars = RegExp(r'[\s\\/\-]');

class SearchCommandDraft {
  const SearchCommandDraft(this.token, this.before, this.after);

  final String token;
  final String before;
  final String after;

  String withSuggestion(String suggestion) => '$before$suggestion$after';
}

SearchCommandDraft? findSearchCommandDraft(String input, int caret) {
  for (final match in _draftPattern.allMatches(input)) {
    if (caret > match.start && caret <= match.end) {
      return SearchCommandDraft(
        match[0]!,
        input.substring(0, match.start),
        input.substring(match.end),
      );
    }
  }
  return null;
}

String escapeSearchQuery(String query) =>
    query.replaceAllMapped(_literalPrefix, (match) => '${match[0]}${match[0]}');

SearchCommand parseOmniSearchCommand(
  String input,
  Map<String, String> aliases,
) => _parseSearchCommand(input, aliases, includeSettings: true);

SearchCommand parseSearchCommand(
  String input, [
  Map<String, String>? aliases,
]) => _parseSearchCommand(input, aliases ?? defaultSearchAliases);

SearchCommand _parseSearchCommand(
  String input,
  Map<String, String> aliases, {
  bool includeSettings = false,
}) {
  String? mediaType;
  String? source;
  String? prefix;
  var settingsOnly = false;
  final editorText = input.trim().replaceAllMapped(_commandPattern, (match) {
    final token = match[2]!.toLowerCase();
    if (includeSettings && token == 'set') {
      prefix = match[1];
      mediaType = null;
      source = null;
      settingsOnly = true;
      return '';
    }

    String? category;
    String? provider;
    for (final name in token.split('-')) {
      final target = aliases[name];
      if (searchCategoryTargets.contains(target) && category == null) {
        category = target;
      } else if (searchSourceLabels.containsKey(target) && provider == null) {
        provider = target;
      } else {
        return match[0]!;
      }
    }
    prefix = match[1];
    mediaType = category ?? mediaType;
    source = provider ?? source;
    settingsOnly = false;
    return '';
  }).trim();

  return SearchCommand(
    query: editorText.replaceAllMapped(_escapedPrefix, (match) => match[0]![0]),
    editorText: editorText,
    mediaType: mediaType,
    source: source,
    prefix: prefix,
    settingsOnly: settingsOnly,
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
