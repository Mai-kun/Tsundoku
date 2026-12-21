library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';

import 'stats_hero_banner.dart' show formatStatsScore;

class RatingPsychology extends ConsumerWidget {
  final AdvancedStats stats;

  const RatingPsychology({super.key, required this.stats});

  static const List<int> _scores = [10, 9, 8, 7, 6, 5, 4, 3, 2, 1];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);

    final typeLabels = <String, String>{
      'game': t.stats.games,
      'movie': t.stats.movies,
      'series': t.stats.series,
      'anime': t.stats.anime,
      'book': t.stats.books,
      'manga': t.stats.manga,
    };

    final distribution = _scores.map((score) {
      final count = (stats.scoreDistribution[score] ?? 0.0).round();
      return (score: score, count: count);
    }).toList();

    var maxCount = 1;
    for (final item in distribution) {
      if (item.count > maxCount) {
        maxCount = item.count;
      }
    }

    final typeScores = stats.averageScoreByType.entries
        .where((e) => e.value > 0)
        .map((e) => (label: typeLabels[e.key] ?? e.key, score: e.value))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              t.stats.ratingPsychology,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.4,
                color: theme.textPrimary,
              ),
            ),
            if (stats.averageScore > 0)
              Text(
                t.stats.averageScoreChip(
                  score: formatStatsScore(stats.averageScore),
                ),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: theme.roles.warning,
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),

        Semantics(
          label: t.stats.ratingDistribution,
          child: Column(
            children: [
              for (int i = 0; i < distribution.length; i++) ...[
                if (i > 0) const SizedBox(height: Workspace.tight),
                _DistributionRow(
                  score: distribution[i].score,
                  count: distribution[i].count,
                  maxCount: maxCount,
                  textSecondary: theme.textSecondary,
                ),
              ],
            ],
          ),
        ),

        if (typeScores.isNotEmpty) ...[
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: theme.roles.subdued,
                ),
              ),
            ),
            padding: const EdgeInsets.only(top: 8), // pt-2
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.stats.averageByCategory,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 1.0,
                    color: theme.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in typeScores)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: theme.roles.subdued,
                          ),
                          color: theme.roles.subdued,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${item.label}: ',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: theme.roles.warning,
                              ),
                            ),
                            Text(
                              '${formatStatsScore(item.score)} ★',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: theme.roles.warning,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _DistributionRow extends StatelessWidget {
  final int score;
  final int count;
  final int maxCount;
  final Color textSecondary;

  const _DistributionRow({
    required this.score,
    required this.count,
    required this.maxCount,
    required this.textSecondary,
  });

  @override
  Widget build(BuildContext context) {
    final ink = TsundokuTheme.of(context).roles;
    final pct = maxCount > 0 ? (count / maxCount) : 0.0;

    return Row(
      children: [
        SizedBox(
          width: MediaQuery.textScalerOf(context).scale(36),
          child: Text(
            '$score ★',
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: ink.warning,
            ),
          ),
        ),
        const SizedBox(width: Workspace.related),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9999),
            child: Container(
              height: 12, // h-3
              color: ink.track,
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: pct.clamp(0.0, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.all(Radius.circular(9999)),
                    color: ink.c1,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: Workspace.related),
        SizedBox(
          width: MediaQuery.textScalerOf(context).scale(32),
          child: Text(
            '$count',
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: textSecondary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}
