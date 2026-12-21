import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../entities/media/model/genre_label.dart';
import '../../entities/media/model/media_labels.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/index.dart';
import '../../shared/ui/badge.dart';
import '../../shared/ui/tsundoku_image.dart';
import 'search_result_presentation.dart';

class QuickSearchResult extends StatelessWidget {
  const QuickSearchResult({
    super.key,
    required this.item,
    required this.query,
    this.alternateTitle,
    required this.active,
    required this.translations,
    required this.locale,
    required this.onTap,
  });

  // The keyboard controller and the lazy list use the same extent.
  static double height(BuildContext context, {required bool narrow}) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return (narrow ? 144.0 : 90.0) * scale.clamp(1.0, double.infinity);
  }

  static const posterSize = Size(54, 76);

  final MediaItem item;
  final String query;
  final String? alternateTitle;
  final bool active;
  final Translations translations;
  final Locale locale;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = TsundokuTheme.of(context);
    final t = translations;
    final group = item.isGroup ? null : item.franchiseName;
    final rating = item.userRating ?? item.score;
    final needle = query.trim().toLowerCase();
    final romaji = item.romajiTitle;
    final matched =
        alternateTitle ??
        item.matchedAlternativeTitle ??
        (needle.isNotEmpty &&
                !item.title.toLowerCase().contains(needle) &&
                romaji != null &&
                romaji.toLowerCase().contains(needle)
            ? romaji
            : null);
    final byline = matched == null
        ? item.author ?? item.director ?? item.studio
        : t.searchModal.quickSearchMatched(title: matched);
    final muted = TextStyle(fontSize: 12, color: theme.textMuted);
    final statusTone = switch (item.status) {
      MediaStatus.planned => BadgeTone.neutral,
      MediaStatus.inProgress => BadgeTone.accent,
      MediaStatus.completed => BadgeTone.success,
      MediaStatus.onHold => BadgeTone.warning,
      MediaStatus.dropped => BadgeTone.danger,
    };

    final status = TsundokuBadge(
      size: BadgeSize.xs,
      tone: statusTone,
      child: Text(_status(t)),
    );
    final score = rating == null || rating <= 0
        ? null
        : TsundokuBadge(
            size: BadgeSize.xs,
            tone: BadgeTone.warning,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: Workspace.tight,
              children: [
                const Icon(LucideIcons.star, size: Workspace.iconSmall),
                Flexible(child: Text(formatNumber(rating, locale))),
              ],
            ),
          );
    return SearchResultSurface(
      selected: active,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: DefaultTextStyle.merge(
          style: const TextStyle(
            fontFamily: 'Inter',
            fontFeatures: [FontFeature.tabularFigures()],
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final narrow =
                  constraints.maxWidth < 460 ||
                  MediaQuery.textScalerOf(context).scale(14) > 18;
              return Row(
                spacing: Workspace.related,
                children: [
                  _cover(theme),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: Workspace.tight,
                      children: [
                        Row(
                          spacing: Workspace.tight,
                          children: [
                            Expanded(
                              child: Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ),
                            if (item.releaseYear case final year? when year > 0)
                              Text('$year', style: muted),
                          ],
                        ),
                        if (group != null)
                          Text(
                            t.franchiseNavigation.inGroup(title: group),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: muted,
                          ),
                        if (byline != null && byline.isNotEmpty)
                          Text(
                            byline,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: muted,
                          ),
                        _metadataRow(t, muted),
                        if (narrow)
                          Row(
                            spacing: Workspace.tight,
                            children: [
                              Expanded(child: status),
                              if (score != null) Flexible(child: score),
                            ],
                          ),
                      ],
                    ),
                  ),
                  if (!narrow) ...[
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 102),
                      child: status,
                    ),
                    ?score,
                  ],
                  if (!narrow)
                    SizedBox(
                      width: Workspace.iconSmall,
                      child: active
                          ? Icon(
                              LucideIcons.cornerDownLeft,
                              size: Workspace.iconSmall,
                              color: theme.textMuted,
                            )
                          : null,
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _cover(TsundokuTheme theme) => SizedBox.fromSize(
    size: posterSize,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(Workspace.radius),
      child: Stack(
        fit: StackFit.expand,
        children: [
          TsundokuImage(
            src: item.coverUrl,
            blurred: item.isCoverBlurred,
            width: posterSize.width,
            height: posterSize.height,
            errorWidget: ColoredBox(
              color: theme.bgElevated,
              child: Icon(LucideIcons.image, color: theme.textMuted, size: 14),
            ),
          ),
          if (item.isGroup)
            Positioned(
              right: 2,
              bottom: 2,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: theme.bgSurface,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(Workspace.tight),
                  child: Icon(
                    LucideIcons.layers,
                    size: 12,
                    color: theme.textSecondary,
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _metadataRow(Translations t, TextStyle style) {
    final genres = formatGenresList(item.genres ?? const [], t, locale);
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        spacing: Workspace.tight,
        children: [
          Flexible(
            flex: 3,
            child: Text(
              metadata(item, t),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
          if (constraints.maxWidth >= 260)
            for (final genre in genres.take(
              constraints.maxWidth >= 420 ? 2 : 1,
            ))
              Flexible(
                child: TsundokuBadge(
                  size: BadgeSize.xs,
                  filled: false,
                  child: Text(
                    genre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
        ],
      ),
    );
  }

  static String metadata(MediaItem item, Translations t) {
    if (item.isGroup) {
      return t.searchModal.quickSearchParts(count: item.memberCount);
    }

    final units = t.searchModal.countUnits;
    final (current, total, unit) = switch (item.type) {
      MediaType.game => (item.hoursPlayed, null, units.game),
      MediaType.manga => (item.currentChapter, item.totalChapters, units.manga),
      MediaType.book
          when (item.totalPages ?? 0) > 0 || (item.currentPage ?? 0) > 0 =>
        (item.currentPage, item.totalPages, units.book),
      MediaType.book => (item.currentChapter, item.totalChapters, units.manga),
      MediaType.tvshow => (
        item.totalEpisodesWatched,
        item.totalEpisodesCount,
        units.tvshow,
      ),
      MediaType.movie => (item.durationMinutes, null, units.movie),
    };
    final category = item.isAnime == true
        ? t.navigation.anime
        : (t['detail.mangaFormats.${item.mangaFormat}'] as String?) ??
              cardTypeLabel(item, t);
    if ((total ?? 0) > 0) return '$category · ${current ?? 0} / $total $unit';
    return (current ?? 0) > 0 ? '$category · $current $unit' : category;
  }

  String _status(Translations t) {
    if (item.isGroup || item.status != MediaStatus.inProgress) {
      return statusLabel(item.status, t);
    }
    return switch (item.type) {
      MediaType.book || MediaType.manga => t.searchModal.quickSearchReading,
      MediaType.movie || MediaType.tvshow => t.searchModal.quickSearchWatching,
      MediaType.game => t.searchModal.quickSearchPlaying,
    };
  }
}
