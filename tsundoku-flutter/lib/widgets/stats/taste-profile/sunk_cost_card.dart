import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/ui/panel.dart';
import 'package:tsundoku_flutter/widgets/stats/chart_colors.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';

class SunkCostCard extends ConsumerWidget {
  final SunkCost sunkCost;

  const SunkCostCard({super.key, required this.sunkCost});

  static String _categoryLabel(Translations t, String type) {
    const known = {'all', 'anime', 'book', 'game', 'manga', 'movie', 'series'};
    if (known.contains(type)) {
      return t['stats.genreCategories.$type'] as String;
    }
    return t.stats.taste.sunkCostOther;
  }

  static String _formatPercentage(double percent) {
    return percent % 1 == 0
        ? percent.toInt().toString()
        : percent.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);

    final breakdown =
        sunkCost.categoryBreakdown.entries.where((e) => e.value > 0).toList()
          ..sort((a, b) => b.value.compareTo(a.value));

    final hoursStr = sunkCost.lowScoreHours.round().toString();
    final percentStr = _formatPercentage(sunkCost.percentageOfTotal);

    return TsundokuPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    LucideIcons.hourglass,
                    size: 16,
                    color: theme.roles.error,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    t.stats.taste.sunkCostTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: theme.roles.subdued,
                  border: Border.all(
                    color: theme.roles.line,
                  ),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Text(
                  '${_formatPercentage(sunkCost.percentageOfTotal)}%',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: theme.roles.error,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          Text(
            t.stats.taste.sunkCostMessage(hours: hoursStr, percent: percentStr),
            style: TextStyle(
              fontSize: 14,
              height: 1.625, // leading-relaxed
              color: theme.roles.text,
            ),
          ),
          const SizedBox(height: 12),

          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 2,
            ),
            decoration: BoxDecoration(
              color: theme.roles.line,
              borderRadius: BorderRadius.circular(4), // rounded
            ),
            child: Text(
              t.stats.taste.sunkCostTitlesCount(count: sunkCost.titlesCount),
              style: TextStyle(
                fontSize: 12,
                color: theme.roles.muted,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),

          if (breakdown.isNotEmpty) ...[
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(9999),
              child: Container(
                height: 12, // h-3
                width: double.infinity,
                color: theme.roles.line,
                child: Row(
                  children: [
                    for (final entry in breakdown)
                      Expanded(
                        flex: (entry.value * 1000).round(),
                        child: Tooltip(
                          message: t.stats.taste.sunkCostCategoryHours(
                            category: _categoryLabel(t, entry.key),
                            hours: entry.value.round(),
                          ),
                          child: Container(
                            color: mediaSeries(theme, entry.key),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),

            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                for (final entry in breakdown)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8, // size-2
                        height: 8,
                        decoration: BoxDecoration(
                          color: mediaSeries(theme, entry.key),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: Workspace.tight),
                      Text(
                        _categoryLabel(t, entry.key),
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.roles.muted,
                        ),
                      ),
                      const SizedBox(width: Workspace.tight),
                      Text(
                        t.stats.hoursValue(hours: entry.value.round()),
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.roles.muted,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ],

          const SizedBox(height: 12),
          Text(
            t.stats.taste.sunkCostAdvice,
            style: TextStyle(
              fontSize: 12,
              height: 1.5,
              color: theme.roles.muted,
            ),
          ),
        ],
      ),
    );
  }
}
