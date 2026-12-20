/// Matches related entries by external ID, exact or normalized title variants, then film
/// title markers.
library;

import '../../shared/i18n/generated/legacy_widgets.g.dart' as legacy;
import '../../shared/types/index.dart' show MediaDetail, MediaItem;
import 'detail_types.dart' show RelatedEntry;

/// Remove punctuation and whitespace while retaining Latin, Cyrillic, and Japanese title
/// characters.
String normalizeTitle(String? s) {
  return (s ?? '')
      .toLowerCase()
      .replaceAll(RegExp(legacy.relatedPunctuationPattern), '')
      .replaceAll(RegExp(legacy.relatedNonTitleCharacterPattern), '')
      .trim();
}

bool hasMovieMarker(String? s) {
  if (s == null || s.isEmpty) return false;
  return RegExp(
        r'\b(movie|the\s+movie|film|the\s+film)\b',
        caseSensitive: false,
      ).hasMatch(s) ||
      RegExp(legacy.movieMarkerPattern, caseSensitive: false).hasMatch(s) ||
      RegExp(r'(劇場版|映画)').hasMatch(s);
}

/// Remove film markers and articles before comparing base titles.
String stripMovieMarker(String? s) {
  if (s == null || s.isEmpty) return '';
  return s
      .replaceAll(
        RegExp(
          r'\b(the\s+movie|movie|the\s+film|film)\b',
          caseSensitive: false,
        ),
        '',
      )
      .replaceAll(
        RegExp(legacy.movieTitleSuffixPattern, caseSensitive: false),
        '',
      )
      .replaceAll(RegExp(r'(劇場版|映画)'), '')
      .replaceAll(RegExp(r'\b(the|a|an)\b', caseSensitive: false), '')
      .trim();
}

String? _readItemRomaji(MediaItem item) {
  if (item.type.wire == 'game' || item.type.wire == 'book') return null;
  final val = item.romajiTitle?.trim();
  return (val != null && val.isNotEmpty) ? val : null;
}

String _source(String? value) => switch (value?.trim().toLowerCase()) {
  'movie database' => 'tmdb',
  'open library' => 'openlibrary',
  final source => source ?? '',
};

bool _compatible(RelatedEntry rel, MediaItem item) {
  final type = rel.type.trim().toLowerCase();
  if (type != 'anime') return type == item.type.wire;
  if (item.isAnime != true) return false;
  return switch (rel.format?.trim().toUpperCase()) {
    'MOVIE' => item.type.wire == 'movie',
    'TV' || 'TV_SHORT' => item.type.wire == 'tvshow',
    _ => item.type.wire == 'movie' || item.type.wire == 'tvshow',
  };
}

int? _year(int? year, String? date) {
  if (year != null && year > 0) return year;
  if (date == null || date.length < 4) return null;
  final parsed = int.tryParse(date.substring(0, 4));
  return parsed != null && parsed > 0 ? parsed : null;
}

Iterable<(String, String)> _sources(MediaItem item) sync* {
  yield (_source(item.externalSource), item.externalId?.trim() ?? '');
  for (final link in item.searchLinks) {
    yield (_source(link.source), link.externalId.trim());
  }
  if (item is MediaDetail && item.linkedSources != null) {
    for (final link in item.linkedSources!) {
      yield (_source(link.source), link.externalId.trim());
    }
  }
}

Iterable<String> _keys(Iterable<String> titles, bool movie) sync* {
  for (final title in titles) {
    final key = normalizeTitle(title);
    if (key.isNotEmpty) yield key;
    if (movie) {
      final stripped = normalizeTitle(stripMovieMarker(title));
      if (stripped.length >= 3) yield 'movie:$stripped';
    }
  }
}

/// One library pass per related list. A conflicting identity or several
/// eligible rows must leave the external preview available.
class RelatedLibrary {
  RelatedLibrary(this._items) {
    for (final item in _items) {
      for (final key in _sources(item)) {
        if (key.$1.isEmpty || key.$2.isEmpty) continue;
        (_byId[key] ??= []).add(item);
      }
    }
  }

  final List<MediaItem> _items;
  final _byId = <(String, String), List<MediaItem>>{};
  late final _byTitle = _indexTitles();

  Map<String, List<MediaItem>> _indexTitles() {
    final index = <String, List<MediaItem>>{};
    for (final item in _items) {
      final titles = {
        item.title,
        ?_readItemRomaji(item),
        ?(item is MediaDetail ? item.originalTitle : null),
        ...item.searchTitles,
      };
      for (final key in _keys(titles, item.type.wire == 'movie').toSet()) {
        (index[key] ??= []).add(item);
      }
    }
    return index;
  }

  MediaItem? match(RelatedEntry rel) {
    final source = _source(rel.externalSource);
    final id = rel.id.trim();
    final year = _year(rel.year, rel.releaseDate);
    bool sameYear(MediaItem item) {
      final localYear = _year(item.releaseYear, item.releaseDate);
      return year == null || localYear == null || year == localYear;
    }

    MediaItem? match;
    for (final item in _byId[(source, id)] ?? const <MediaItem>[]) {
      if (!_compatible(rel, item)) continue;
      if (!sameYear(item) || (match != null && match.id != item.id)) {
        return null;
      }
      match = item;
    }
    if (match != null) return match;

    final titles = {rel.title, ?rel.originalTitle, ?rel.romajiTitle};
    final movie =
        rel.type.toLowerCase() == 'movie' ||
        rel.format?.toUpperCase() == 'MOVIE' ||
        titles.any(hasMovieMarker);
    for (final key in _keys(titles, movie)) {
      for (final item in _byTitle[key] ?? const <MediaItem>[]) {
        if (!_compatible(rel, item) || !sameYear(item)) continue;
        if (source.isNotEmpty &&
            id.isNotEmpty &&
            _sources(item)
                .any((pair) => pair.$1 == source && pair.$2.isNotEmpty)) {
          // A different id from the same provider rules out a title match.
          continue;
        }
        if (match != null && match.id != item.id) return null;
        match = item;
      }
    }
    return match;
  }
}

bool isRelatedMatch(RelatedEntry rel, MediaItem item) =>
    RelatedLibrary([item]).match(rel) != null;

MediaItem? findMatchingLocal(RelatedEntry rel, List<MediaItem>? library) =>
    library == null ? null : RelatedLibrary(library).match(rel);
