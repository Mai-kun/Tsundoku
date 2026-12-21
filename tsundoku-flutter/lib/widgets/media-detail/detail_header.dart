/// Shows the title, provider ratings, and synopsis or alternate titles.
library;

import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../shared/i18n/index.dart';
import '../../entities/media/model/media_labels.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/ui/button.dart';
import 'detail_page_layout.dart';
import 'detail_synopsis_body.dart';
import 'detail_synopsis_tab.dart';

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

class DetailHeader extends ConsumerStatefulWidget {
  final String title;

  /// Romaji / original title; null for types that do not carry one.
  final String? originalTitle;
  final Widget? facts;
  final List<String> alternateTitles;
  final List<RatingBadge> ratings;
  final String? synopsisText;
  final bool synopsisTranslated;
  final String? translatedSynopsis;
  final bool translatingSynopsis;
  final VoidCallback onToggleTranslate;

  const DetailHeader({
    super.key,
    required this.title,
    this.originalTitle,
    this.facts,
    this.alternateTitles = const [],
    required this.ratings,
    required this.synopsisText,
    required this.synopsisTranslated,
    required this.translatedSynopsis,
    required this.translatingSynopsis,
    required this.onToggleTranslate,
  });

  @override
  ConsumerState<DetailHeader> createState() => _DetailHeaderState();
}

class _DetailHeaderState extends ConsumerState<DetailHeader> {
  static const _titleSize = 13.0;
  static const _titleHeight = 1.35;
  static const _titleGap = 8.0;

  bool _showTitles = false;

