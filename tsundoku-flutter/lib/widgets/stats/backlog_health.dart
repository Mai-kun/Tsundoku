library;

import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/ui/panel.dart';

import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';

class BacklogHealth extends ConsumerStatefulWidget {
  final AdvancedStats stats;
  final VoidCallback? onMediaChanged;
  final VoidCallback? onOpenStaleBacklog;

  const BacklogHealth({
    super.key,
    required this.stats,
    this.onMediaChanged,
    this.onOpenStaleBacklog,
  });

  @override
  ConsumerState<BacklogHealth> createState() => _BacklogHealthState();
}

class _BacklogHealthState extends ConsumerState<BacklogHealth> {
  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);

    final totalTitles = widget.stats.totalTitles;
    final completedTitles = widget.stats.completedTitles;
    final rawPlanned = widget.stats.plannedTitles;

    final plannedCount = rawPlanned != null
        ? math.max(0, rawPlanned)
        : math.max(0, totalTitles - completedTitles);

    final inProgressCount = rawPlanned != null
        ? math.max(0, totalTitles - completedTitles - plannedCount)
        : 0;

    final completedPercent = totalTitles > 0
        ? (completedTitles / totalTitles) * 100
        : 0.0;
    final plannedPercent = totalTitles > 0
        ? (plannedCount / totalTitles) * 100
        : 0.0;
    final inProgressPercent = totalTitles > 0
        ? (inProgressCount / totalTitles) * 100
        : 0.0;

    final String verdictText;
    if (widget.stats.totalTitles == 0) {
      verdictText = t.stats.emptyVerdict;
    } else if (widget.stats.completionRatePercent >= 60) {
      verdictText = t.stats.productiveVerdict;
    } else if (widget.stats.completionRatePercent >= 30) {
      verdictText = t.stats.balancedVerdict;
    } else {
      verdictText = t.stats.tsundokuVerdict;
    }

    return TsundokuPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                LucideIcons.scale,
                size: 16,
                color: theme.roles.success,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  t.stats.backlogTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          ClipRRect(
            borderRadius: BorderRadius.circular(9999),
            child: Container(
              height: 12, // h-3
              width: double.infinity,
              color: theme.roles.line,
              child: totalTitles == 0
                  ? ColoredBox(
                      color: theme.roles.line,
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final w = constraints.maxWidth;
                        final cPercent = completedPercent.clamp(0.0, 100.0);
                        final iPercent = inProgressPercent.clamp(0.0, 100.0);
                        final pPercent = plannedPercent.clamp(0.0, 100.0);

                        final cW = (w * (cPercent / 100)).clamp(0.0, w);
                        final iW = (w * (iPercent / 100)).clamp(0.0, w - cW);
                        final pW = (w * (pPercent / 100)).clamp(
                          0.0,
                          w - cW - iW,
                        );

                        return Row(
                          children: [
                            if (completedPercent > 0 && cW > 0)
                              SizedBox(
                                width: cW,
                                height: 12,
                                child: Tooltip(
                                  message: t.stats.segmentTooltip(
                                    label: t.stats.completed,
                                    count: completedTitles,
                                    percent: completedPercent.round(),
                                  ),
                                  child: ColoredBox(color: theme.roles.c2),
                                ),
                              ),
                            if (inProgressPercent > 0 && iW > 0)
                              SizedBox(
                                width: iW,
                                height: 12,
                                child: Tooltip(
                                  message: t.stats.segmentTooltip(
                                    label: t.stats.inProgress,
                                    count: inProgressCount,
                                    percent: inProgressPercent.round(),
                                  ),
                                  child: ColoredBox(color: theme.roles.c3),
                                ),
                              ),
                            if (plannedPercent > 0 && pW > 0)
                              SizedBox(
                                width: pW,
                                height: 12,
                                child: Tooltip(
                                  message: t.stats.segmentTooltip(
                                    label: t.stats.planned,
                                    count: plannedCount,
                                    percent: plannedPercent.round(),
                                  ),
                                  child: ColoredBox(color: theme.roles.c0),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
            ),
          ),
          const SizedBox(height: Workspace.field),

          LayoutBuilder(
            builder: (context, constraints) {
              final isSm = constraints.maxWidth >= 640;
              return Wrap(
                spacing: isSm ? 24 : 16,
                runSpacing: 8,
                children: [
                  _LegendItem(
                    color: theme.roles.c2,
                    label: t.stats.completed,
                    count: completedTitles,
                  ),
                  _LegendItem(
                    color: theme.roles.c3,
                    label: t.stats.inProgress,
                    count: inProgressCount,
                  ),
                  _LegendItem(
                    color: theme.roles.c0,
                    label: t.stats.planned,
                    count: plannedCount,
                  ),
                ],
              );
            },
          ),

          const SizedBox(height:Workspace.inset),
          Text(verdictText,style:Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height:Workspace.related),
          TextButton(
            onPressed:widget.onOpenStaleBacklog,
            child:Text(t.staleTriage.triageActionLink),
          ),
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  final Color color;
  final String label;
  final int count;

  const _LegendItem({
    required this.color,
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
          width: 10, // size-2.5
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Text(
          '$label: ',
          style: TextStyle(
            fontSize: 12,
            color: ink.text,
          ),
        ),
        Text(
          '$count',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: ink.text,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
