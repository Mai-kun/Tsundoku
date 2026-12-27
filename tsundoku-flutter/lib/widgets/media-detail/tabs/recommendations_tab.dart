library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/offline_mode.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/dtos.dart';
import '../../../shared/types/models.dart';
import '../detail_types.dart';
import '../relation_grid.dart';
import '../relation_section.dart';

String recommendationType(MediaDetail media) =>
    media.isAnime == true ? 'anime' : media.type.wire;

// GetExternalRelations can look up TMDB and RAWG titles, but AniList
// recommendations require an existing source identifier.
String? _providerId(MediaDetail media) {
  switch (recommendationType(media)) {
    case 'anime':
    case 'manga':
      final linked = media.linkedSources?.any(
        (s) =>
            s.source.toLowerCase() == 'anilist' &&
            s.externalId.trim().isNotEmpty,
      );
      final primary =
          media.externalSource?.toLowerCase() == 'anilist' &&
          (media.externalId?.trim().isNotEmpty ?? false);
      return primary || linked == true ? 'anilist' : null;
    case 'movie':
    case 'tvshow':
      return 'tmdb';
    case 'game':
      return 'rawg';
    default:
      return null;
  }
}

SourceInfo? availableRecommendationSource(
  MediaDetail media,
  List<SourceInfo> sources,
) {
  final provider = _providerId(media);
  return sources
      .where(
        (s) =>
            s.id.toLowerCase() == provider &&
            s.isEnabled &&
            (!s.requiresApiKey || s.isConfigured),
      )
      .firstOrNull;
}

class RecommendationActions extends ConsumerWidget {
  final MediaDetail media;
  final List<SourceInfo> sources;
  final bool sourcesPending;
  final bool sourcesFailed;
  final VoidCallback onRetrySources;
  final bool requested;
  final bool empty;
  final bool loading;
  final bool failed;
  final ValueChanged<String> onLoad;

  const RecommendationActions({
    super.key,
    required this.media,
    required this.sources,
    required this.sourcesPending,
    required this.sourcesFailed,
    required this.onRetrySources,
    required this.requested,
    required this.empty,
    required this.loading,
    required this.failed,
    required this.onLoad,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final labels = t.recoFlow;
    final source = availableRecommendationSource(media, sources);
    if (ref.watch(offlineModeProvider).isOffline) {
      return RelationActions(message: labels.offline);
    }
    if (sourcesPending) return RelationActions(message: t.common.loading);
    if (sourcesFailed) {
      return RelationActions(
        label: t.common.retry,
        onPressed: onRetrySources,
        message: labels.sourcesFailed,
        error: true,
      );
    }
    if (source == null) return RelationActions(message: labels.unavailable);
    String? message;
    if (!loading) {
      if (failed) {
        message = labels.failed;
      } else if (!requested) {
        message = labels.notLoaded;
      } else if (empty) {
        message = t.detail.noRecommendations;
      }
    }
    return RelationActions(
      label: loading
          ? t.common.loading
          : requested
          ? labels.refresh(source: source.name)
          : labels.load(source: source.name),
      loading: loading,
      onPressed: () => onLoad(source.id),
      error: failed,
      message: message,
    );
  }
}

class RecommendationsTab extends ConsumerWidget {
  final List<RecommendationItem> items;
  final Widget? controls;
  final ValueChanged<RecommendationItem>? onOpen;

  const RecommendationsTab({
    super.key,
    required this.items,
    this.controls,
    this.onOpen,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);

    return RelationSection(
      title: t.detail.tabRecommendations,
      controls:
          controls ??
          (items.isEmpty
              ? RelationActions(message: t.detail.noRecommendations)
              : null),
      results: items.isNotEmpty ? _cards(th) : null,
    );
  }

  Widget _cards(TsundokuTheme th) {
    return RelationGrid(
      children: [
        for (final rec in items)
          RelationCard(
            title: rec.title,
            cover: rec.coverUrl,
            subtitle: rec.source,
            onOpen: onOpen == null ? null : () => onOpen!(rec),
            trailing: rec.rating != null && rec.rating! > 0
                ? Text(
                    '★ ${rec.rating!.toStringAsFixed(1)}',
                    style: TextStyle(
                      color: th.warning,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                : null,
          ),
      ],
    );
  }
}
