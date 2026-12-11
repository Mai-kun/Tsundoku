import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../entities/media/model/genre_label.dart';
import '../../entities/media/model/media_labels.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/index.dart';
import '../../shared/ui/badge.dart';
import '../../shared/ui/tsundoku_image.dart';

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

  static const height = 90.0;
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

    return Semantics(
      selected: active,
      button: true,
      child: Material(
        color: active
            ? theme.accent.withValues(alpha: .13)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          canRequestFocus: false,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: DefaultTextStyle.merge(
              style: const TextStyle(
                fontFamily: 'Inter',
                fontFeatures: [FontFeature.tabularFigures()],
              ),
              child: Row(
                spacing: 10,
                children: [
                  _cover(theme),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 3,
                      children: [
                        Row(
                          spacing: 5,
                          children: [
                            Flexible(
                              flex: 3,
                              child: Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: theme.textPrimary,
                                ),
                              ),
                            ),
                            if (item.releaseYear case final year? when year > 0)
                              Text('$year', style: muted),
                            if (group != null)
                              Flexible(
                                flex: 2,
                                child: TsundokuBadge(
                                  size: BadgeSize.xs,
                                  filled: false,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                  ),
                                  child: Text(
                                    t.franchiseNavigation.inGroup(title: group),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        if (byline != null && byline.isNotEmpty)
                          Text(
                            byline,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: muted,
                          ),
                        _metadataRow(t, muted),
                      ],
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 102),
                    child: TsundokuBadge(
                      size: BadgeSize.xs,
                      tone: statusTone,
                      child: Text(_status(t)),
                    ),
                  ),
                  if (rating != null && rating > 0)
                    TsundokuBadge(
                      tone: BadgeTone.warning,
                      size: BadgeSize.xs,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 3,
                        children: [
                          const Icon(LucideIcons.star, size: 11),
                          Text(formatNumber(rating, locale)),
                        ],
                      ),
                    ),
                  SizedBox(
                    width: 14,
                    child: active
                        ? Icon(
                            LucideIcons.cornerDownLeft,
                            size: 14,
                            color: theme.textMuted,
                          )
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cover(TsundokuTheme theme) => SizedBox.fromSize(
    size: posterSize,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(5),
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
                  padding: const EdgeInsets.all(3),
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
        spacing: 6,
        children: [
          Flexible(
            flex: 3,
            child: Text(
              _metadata(t),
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

  String _metadata(Translations t) {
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
