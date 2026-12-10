/// Shows the title, provider ratings, and synopsis or alternate titles.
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

class DetailHeader extends ConsumerStatefulWidget {
  final String title;

  /// Romaji / original title; null for types that do not carry one.
  final String? originalTitle;
  final List<String> alternateTitles;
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
    this.originalTitle,
    this.alternateTitles = const [],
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

  @override
  ConsumerState<DetailHeader> createState() => _DetailHeaderState();
}

class _DetailHeaderState extends ConsumerState<DetailHeader> {
  static const _numberStyle = TextStyle(
    fontFamily: 'Inter',
    fontFeatures: [FontFeature.tabularFigures()],
  );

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

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            widget.title,
            style: const TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.75,
              color: Colors.white,
              height: 1.2,
            ),
          ),
        ),
        if (titles.isNotEmpty || (widget.originalTitle?.isNotEmpty ?? false))
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: _subtitle(t, th),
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
        Flexible(
          child: TsundokuPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                _cardHeader(t, th, showTitles),
                ConstrainedBox(
                  constraints: BoxConstraints(minHeight: minContentHeight),
                  child: showTitles
                      ? Stack(
                          alignment: AlignmentDirectional.topStart,
                          children: [
                            // A short titles list keeps the collapsed synopsis height.
                            Visibility(
                              visible: false,
                              maintainSize: true,
                              maintainAnimation: true,
                              maintainState: true,
                              child: _synopsis(t, th, expanded: false),
                            ),
                            _titles(titles, th),
                          ],
                        )
                      : _synopsis(t, th, expanded: widget.synopsisExpanded),
                ),
              ],
            ),
          ),
        ),
      ],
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
            style: _headerButtonStyle(
              th,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            ),
            onPressed: () => setState(() => _showTitles = true),
            child: Text(t.detail.altTitlesMore(count: titles.length - 2)),
          ),
      ],
    );
  }

  Widget _cardHeader(Translations t, TsundokuTheme th, bool showTitles) {
    final titles = widget.alternateTitles;
    return Row(
      spacing: 8,
      children: [
        Expanded(
          child: titles.isEmpty
              ? Text(
                  t.detail.synopsisTitle.toUpperCase(),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: th.textSecondary,
                  ),
                )
              : Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    _tab(t.detail.synopsisTitle, th, titles: false),
                    _tab(
                      t.detail.altTitlesTab(count: titles.length),
                      th,
                      titles: true,
                    ),
                  ],
                ),
        ),
        if (widget.synopsisText?.isNotEmpty ?? false)
          Visibility(
            visible: !showTitles,
            maintainSize: true,
            maintainAnimation: true,
            maintainState: true,
            child: TsundokuButton(
              variant: ButtonVariant.ghost,
              size: ButtonSize.sm,
              loading: widget.translatingSynopsis,
              disabled: widget.translatingSynopsis,
              onPressed: widget.onToggleTranslate,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  Icon(LucideIcons.languages, size: 15, color: th.accentSoft),
                  Text(
                    widget.translatingSynopsis
                        ? t.detail.translating
                        : widget.synopsisTranslated
                        ? t.detail.showOriginal
                        : t.detail.translate,
                    style: TextStyle(fontSize: 13, color: th.accentSoft),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _tab(String label, TsundokuTheme th, {required bool titles}) {
    final selected = _showTitles == titles;
    return Semantics(
      selected: selected,
      child: TextButton(
        style: _headerButtonStyle(th, selected: selected),
        onPressed: () => setState(() => _showTitles = titles),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? th.accentSoft : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        ),
      ),
    );
  }

  ButtonStyle _headerButtonStyle(
    TsundokuTheme th, {
    bool selected = false,
    EdgeInsetsGeometry padding = EdgeInsets.zero,
  }) => TextButton.styleFrom(
    foregroundColor: selected ? th.textPrimary : th.textMuted,
    backgroundColor: Colors.transparent,
    overlayColor: th.textMuted,
    splashFactory: NoSplash.splashFactory,
    padding: padding,
    minimumSize: Size.zero,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    textStyle: _numberStyle.copyWith(
      fontSize: 12,
      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
    ),
  );

  Widget _synopsis(Translations t, TsundokuTheme th, {required bool expanded}) {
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
    final collapsed = widget.synopsisExpandable && !expanded;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Text(
          text,
          maxLines: collapsed ? 4 : null,
          overflow: collapsed ? TextOverflow.ellipsis : TextOverflow.visible,
          style: TextStyle(
            fontSize: 14,
            height: 1.625,
            color: th.textSecondary,
          ),
        ),
        if (widget.synopsisExpandable)
          IntrinsicWidth(
            child: TsundokuButton(
              variant: ButtonVariant.ghost,
              size: ButtonSize.xs,
              onPressed: widget.onToggleExpand,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  Text(
                    expanded ? t.detail.collapse : t.detail.readMore,
                    style: TextStyle(color: th.accentSoft),
                  ),
                  AnimatedRotation(
                    turns: expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    child: Icon(
                      LucideIcons.chevronDown,
                      size: 14,
                      color: th.accentSoft,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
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
                          Icon(
                            LucideIcons.star,
                            size: 13,
                            color: widget.colors.text,
                          ),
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
                                ? FontWeight
                                      .w800 // font-extrabold
                                : FontWeight.w500, // font-medium
                            color: hasScore
                                ? Colors.white
                                : Colors.white.withAlpha(102), // text-white/40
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
                            Icon(
                              LucideIcons.users,
                              size: 11,
                              color: Colors.white,
                            ),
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
