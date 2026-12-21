library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/api/offline_mode.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/dtos.dart';
import '../../../shared/types/models.dart';
import '../../../shared/ui/button.dart';
import '../../../shared/ui/tsundoku_image.dart';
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
        spacing: 12,
        runSpacing: 8,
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
      spacing: 12,
      runSpacing: 8,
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
          Padding(padding: const EdgeInsets.only(bottom: 12), child: controls),
        if (items.isNotEmpty)
          _cards(th)
        else if (showEmpty)
          Text(
            t.detail.noRecommendations,
            style: TextStyle(fontSize: 14, color: th.textMuted),
          ),
      ],
    );
  }

  Widget _cards(TsundokuTheme th) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth;
        // grid-cols-2 sm:grid-cols-3 md:grid-cols-4 lg:grid-cols-5.
        final columns = availableWidth >= 1024
            ? 5
            : availableWidth >= 768
            ? 4
            : availableWidth >= 640
            ? 3
            : 2;
        const gap = 12.0; // gap-3
        final cardWidth = (availableWidth - gap * (columns - 1)) / columns;

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final rec in items)
              Semantics(
                button: onOpen != null,
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: onOpen == null ? null : () => onOpen!(rec),
                    child: _RecommendationCard(
                      rec: rec,
                      width: cardWidth,
                      th: th,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _RecommendationCard extends StatefulWidget {
  final RecommendationItem rec;
  final double width;
  final TsundokuTheme th;

  const _RecommendationCard({
    required this.rec,
    required this.width,
    required this.th,
  });

  @override
  State<_RecommendationCard> createState() => _RecommendationCardState();
}

class _RecommendationCardState extends State<_RecommendationCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final rec = widget.rec;
    final th = widget.th;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: SizedBox(
        width: widget.width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8), // rounded-lg
                color: th.bgSurface, // panel-line
                border: Border.all(
                  color: _hovered ? th.accent : Colors.transparent,
                  width: 2, // group-hover:ring-2 group-hover:ring-[var(--color-accent)]
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: AspectRatio(
                aspectRatio: 2 / 3, // aspect-[2/3]
                child: rec.coverUrl != null && rec.coverUrl!.isNotEmpty
                    ? AnimatedScale(
                        duration: const Duration(
                          milliseconds: 300,
                        ), // duration-300
                        curve: Curves.easeOutCubic,
                        scale: _hovered ? 1.05 : 1.0, // group-hover:scale-105
                        child: TsundokuImage(
                          imageUrl: rec.coverUrl,
                          fit: BoxFit.cover,
                          errorWidget: Center(
                            child: Icon(
                              LucideIcons.image,
                              size: 24,
                              color: th.textMuted,
                            ),
                          ),
                        ),
                      )
                    : Center(
                        child: Icon(
                          LucideIcons.image,
                          size: 24,
                          color: th.textMuted,
                        ),
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6), // mt-1.5
              child: Text(
                rec.title,
                maxLines: 1, // line-clamp-1
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12, // text-xs
                  fontWeight: FontWeight.w600, // font-semibold
                  color: _hovered
                      ? th
                            .accentSoft // group-hover:text-[var(--color-accent-soft)]
                      : Colors.white,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 2), // mt-0.5
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      rec.source,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11, // text-[11px]
                        color: th.textMuted, // text-muted
                      ),
                    ),
                  ),
                  if (rec.rating != null && rec.rating! > 0)
                    Text(
                      '★ ${rec.rating!.toStringAsFixed(1)}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700, // font-bold
                        color: Color(0xFFFBBF24), // text-amber-400
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
