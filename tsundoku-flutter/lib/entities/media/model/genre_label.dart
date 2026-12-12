/// Localizes canonical genre slugs and resolves aliases from older databases and offline exports.
library;

import '../../../shared/i18n/generated/legacy_entities.g.dart' as legacy;
import '../../../shared/i18n/index.dart';

/// Normalizes spaces and hyphens to underscores after trimming and lowercasing.
String normalizeGenreSlug(String raw) =>
    raw.trim().toLowerCase().replaceAll(RegExp(r'[\s\-]+'), '_');

/// Formats are filtered from genre lists. For books the format lives in the Book_Format field.
const Set<String> _formatSlugs = <String>{
  'anime',
  'book',
  'comics',
  'graphic_novel',
  'light_novel',
  'manhua',
  'manhwa',
  'manga',
  'webtoon',
};

/// The server ignores these historical type names, but external payloads and older records can still include them.
const _legacyMediaTypes = <String>{...legacy.genreMediaTypes};

/// Resolves legacy aliases and provider tags to taxonomy slugs. Canonical slugs pass through unchanged.
String resolveGenreSlug(String raw) {
  final slug = normalizeGenreSlug(raw);
  return legacy.genreAliases[slug] ?? slug;
}

/// Returns true for media type names and formats rather than genres.
bool isMediaTypeGenre(String genre) {
  final slug = normalizeGenreSlug(genre);
  return slug.isEmpty ||
      _formatSlugs.contains(slug) ||
      _legacyMediaTypes.contains(slug);
}

/// Looks up the canonical genre slug and preserves unsupported values.
String genreLabel(String genre, Translations t, Locale locale) {
  final slug = resolveGenreSlug(genre);
  return t.genres.genres[slug] ?? genre;
}

/// Localizes genres, filters media types and removes duplicate labels.
List<String> formatGenresList(
  Iterable<String> genres,
  Translations t,
  Locale locale,
) {
  final seen = <String>{};
  final out = <String>[];
  for (final genre in genres) {
    final trimmed = genre.trim();
    if (isMediaTypeGenre(trimmed)) continue;
    final label = genreLabel(trimmed, t, locale);
    if (label.isNotEmpty && seen.add(label)) {
      out.add(label);
    }
  }
  return out;
}
