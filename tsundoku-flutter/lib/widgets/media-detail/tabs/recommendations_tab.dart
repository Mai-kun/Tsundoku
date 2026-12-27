library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/offline_mode.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/dtos.dart';
import '../../../shared/types/models.dart';
import '../../../shared/ui/button.dart';
import '../relation_grid.dart';
import '../detail_types.dart';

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
    required this.loading,
    required this.failed,
    required this.onLoad,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final labels = t.recoFlow;
    final source = availableRecommendationSource(media, sources);
    final muted = TextStyle(color: TsundokuTheme.of(context).textMuted);
    if (ref.watch(offlineModeProvider).isOffline) {
      return Text(labels.offline, style: muted);
    }
    if (sourcesPending) return Text(t.common.loading, style: muted);
    if (sourcesFailed) {
      return Wrap(
        spacing: Workspace.related,
        runSpacing: Workspace.related,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(labels.sourcesFailed, style: muted),
          TsundokuButton(
            size: ButtonSize.sm,
            onPressed: onRetrySources,
            child: Text(t.common.retry),
          ),
        ],
      );
    }
    if (source == null) return Text(labels.unavailable, style: muted);
    return Wrap(
      spacing: Workspace.related,
      runSpacing: Workspace.related,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        TsundokuButton(
          size: ButtonSize.sm,
          loading: loading,
          onPressed: () => onLoad(source.id),
          child: Text(
            requested
                ? labels.refresh(source: source.name)
                : labels.load(source: source.name),
          ),
        ),
        if (failed)
          Semantics(liveRegion: true, child: Text(labels.failed, style: muted))
        else if (!loading && !requested)
          Text(labels.notLoaded, style: muted),
      ],
    );
  }
}

class RecommendationsTab extends ConsumerWidget {
  final List<RecommendationItem> items;
  final Widget? controls;
  final bool showEmpty;
  final ValueChanged<RecommendationItem>? onOpen;

  const RecommendationsTab({
    super.key,
    required this.items,
    this.controls,
    this.showEmpty = true,
    this.onOpen,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (controls != null)
          Padding(
            padding: const EdgeInsets.only(bottom: Workspace.field),
            child: controls,
          ),
        if (items.isNotEmpty)
          _cards(th)
        else if (showEmpty)
          Text(
            t.detail.noRecommendations,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: th.textMuted),
          ),
      ],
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
