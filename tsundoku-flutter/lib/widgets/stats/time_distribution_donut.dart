library;

import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/widgets/stats/chart_colors.dart';

import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/widgets/stats/stats_hero_banner.dart';

class TimeDistributionDonut extends ConsumerWidget {
  final AdvancedStats stats;
  final bool? isSmLayout;

  const TimeDistributionDonut({
    super.key,
    required this.stats,
    this.isSmLayout,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final locale = ref.watch(i18nProvider);
    final theme = TsundokuTheme.of(context);

    String chapters(int count) =>
        t.stats.chaptersFormattedValue(count: formatStatsNumber(count, locale));

    // Older servers only expose the combined total used by the reading award.
    final bookChapters = stats.bookChaptersRead ?? 0;
    final mangaChapters =
        stats.mangaChaptersRead ??
        (stats.bookChaptersRead == null && stats.totalChaptersRead == 0
            ? 0
            : null);
    final categories = [
      (
        id: 'game',
        label: t.stats.games,
        hours: stats.gameHours,
        color: mediaSeries(theme, 'game'),
        extraText: null,
      ),
      (
        id: 'series',
        label: t.stats.series,
        hours: stats.seriesHours,
        color: mediaSeries(theme, 'series'),
        extraText: t.stats.episodesFormattedValue(
          count: formatStatsNumber(
            stats.seriesEpisodesWatched ?? stats.totalEpisodesWatched,
            locale,
          ),
        ),
      ),
      (
        id: 'movie',
        label: t.stats.movies,
        hours: stats.movieHours,
        color: mediaSeries(theme, 'movie'),
        extraText: null,
      ),
      (
        id: 'anime',
        label: t.stats.anime,
        hours: stats.animeHours,
        color: mediaSeries(theme, 'anime'),
        extraText: t.stats.episodesFormattedValue(
          count: formatStatsNumber(
            stats.animeEpisodesWatched ?? stats.totalEpisodesWatched,
            locale,
          ),
        ),
      ),
      (
        id: 'book',
        label: t.stats.books,
        hours: stats.bookHours,
        color: mediaSeries(theme, 'book'),
        extraText: [
          if (stats.totalPagesRead > 0 || bookChapters == 0)
            t.stats.pagesFormattedValue(
              count: formatStatsNumber(stats.totalPagesRead, locale),
            ),
          if (bookChapters > 0) chapters(bookChapters),
        ].join('\n'),
      ),
      (
        id: 'manga',
        label: t.stats.manga,
        hours: stats.mangaHours,
        color: mediaSeries(theme, 'manga'),
        extraText: mangaChapters == null ? null : chapters(mangaChapters),
      ),
    ];

    final totalCalculatedHours = categories.fold<double>(
      0.0,
      (acc, cat) => acc + cat.hours,
    );

    final segments = totalCalculatedHours <= 0
        ? const <({Color color, double ratio})>[]
        : categories
              .where((c) => c.hours > 0)
              .map(
                (c) => (color: c.color, ratio: c.hours / totalCalculatedHours),
              )
              .toList();

    Widget buildContent(bool isSm) {
      Widget buildCategoryCard(
        ({
          String id,
          String label,
          double hours,
          Color color,
          String? extraText,
        })
        cat,
      ) {
        final pct = totalCalculatedHours > 0
            ? (cat.hours / totalCalculatedHours * 100).round()
            : 0;

        final type = Theme.of(context).textTheme;
        return Focus(
          child: Builder(
            builder: (context) => DecoratedBox(
              decoration: BoxDecoration(
                border: Focus.of(context).hasFocus
                    ? Border.all(
                        color: theme.roles.ring,
                        width: Workspace.focusWidth,
                      )
                    : null,
                borderRadius: BorderRadius.circular(Workspace.radius),
              ),
              child: MergeSemantics(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Workspace.tight,
                    vertical: Workspace.related,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: Workspace.field,
                        height: Workspace.field,
                        decoration: BoxDecoration(
                          color: cat.color,
                          shape: cat.id == 'anime'
                              ? BoxShape.rectangle
                              : BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: Workspace.related),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(cat.label, style: type.labelLarge),
                            if (cat.extraText != null)
                              Text(
                                cat.extraText!,
                                style: type.bodySmall?.copyWith(
                                  color: theme.textMuted,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: Workspace.tight),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              t.stats.hoursFormattedValue(
                                hours: formatStatsNumber(cat.hours, locale),
                              ),
                              style: type.labelMedium?.copyWith(
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            Text(
                              '$pct%',
                              style: type.bodySmall?.copyWith(
                                color: theme.textMuted,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }

      Widget buildCardsGrid() => Column(
        mainAxisSize: MainAxisSize.min,
        children: [for (final cat in categories) buildCategoryCard(cat)],
      );

      final donutWidget = SizedBox(
        width: 192, // w-48
        height: 192, // h-48
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.expand(
              child: CustomPaint(
                painter: _DonutPainter(
                  segments: segments,
                  base: theme.bgCard,
                  track: theme.roles.track,
                ),
              ),
            ),
            SizedBox(
              width: 120,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      t.stats.hoursFormattedValue(
                        hours: formatStatsNumber(stats.totalHours, locale),
                      ),
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                        color: theme.textPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      t.stats.totalTime,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: theme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );

      if (isSm) {
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            donutWidget,
            const SizedBox(width: Workspace.group),
            // Bound the reading distance between the category and its totals
            // when the chart has the whole row to itself.
            Flexible(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.textScalerOf(context).scale(440),
                ),
                child: buildCardsGrid(),
              ),
            ),
          ],
        );
      } else {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [donutWidget, const SizedBox(height: 24), buildCardsGrid()],
        );
      }
    }

    if (isSmLayout != null) {
      return buildContent(isSmLayout!);
    }
    return LayoutBuilder(
      builder: (context, constraints) => buildContent(
        constraints.maxWidth >= MediaQuery.textScalerOf(context).scale(480),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  final List<({Color color, double ratio})> segments;

  final Color base, track;
  const _DonutPainter({
    required this.segments,
    required this.base,
    required this.track,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final scale = size.width / 180.0;
    final radius = 70.0 * scale;
    final strokeWidth = 20.0 * scale;

    if (segments.isEmpty) {
      final emptyPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10.0 * scale
        ..color = track;
      canvas.drawCircle(center, radius, emptyPaint);
      return;
    }

    var startAngle = -math.pi / 2; // -90 deg
    for (final seg in segments) {
      final sweepAngle = seg.ratio * 2 * math.pi;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt
        ..color = seg.color;

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startAngle,
        sweepAngle,
        false,
        paint,
      );
      if (segments.length > 1) {
        final axis = Offset(math.cos(startAngle), math.sin(startAngle));
        canvas.drawLine(
          center + axis * (radius - strokeWidth / 2),
          center + axis * (radius + strokeWidth / 2),
          Paint()
            ..color = base
            ..strokeWidth = Workspace.micro,
        );
      }
      startAngle += sweepAngle;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) {
    if (base != oldDelegate.base ||
        track != oldDelegate.track ||
        oldDelegate.segments.length != segments.length) {
      return true;
    }
    for (var i = 0; i < segments.length; i++) {
      if (oldDelegate.segments[i] != segments[i]) return true;
    }
    return false;
  }
}
