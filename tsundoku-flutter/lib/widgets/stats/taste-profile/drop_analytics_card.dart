import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/ui/panel.dart';
import 'package:tsundoku_flutter/entities/media/model/drop_reasons.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';

class DropAnalyticsCard extends ConsumerWidget {
  final DropAnalytics analytics;

  const DropAnalyticsCard({super.key, required this.analytics});

  static String _formatNum(num val) {
    return val % 1 == 0 ? val.toInt().toString() : val.toStringAsFixed(1);
  }

  static String _getInsightText(DropAnalytics analytics, Translations t) {
    if (analytics.measuredDropCount == 0) return '';
    if (analytics.earlyDropCount >= analytics.measuredDropCount * 0.5) {
      return t.stats.dropInsightEarly;
    }
    if (analytics.lateDropCount >= analytics.measuredDropCount * 0.4) {
      return t.stats.dropInsightLate;
    }
    return t.stats.dropInsightEven;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);

    int share(int count) => analytics.measuredDropCount > 0
        ? (count * 100 / analytics.measuredDropCount).round()
        : 0;

    final earlyShare = share(analytics.earlyDropCount);
    final midShare = share(analytics.midDropCount);
    final lateShare = share(analytics.lateDropCount);
    final insightText = _getInsightText(analytics, t);

    final avgProgressNum = analytics.averageDropProgressPercent % 1 == 0
        ? analytics.averageDropProgressPercent.toInt()
        : analytics.averageDropProgressPercent;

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
                    LucideIcons.ban,
                    size: 16,
                    color: theme.roles.error,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      t.stats.taste.dropAnalytics.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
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
                  t.stats.taste.dropAnalytics.totalDropped(
                    count: analytics.totalDropped,
                  ),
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

          if (analytics.totalDropped == 0) ...[
            const SizedBox(height: 16),
            Container(
              constraints: const BoxConstraints(minHeight: 96), // min-h-24
              alignment: Alignment.center,
              child: Text(
                t.stats.taste.dropAnalytics.empty,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: theme.textSecondary,
                ),
              ),
            ),
          ] else ...[
            const SizedBox(height: 16),
            if (analytics.unmeasurableDropCount > 0)
              Text(
                t.statsFlow.unmeasurableDrops(
                  count: analytics.unmeasurableDropCount,
                ),
                style: TextStyle(fontSize: 12, color: theme.textSecondary),
              ),
            if (analytics.measuredDropCount > 0) ...[
              if (analytics.unmeasurableDropCount > 0)
                const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                children: [
                  Text(
                    t.stats.taste.dropAnalytics.noReturnTitle,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.8,
                      color: theme.roles.muted,
                    ),
                  ),
                  Text(
                    t.stats.taste.dropAnalytics.averageProgress(
                      value: _formatNum(analytics.averageDropProgressPercent),
                    ),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: theme.roles.text,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                t.stats.taste.dropAnalytics.avgDropText(avg: avgProgressNum),
                style: TextStyle(
                  fontSize: 14,
                  height: 1.625, // leading-relaxed
                  color: theme.roles.text,
                ),
              ),
              const SizedBox(height: Workspace.related),

              ClipRRect(
                borderRadius: BorderRadius.circular(9999),
                child: Container(
                  height: 12, // h-3
                  width: double.infinity,
                  color: theme.roles.line,
                  child: Row(
                    children: [
                      if (analytics.earlyDropCount > 0)
                        Expanded(
                          flex: analytics.earlyDropCount,
                          child: Tooltip(
                            message: t.stats.taste.dropAnalytics.earlyDropStat(
                              count: analytics.earlyDropCount,
                              percent: earlyShare,
                            ),
                            child: Container(
                              color: theme.roles.success,
                            ),
                          ),
                        ),
                      if (analytics.midDropCount > 0)
                        Expanded(
                          flex: analytics.midDropCount,
                          child: Tooltip(
                            message: t.stats.taste.dropAnalytics.midDropStat(
                              count: analytics.midDropCount,
                              percent: midShare,
                            ),
                            child: Container(
                              color: theme.roles.warning,
                            ),
                          ),
                        ),
                      if (analytics.lateDropCount > 0)
                        Expanded(
                          flex: analytics.lateDropCount,
                          child: Tooltip(
                            message: t.stats.taste.dropAnalytics.lateDropStat(
                              count: analytics.lateDropCount,
                              percent: lateShare,
                            ),
                            child: Container(
                              color: theme.roles.error,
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
                  _LegendItem(
                    dotColor: theme.roles.success,
                    label: t.stats.taste.dropAnalytics.earlyDrop,
                    count: analytics.earlyDropCount,
                  ),
                  _LegendItem(
                    dotColor: theme.roles.warning,
                    label: t.stats.taste.dropAnalytics.midDrop,
                    count: analytics.midDropCount,
                  ),
                  _LegendItem(
                    dotColor: theme.roles.error,
                    label: t.stats.taste.dropAnalytics.lateDrop,
                    count: analytics.lateDropCount,
                  ),
                ],
              ),
            ],

            if (analytics.topReasons.isNotEmpty) ...[
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.only(top: 20), // pt-5
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: theme.roles.line,
                    ),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.stats.taste.dropAnalytics.topReasonsTitle,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.8,
                        color: theme.roles.muted,
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (int i = 0; i < analytics.topReasons.length; i++) ...[
                      if (i > 0) const SizedBox(height: Workspace.related),
                      _DropReasonRow(
                        stat: analytics.topReasons[i],
                        label: getDropReasonLabel(
                          analytics.topReasons[i].reason,
                          t,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],

            if (insightText.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                insightText,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: theme.roles.muted,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color dotColor;
  final String label;
  final int count;

  const _LegendItem({
    required this.dotColor,
    required this.label,
    required this.count,
  });

  @override
  Widget build(BuildContext context) {
    final ink = TsundokuTheme.of(context).roles;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8, // size-2
          height: 8,
          decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
        ),
        const SizedBox(width: Workspace.tight),
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: ink.muted,
            ),
          ),
        ),
        const SizedBox(width: Workspace.tight),
        Text(
          '$count',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: ink.muted,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _DropReasonRow extends StatelessWidget {
  final DropReasonStat stat;
  final String label;

  const _DropReasonRow({required this.stat, required this.label});

  static String _formatNum(num val) {
    return val % 1 == 0 ? val.toInt().toString() : val.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    final ink = TsundokuTheme.of(context).roles;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: ink.text,
                ),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${stat.count} ',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: ink.text,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                Text(
                  '(${_formatNum(stat.percentage)}%)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: ink.muted,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(9999),
          child: Container(
            height: 8, // h-2
            width: double.infinity,
            color: ink.line,
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: (stat.percentage / 100.0).clamp(0.0, 1.0),
              child: Container(
                decoration: BoxDecoration(
                  color: ink.error,
                  borderRadius: BorderRadius.circular(9999),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
