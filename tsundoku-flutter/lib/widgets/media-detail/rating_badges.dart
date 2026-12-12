/// Builds provider badges for library cards and previews. A score of zero means the provider
/// responded without a rating.
library;

import '../../shared/types/index.dart' show SourceInfo;
import 'detail_types.dart';

/// Expected providers by category when the configured list is unavailable.
const Map<String, List<String>> kCategoryExpectedSources = {
  'anime': ['AniList'],
  'manga': ['AniList', 'MangaDex', 'MangaUpdates'],
  'movie': ['TMDB'],
  'tvshow': ['TMDB'],
  'game': ['RAWG', 'Steam'],
  'book': ['OpenLibrary'],
};

class RawRating {
  final String source;
  final double? rating;
  final int? votes;
  final bool queried;

  const RawRating({
    required this.source,
    required this.rating,
    this.votes,
    this.queried = false,
  });
}

class FallbackRating {
  final String source;
  final double score;
  final int? votes;

  const FallbackRating({required this.source, required this.score, this.votes});
}

class RatingBadgeInput {
  /// Ratings in the provider response order.
  final List<RawRating> ratings;

  /// Single-score fallback used when the ratings list is empty.
  final FallbackRating? fallback;

  /// Media category used to determine expected providers.
  final String category;
  final List<SourceInfo> availableSources;

  /// Used when the configured provider list is empty.
  final List<String>? fallbackSources;

  /// Whether to add placeholders for providers that did not respond.
  final bool includeMissing;

  /// When supplied, restrict ratings to providers linked to the title.
  final List<String>? linkedSources;

  const RatingBadgeInput({
    required this.ratings,
    this.fallback,
    required this.category,
    required this.availableSources,
    this.fallbackSources,
    this.includeMissing = true,
    this.linkedSources,
  });
}

bool matchesSource(String s1, String s2) {
  final a = s1.trim().toLowerCase();
  final b = s2.trim().toLowerCase();
  if (a == b) return true;
  return a.contains(b) || b.contains(a);
}

/// Deduplicates ratings, applies the fallback, then fills missing badges for expected
/// providers.
List<RatingBadge> buildRatingBadges(RatingBadgeInput input) {
  final results = <RatingBadge>[];
  final seen = <String>{};
  final disabledSources = <String>{
    for (final s in input.availableSources.where((s) => !s.isEnabled)) ...[
      s.name.toLowerCase(),
      s.id.toLowerCase(),
    ],
  };

  for (final r in input.ratings) {
    final src = r.source.trim();
    if (src.isEmpty || disabledSources.contains(src.toLowerCase())) continue;
    // Show ratings for individual SocialLib sites rather than the umbrella service.
    if (src.toLowerCase().contains('sociallib')) continue;
    final key = src.toLowerCase();
    if (seen.contains(key)) continue;
    seen.add(key);
    results.add(
      RatingBadge(
        source: src,
        score: r.rating != null && r.rating! > 0 ? r.rating : null,
        votes: r.votes,
        queried: r.queried,
      ),
    );
  }

  if (results.isEmpty &&
      input.fallback != null &&
      !disabledSources.contains(input.fallback!.source.toLowerCase())) {
    // A single-score fallback must also identify a concrete SocialLib site.
    if (input.fallback!.source.toLowerCase().contains('sociallib')) {
      return results;
    }
    seen.add(input.fallback!.source.toLowerCase());
    results.add(
      RatingBadge(
        source: input.fallback!.source,
        score: input.fallback!.score,
        votes: input.fallback!.votes,
      ),
    );
  }

  if (input.linkedSources != null) {
    bool isLinked(String src) =>
        input.linkedSources!.any((ls) => matchesSource(ls, src));
    final linkedResults = results.where((r) => isLinked(r.source)).toList();
    final seenLinked = <String>{
      for (final r in linkedResults) r.source.toLowerCase(),
    };

    for (final ls in input.linkedSources!) {
      final lsClean = ls.trim();
      if (lsClean.isEmpty) continue;
      final lsNorm = lsClean.toLowerCase();
      if (disabledSources.contains(lsNorm) || lsNorm.contains('sociallib')) {
        continue;
      }

      final found = seenLinked.any(
        (s) => s.contains(lsNorm) || lsNorm.contains(s),
      );
      if (!found) {
        seenLinked.add(lsNorm);
        final resolvedName =
            input.availableSources
                .where(
                  (s) =>
                      matchesSource(s.id, lsClean) ||
                      matchesSource(s.name, lsClean),
                )
                .map((s) => s.name)
                .firstOrNull ??
            lsClean;
        linkedResults.add(RatingBadge(source: resolvedName, score: null));
      }
    }

    return linkedResults;
  }

  if (!input.includeMissing) return results;

  final expected = input.availableSources.isNotEmpty
      ? input.availableSources
            .where((s) => s.isEnabled && s.mediaTypes.contains(input.category))
            .map((s) => s.name)
            .toList()
      : (input.fallbackSources ??
            kCategoryExpectedSources[input.category] ??
            const <String>[]);

  for (final exp in expected) {
    final expNorm = exp.toLowerCase();
    // Do not show a placeholder for the SocialLib umbrella service.
    if (expNorm.contains('sociallib')) continue;
    // Match provider aliases by containment in either direction.
    final found = seen.any((s) => s.contains(expNorm) || expNorm.contains(s));
    if (!found) {
      seen.add(expNorm);
      results.add(RatingBadge(source: exp, score: null));
    }
  }

  return results;
}
