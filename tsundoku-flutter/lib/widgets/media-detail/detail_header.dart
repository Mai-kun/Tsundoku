/// Shows the title, original title, provider ratings, and expandable synopsis.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/i18n/index.dart';
import '../../entities/media/model/media_labels.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/ui/button.dart';
import '../../shared/ui/panel.dart';

bool isOfflineRatingSource(String source) {
  final label = source.toLowerCase();
  return locales.any(
    (locale) => label.contains(
      translationsFor(locale).serverConnect.offline.toLowerCase(),
    ),
  );
}

String formatVotes(num votes) {
  if (votes >= 1000) return '${(votes / 1000).toStringAsFixed(1)}k';
  return '${votes.round()}';
}

class RatingBadge {
  final String source;
  final double? score;
  final int? votes;

  const RatingBadge({required this.source, required this.score, this.votes});
}

class DetailHeader extends ConsumerWidget {
  final String title;

  /// Romaji / original title; null for types that do not carry one.
  final String? originalTitle;
  final List<RatingBadge> ratings;
  final String? synopsisText;
  final bool synopsisExpanded;
  final bool synopsisExpandable;
  final bool synopsisTranslated;
  final String? translatedSynopsis;
  final bool translatingSynopsis;
  final VoidCallback onToggleTranslate;
  final VoidCallback onToggleExpand;

  const DetailHeader({
    super.key,
    required this.title,
    required this.originalTitle,
    required this.ratings,
    required this.synopsisText,
    required this.synopsisExpanded,
    required this.synopsisExpandable,
    required this.synopsisTranslated,
    required this.translatedSynopsis,
    required this.translatingSynopsis,
    required this.onToggleTranslate,
    required this.onToggleExpand,
  });

  String _sourceLabel(String src, Translations t) {
    if (src.contains('anilist')) return 'AniList';
    if (src.contains('shikimori')) return 'Shikimori';
    if (src.contains('mangadex')) return 'MangaDex';
    if (src.contains('myanimelist') || src.contains('jikan') || src.contains('mal')) {
      return 'MAL';
    }
    if (src.contains('tmdb')) return 'TMDB';
    if (src.contains('rawg')) return 'RAWG';
    if (src.contains('steam')) return 'Steam';
    if (src.contains('igdb')) return 'IGDB';
    if (src.contains('kitsu')) return 'Kitsu';
    if (src.contains('simkl')) return 'Simkl';
    if (src.contains('kinopoisk')) return t.detail.linkedSourcesKinopoisk;
    if (src.contains('imdb')) return 'IMDb';
    if (src.contains('thetvdb') || src.contains('tvdb')) return 'TVDB';
    if (src.contains('mangaupdate')) return 'MangaUpdates';
    if (src.contains('openlibrary')) return 'OpenLibrary';
    return '';
  }

