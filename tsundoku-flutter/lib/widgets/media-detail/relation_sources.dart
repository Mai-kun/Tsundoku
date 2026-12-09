/// Lists providers that support related titles for each media type.
library;

import '../../shared/api/api.dart';
import '../../shared/types/index.dart' show MediaItem, SourceInfo;
import 'detail_formatters.dart' show isAnime;

const Map<String, List<String>> kRelationSources = {
  'movie': ['tmdb'],
  'tvshow': ['tmdb'],
  'game': ['rawg'],
  'anime': ['anilist', 'shikimori', 'kitsu'],
  // MangaUpdates returns related series with its detail response.
  'manga': ['anilist', 'mangadex', 'kitsu', 'shikimori', 'mangaupdates'],
  // Kitsu serves novels through its manga relationships endpoint. Shikimori uses its separate
  // ranobe catalog.
  'book': ['kitsu', 'shikimori'],
};

class RelationSourceOption {
  final String id;
  final String label;

  const RelationSourceOption({required this.id, required this.label});
}

/// Only return providers enabled by the user.
Future<List<RelationSourceOption>> availableRelationSources(
    TsundokuApi api, MediaItem item) async {
  final typeWire = item.type.wire;
  final bucket =
      (item.isAnime ?? false) || typeWire == 'anime' || isAnime(item)
          ? 'anime'
          : typeWire;
  final allowed = kRelationSources[bucket];
  if (allowed == null || allowed.isEmpty) return [];

  List<SourceInfo> sources;
  try {
    sources = await api.getSources();
  } catch (_) {
    return [];
  }

  return sources
      .where((source) => source.isEnabled)
      .where((source) {
        final haystack = '${source.id} ${source.name}'.toLowerCase();
        return allowed.any((needle) => haystack.contains(needle));
      })
      .map((source) =>
          RelationSourceOption(id: source.id, label: source.name))
      .toList();
}
