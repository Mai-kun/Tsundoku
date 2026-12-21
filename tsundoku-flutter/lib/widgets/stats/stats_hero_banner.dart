library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'package:tsundoku_flutter/shared/i18n/generated/legacy_widgets.g.dart'
    as legacy;
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';

String formatStatsNumber(num value, Locale locale) {
  final format = NumberFormat.decimalPattern(locale.wire)
    ..maximumFractionDigits = 1;
  return format.format(value).replaceAll(legacy.nonBreakingSpace, ' ');
}

num formatStatsScore(double score) =>
    score == score.roundToDouble() ? score.toInt() : score;

class StatsHeroBanner extends ConsumerWidget {
  final AdvancedStats stats;

  const StatsHeroBanner({super.key, required this.stats});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final locale = ref.watch(i18nProvider);
    final th = TsundokuTheme.of(context);
    final hours = formatStatsNumber(stats.totalHours, locale);
    final titles = formatStatsNumber(stats.totalTitles, locale);
    final days = formatStatsNumber(stats.totalDays, locale);

    final type = Theme.of(context).textTheme;
    Widget metricCard({
      required IconData icon,
      required String label,
      required String value,
    }) => MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: Workspace.iconSmall, color: th.textMuted),
              const SizedBox(width: Workspace.related),
              Expanded(
                child: Text(
                  label,
                  style: type.labelMedium?.copyWith(color: th.textMuted),
                ),
              ),
            ],
          ),
          const SizedBox(height: Workspace.tight),
          Text(
            value,
            style: type.titleLarge?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns =
            constraints.maxWidth >= MediaQuery.textScalerOf(context).scale(640)
            ? 3
            : 1;
        final gap = th.padding;
        final cardWidth =
            (constraints.maxWidth - gap * (columns - 1)) / columns;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t.stats.heroTitle(hours: hours, titles: titles),
              style: type.headlineSmall,
            ),
            const SizedBox(height: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 672), // max-w-2xl
              child: Text(
                t.stats.heroSubtitle(days: days),
                style: type.bodyMedium?.copyWith(color: th.textMuted),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                SizedBox(
                  width: cardWidth,
                  child: metricCard(
                    icon: LucideIcons.flame,
                    label: t.stats.activityStreak,
                    value: t.stats.streakDays(count: stats.currentStreakDays),
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: metricCard(
                    icon: LucideIcons.star,
                    label: t.stats.averageScore,
                    value:
                        '${stats.averageScore > 0 ? formatStatsScore(stats.averageScore) : '—'} / 10',
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: metricCard(
                    icon: LucideIcons.checkCircle,
                    label: t.stats.completed,
                    value:
                        '${stats.completedTitles} / ${stats.totalTitles} (${stats.completionRatePercent.round()}%)',
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