  String _sourceLabel(String src, Translations t) {
    if (src.contains('anilist')) return 'AniList';
    if (src.contains('shikimori')) return 'Shikimori';
    if (src.contains('mangadex')) return 'MangaDex';
    if (src.contains('myanimelist') ||
        src.contains('jikan') ||
        src.contains('mal')) {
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
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final titles = widget.alternateTitles;
    final shortTitleRows = (titles.length / 2).ceil().clamp(0, 2);
    final titleLineHeight =
        (MediaQuery.textScalerOf(context).scale(_titleSize) * _titleHeight)
            .ceilToDouble();
    final minContentHeight = shortTitleRows == 0
        ? 0.0
        : shortTitleRows * titleLineHeight + (shortTitleRows - 1) * _titleGap;
    final visibleRatings = widget.ratings.where(
      (rating) => !isOfflineRatingSource(rating.source),
    );
    final showTitles = _showTitles && titles.isNotEmpty;

    return Container(
      padding: EdgeInsets.all(th.padding),
      decoration: BoxDecoration(
        color: th.roles.header,
        borderRadius: BorderRadius.circular(Workspace.panelRadius),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!DetailPageLayout.isStacked(context)) ...[
            Semantics(
              header: true,
              child: Text(
                widget.title,
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(color: th.textPrimary),
              ),
            ),
            if (widget.facts case final facts?) ...[
              const SizedBox(height: Workspace.tight),
              facts,
            ],
          ],
          if (titles.isNotEmpty || (widget.originalTitle?.isNotEmpty ?? false))
            Padding(
              padding: const EdgeInsets.only(top: Workspace.tight),
              child: _subtitle(t, th),
            ),
          if (visibleRatings.isNotEmpty) ...[
            const SizedBox(height: Workspace.related),
            Wrap(
              spacing: Workspace.related,
              runSpacing: Workspace.related,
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
          Flexible(
            child: DetailSynopsisBody(
              t: t,
              expandLabel: t.detail.readMore,
              selection: showTitles,
              previewHeight:
                  MediaQuery.textScalerOf(context).scale(14) * 1.625 * 4,
              content: _synopsis(t, th),
              builder: (synopsis, toggle) => DetailSynopsisPanel(
                header: _cardHeader(t, th, showTitles),
                footer: toggle == null
                    ? null
                    : Visibility(
                        visible: !showTitles,
                        maintainSize: true,
                        maintainAnimation: true,
                        maintainState: true,
                        child: toggle,
                      ),
                body: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: minContentHeight),
                  child: AnimatedSize(
                    duration: DetailSynopsisBody.duration,
                    curve: DetailSynopsisBody.curve,
                    alignment: Alignment.topCenter,
                    child: AnimatedSwitcher(
                      duration: DetailSynopsisBody.duration,
                      switchInCurve: DetailSynopsisBody.curve,
                      switchOutCurve: DetailSynopsisBody.curve,
                      layoutBuilder: DetailSynopsisBody.transitionLayout,
                      child: showTitles
                          ? Stack(
                              key: const ValueKey('alternate-titles'),
                              alignment: AlignmentDirectional.topStart,
                              children: [
                                // Keep the preview height for a short titles list.
                                Visibility(
                                  visible: false,
                                  maintainSize: true,
                                  maintainAnimation: true,
                                  maintainState: true,
                                  child: synopsis,
                                ),
                                _titles(titles, th),
                              ],
                            )
                          : synopsis,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _subtitle(Translations t, TsundokuTheme th) {
    final titles = widget.alternateTitles;
    final style = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w500,
      color: th.textMuted,
    );
    if (titles.isEmpty) return Text(widget.originalTitle!, style: style);

    return Row(
      spacing: 8,
      children: [
        Flexible(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (index, title) in titles.take(2).indexed) ...[
                if (index > 0) Text(' · ', style: style),
                Flexible(
                  child: Tooltip(
                    message: title,
                    excludeFromSemantics: true,
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        if (titles.length > 2)
          TextButton(
            style: DetailSynopsisTabs.buttonStyle(
              th,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              fontSize: 12,
            ),
            onPressed: () => setState(() => _showTitles = true),
            child: Text(t.detail.altTitlesMore(count: titles.length - 2)),
          ),
      ],
    );
  }

  Widget _cardHeader(Translations t, TsundokuTheme th, bool showTitles) {
    final titles = widget.alternateTitles;
    final label = titles.isEmpty
        ? Text(
            t.detail.synopsisTitle,
            style: Theme.of(context).textTheme.titleSmall,
          )
        : DetailSynopsisTabs(
            selectedIndex: showTitles ? 1 : 0,
            onSelect: (index) => setState(() => _showTitles = index == 1),
            tabs: [
              (
                key: const ValueKey('synopsis-text-tab'),
                label: t.detail.synopsisTitle,
              ),
              (
                key: const ValueKey('synopsis-titles-tab'),
                label: t.detail.altTitlesTab(count: titles.length),
              ),
            ],
          );
    if (widget.synopsisText?.isNotEmpty != true) return label;

    final translateLabel = widget.translatingSynopsis
        ? t.detail.translating
        : widget.synopsisTranslated
        ? t.detail.showOriginal
        : t.detail.translate;
    final translateIcon = widget.translatingSynopsis
        ? SizedBox.square(
            dimension: 15,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: th.textMuted,
            ),
          )
        : const Icon(LucideIcons.languages, size: 15);
    // A fixed header height lets the hero measure its intrinsic height while
    // the row adapts to the width left by the adjacent characteristics card.
    final underlineSpacing = titles.isEmpty
        ? 0.0
        : DetailSynopsisTabs.underlineSpacing;
    final actionPadding = EdgeInsets.only(bottom: underlineSpacing);
    final headerHeight =
        math.max(
          ButtonGeometry.sm.height,
          MediaQuery.textScalerOf(context).scale(14) + 18,
        ) +
        underlineSpacing;
    return SizedBox(
      height: headerHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 400;
          final translate = TextButton(
            style: DetailSynopsisTabs.buttonStyle(
              th,
              foregroundColor: th.accentSoft,
              padding: compact
                  ? EdgeInsets.zero
                  : const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: Size.square(ButtonGeometry.sm.height),
              fontSize: 13,
            ),
            onPressed: widget.translatingSynopsis
                ? null
                : widget.onToggleTranslate,
            child: compact
                ? translateIcon
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [translateIcon, Text(translateLabel)],
                  ),
          );
          return Row(
            spacing: 8,
            children: [
              Expanded(child: label),
              Padding(
                padding: actionPadding,
                child: Visibility(
                  visible: !showTitles,
                  maintainSize: true,
                  maintainAnimation: true,
                  maintainState: true,
                  child: compact
                      ? Tooltip(message: translateLabel, child: translate)
                      : translate,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _synopsis(Translations t, TsundokuTheme th) {
    final original = widget.synopsisText;
    if (original == null || original.isEmpty) {
      return Text(
        t.detail.noSynopsis,
        style: TextStyle(fontSize: 14, color: th.textMuted),
      );
    }
    final text = widget.synopsisTranslated
        ? widget.translatedSynopsis ?? original
        : original;
    return Text(
      text,
      style: TextStyle(fontSize: 14, height: 1.625, color: th.textSecondary),
    );
  }

  Widget _titles(List<String> titles, TsundokuTheme th) {
    final style = TextStyle(
      fontSize: _titleSize,
      height: _titleHeight,
      color: th.textSecondary,
    );
    return Column(
      spacing: _titleGap,
      children: [
        for (var index = 0; index < titles.length; index += 2)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Expanded(child: Text(titles[index], style: style)),
              Expanded(
                child: index + 1 < titles.length
                    ? Text(titles[index + 1], style: style)
                    : const SizedBox.shrink(),
              ),
            ],
          ),
      ],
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
    final th = TsundokuTheme.of(context);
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
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsets.symmetric(horizontal: 12), // px-3
          decoration: BoxDecoration(
            color: th.bgHover,
            borderRadius: BorderRadius.circular(8), // rounded-lg
            border: Border.all(color: widget.colors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            children: [
              AnimatedOpacity(
                duration: TsundokuTheme.of(context).motion(Workspace.settle),
                curve: Curves.easeOutCubic,
                opacity: _hovered && hasVotes ? 0 : 1,
                child: AnimatedSlide(
                  duration: TsundokuTheme.of(context).motion(Workspace.settle),
                  curve: Curves.easeOutCubic,
                  offset: _hovered && hasVotes
                      ? const Offset(0, -1 / 6) // -translate-y-1.5 @ h-9
                      : Offset.zero,
                  child: SizedBox(
                    height: math.max(
                      36,
                      MediaQuery.textScalerOf(context).scale(14) * 1.5 + 8,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (src.contains('anilist')) ...[
                          _AniListMark(color: widget.colors.text),
                          const SizedBox(width: Workspace.tight),
                        ],
                        if (!known) ...[
                          Icon(
                            LucideIcons.star,
                            size: 13,
                            color: th.textPrimary,
                          ),
                          const SizedBox(width: Workspace.tight),
                        ],
                        Text(
                          label.toUpperCase(),
                          style: TextStyle(
                            fontSize: 11, // text-[11px]
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.66, // tracking-wider
                            color: th.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 8), // gap-2
                        Text(
                          scoreText,
                          style: TextStyle(
                            fontSize: 14, // text-sm
                            fontWeight: hasScore
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: hasScore ? th.textPrimary : th.textMuted,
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
                    duration: TsundokuTheme.of(context)
                        .motion(Workspace.settle),
                    curve: Curves.easeOutCubic,
                    opacity: _hovered ? 1 : 0,
                    child: AnimatedSlide(
                      duration: TsundokuTheme.of(context)
                          .motion(Workspace.settle),
                      curve: Curves.easeOutCubic,
                      offset: _hovered ? Offset.zero : const Offset(0, 1),
                      child: SizedBox(
                        height: math.max(
                          36,
                          MediaQuery.textScalerOf(context).scale(14) * 1.5 + 8,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.max,
                          children: [
                            Icon(
                              LucideIcons.users,
                              size: 11,
                              color: th.textPrimary,
                            ),
                            const SizedBox(width: 4), // gap-1
                            Text(
                              formatVotes(rating.votes ?? 0),
                              style: TextStyle(
                                fontSize: 11, // text-[11px]
                                fontWeight: FontWeight.w600, // font-semibold
                                color: th.textPrimary,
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
    return CustomPaint(
      size: const Size.square(14),
      painter: _AniListPainter(color),
    );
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
