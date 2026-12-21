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
    final type = Theme.of(context).textTheme;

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
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Workspace.field,
          runSpacing: Workspace.tight,
          children: [
            Text(t.stats.ratingPsychology, style: type.titleMedium),
            if (stats.averageScore > 0)
              Text(
                t.stats.averageScoreChip(
                  score: formatStatsScore(stats.averageScore),
                ),
                style: type.labelMedium?.copyWith(color: theme.roles.warning),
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
          Text(t.stats.averageByCategory, style: type.labelLarge),
          const SizedBox(height: Workspace.related),
          Wrap(
            spacing: Workspace.inset,
            runSpacing: Workspace.related,
            children: [
              for (final item in typeScores)
                MergeSemantics(
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${item.label}: ',
                        style: type.bodySmall?.copyWith(color: theme.textMuted),
                      ),
                      Text(
                        '${formatStatsScore(item.score)} ★',
                        style: type.labelMedium?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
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