  SourceBadgeColors _sourceColors(String src) => sourceBadgeClasses(src);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);

    final visibleRatings = ratings
        .where((r) => !isOfflineRatingSource(r.source))
        .toList();

    final hasSynopsis = synopsisText != null && synopsisText!.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // header > h1.mt-1: title + originalTitle.
        Padding(
          padding: const EdgeInsets.only(top: 4), // mt-1
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 30, // text-3xl
              fontWeight: FontWeight.w800, // font-extrabold
              letterSpacing: -0.75, // tracking-tight
              color: Colors.white,
              height: 1.2,
            ),
          ),
        ),
        if (originalTitle != null && originalTitle!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6), // mt-1.5
            child: Text(
              originalTitle!,
              style: TextStyle(
                fontSize: 14, // text-sm
                fontWeight: FontWeight.w500, // font-medium
                color: th.textMuted, // text-muted
              ),
            ),
          ),
        if (visibleRatings.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final rating in visibleRatings)
                _RatingBadgeWidget(
                  rating: rating,
                  sourceLabel: _sourceLabel(rating.source.toLowerCase(), t),
                  colors: _sourceColors(rating.source.toLowerCase()),
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        TsundokuPanel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      t.detail.synopsisTitle.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 12, // text-xs
                        fontWeight: FontWeight.w700, // font-bold
                        letterSpacing: 0.6, // tracking-wider
                        color: Color(0xFFCBD5E1), // text-slate-300
                      ),
                    ),
                  ),
                  if (hasSynopsis)
                    TsundokuButton(
                      variant: ButtonVariant.ghost,
                      size: ButtonSize.sm,
                      loading: translatingSynopsis,
                      disabled: translatingSynopsis,
                      onPressed: onToggleTranslate,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.languages,
                              size: 15, color: th.accentSoft),
                          const SizedBox(width: 6),
                          Text(
                            translatingSynopsis
                                ? t.detail.translating
                                : synopsisTranslated
                                    ? t.detail.showOriginal
                                    : t.detail.translate,
                            style: TextStyle(
                              fontSize: 13,
                              color: th.accentSoft,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8), // space-y-2
              if (hasSynopsis) ...[
                _SynopsisText(
                  text: synopsisTranslated && translatedSynopsis != null
                      ? translatedSynopsis!
                      : synopsisText!,
                  expanded: synopsisExpanded,
                  expandable: synopsisExpandable,
                  th: th,
                ),
                const SizedBox(height: 8), // space-y-2
                if (synopsisExpandable)
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: onToggleExpand,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4), // pt-1
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              synopsisExpanded
                                  ? t.detail.collapse
                                  : t.detail.readMore,
                              style: TextStyle(
                                  color: th.accentSoft, fontSize: 12),
                            ),
                            AnimatedRotation(
                              turns: synopsisExpanded ? 0.5 : 0.0,
                              duration: const Duration(milliseconds: 180),
                              curve: Curves.easeOutCubic,
                              child: Icon(LucideIcons.chevronDown,
                                  size: 14, color: th.accentSoft),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ] else
                Text(
                  t.detail.noSynopsis,
                  style: TextStyle(
                    fontSize: 14, // text-sm
                    color: th.textMuted, // text-muted
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SynopsisText extends StatelessWidget {
  final String text;
  final bool expanded;
  final bool expandable;
  final TsundokuTheme th;

  const _SynopsisText({
    required this.text,
    required this.expanded,
    required this.expandable,
    required this.th,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 200), // transition-[height] 200ms
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: Text(
        text,
        maxLines: expandable && !expanded ? 4 : null, // COLLAPSED_LINES = 4
        overflow: expandable && !expanded
            ? TextOverflow.ellipsis
            : TextOverflow.visible,
        style: TextStyle(
          fontSize: 14, // text-sm
          height: 1.625, // leading-relaxed
          color: th.textSecondary, // text-[var(--color-ink-dim)]
        ),
      ),
    );
  }
}

class _RatingBadgeWidget extends StatefulWidget {
  final RatingBadge rating;
  final String sourceLabel;
  final SourceBadgeColors colors;

  const _RatingBadgeWidget({
    required this.rating,
    required this.sourceLabel,
    required this.colors,
  });

  @override
  State<_RatingBadgeWidget> createState() => _RatingBadgeWidgetState();
}

class _RatingBadgeWidgetState extends State<_RatingBadgeWidget> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final rating = widget.rating;
    final hasVotes = (rating.votes ?? 0) > 0;
    final hasScore = rating.score != null && rating.score! > 0;
    final known = widget.sourceLabel.isNotEmpty;
    final label = known ? widget.sourceLabel : rating.source;
    final src = rating.source.toLowerCase();
    final scoreText = hasScore ? rating.score!.toStringAsFixed(1) : '—';

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Semantics(
        label:
            '${rating.source}: $scoreText${hasVotes ? ' (${rating.votes})' : ''}',
        child: Container(
          height: 36, // h-9
          padding: const EdgeInsets.symmetric(horizontal: 12), // px-3
          decoration: BoxDecoration(
            color: widget.colors.background,
            borderRadius: BorderRadius.circular(8), // rounded-lg
            border: Border.all(color: widget.colors.border),
            boxShadow: const [
              // shadow-sm: 0 1px 2px 0 rgb(0 0 0 / 0.05)
              BoxShadow(
                color: Color(0x0D000000),
                offset: Offset(0, 1),
                blurRadius: 2,
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                opacity: _hovered && hasVotes ? 0 : 1,
                child: AnimatedSlide(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  offset: _hovered && hasVotes
                      ? const Offset(0, -1 / 6) // -translate-y-1.5 @ h-9
                      : Offset.zero,
                  child: SizedBox(
                    height: 36,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (src.contains('anilist')) ...[
                          _AniListMark(color: widget.colors.text),
                          const SizedBox(width: 6), // gap-1.5
                        ],
                        if (!known) ...[
                          Icon(LucideIcons.star,
                              size: 13, color: widget.colors.text),
                          const SizedBox(width: 6), // gap-1.5
                        ],
                        Text(
                          label.toUpperCase(),
                          style: TextStyle(
                            fontSize: 11, // text-[11px]
                            fontWeight: FontWeight.w900, // font-black
                            letterSpacing: 0.66, // tracking-wider
                            color: widget.colors.text,
                          ),
                        ),
                        const SizedBox(width: 8), // gap-2
                        Text(
                          scoreText,
                          style: TextStyle(
                            fontSize: 14, // text-sm
                            fontWeight: hasScore
                                ? FontWeight.w800 // font-extrabold
                                : FontWeight.w500, // font-medium
                            color: hasScore
                                ? Colors.white
                                : Colors.white
                                    .withAlpha(102), // text-white/40
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (hasVotes)
                Positioned.fill(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    opacity: _hovered ? 1 : 0,
                    child: AnimatedSlide(
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeOutCubic,
                      offset: _hovered ? Offset.zero : const Offset(0, 1),
                      child: SizedBox(
                        height: 36,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.max,
                          children: [
                            Icon(LucideIcons.users,
                                size: 11, color: Colors.white),
                            const SizedBox(width: 4), // gap-1
                            Text(
                              formatVotes(rating.votes ?? 0),
                              style: const TextStyle(
                                fontSize: 11, // text-[11px]
                                fontWeight: FontWeight.w600, // font-semibold
                                color: Colors.white,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AniListMark extends StatelessWidget {
  final Color color;

  const _AniListMark({required this.color});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(size: const Size.square(14), painter: _AniListPainter(color));
  }
}

class _AniListPainter extends CustomPainter {
  final Color color;

  _AniListPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24;
    final path = Path()
      // M24 17.561v4.425H13.678v-4.425z
      ..moveTo(24, 17.561)
      ..lineTo(24, 21.986)
      ..lineTo(13.678, 21.986)
      ..lineTo(13.678, 17.561)
      ..close()
      // M12.924 2.014l7.157 15.547H14.88l-1.393-3.088H8.847l-1.385 3.088H2.179
      // L9.345 2.014h3.579z
      ..moveTo(12.924, 2.014)
      ..lineTo(20.081, 17.561)
      ..lineTo(14.88, 17.561)
      ..lineTo(13.487, 14.473)
      ..lineTo(8.847, 14.473)
      ..lineTo(7.462, 17.561)
      ..lineTo(2.179, 17.561)
      ..lineTo(9.345, 2.014)
      ..lineTo(12.924, 2.014)
      ..close()
      ..moveTo(12.027, 10.372)
      ..lineTo(10.37, 6.452)
      ..lineTo(8.72, 10.372)
      ..lineTo(12.027, 10.372)
      ..close();
    canvas.save();
    canvas.scale(scale);
    canvas.drawPath(path, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_AniListPainter oldDelegate) => oldDelegate.color != color;
}
