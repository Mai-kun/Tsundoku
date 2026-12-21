import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/ui/panel.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';

class EraAffinityCard extends ConsumerWidget {
  final List<EraAffinityStat> eras;

  const EraAffinityCard({super.key, required this.eras});

  static String _eraLabel(Translations t, String era) {
    const knownEras = {'1980s', '1990s', '2000s', '2010s', '2020s', 'pre-1980'};
    if (knownEras.contains(era)) {
      return t['stats.taste.eras.$era'] as String;
    }
    return era;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);

    final maxPercentage = eras.isNotEmpty
        ? math.max(eras.map((era) => era.percentage).reduce(math.max), 0.01)
        : 1.0;

    return TsundokuPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                LucideIcons.crown,
                size: 16,
                color: theme.roles.warning,
              ),
              const SizedBox(width: 8),
              Text(
                t.stats.taste.eraTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            t.stats.taste.eraHint,
            style: TextStyle(
              fontSize: 12,
              color: theme.roles.muted,
            ),
          ),
          const SizedBox(height: 16),

          if (eras.isEmpty)
            Container(
              constraints: const BoxConstraints(minHeight: 96), // min-h-24
              alignment: Alignment.center,
              child: Text(
                t.stats.taste.emptyData,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: theme.textSecondary,
                ),
              ),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int i = 0; i < eras.length; i++) ...[
                  if (i > 0) const SizedBox(height: 12),
                  _EraRow(
                    stat: eras[i],
                    maxPercentage: maxPercentage,
                    label: _eraLabel(t, eras[i].era),
                    barColor: i % 2 == 0
                        ? theme.accent
                        : theme.roles.link,
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _EraRow extends StatelessWidget {
  final EraAffinityStat stat;
  final double maxPercentage;
  final String label;
  final Color barColor;

  const _EraRow({
    required this.stat,
    required this.maxPercentage,
    required this.label,
    required this.barColor,
  });

  static String _formatNum(num val) {
    return val % 1 == 0 ? val.toInt().toString() : val.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    final ink = TsundokuTheme.of(context).roles;
    final factor = maxPercentage > 0
        ? (stat.percentage / maxPercentage).clamp(0.0, 1.0)
        : 0.0;

    return Row(
      children: [
        SizedBox(
          width: 96, // w-24
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: ink.text,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(9999),
            child: Container(
              height: 10, // h-2.5
              color: ink.line,
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: factor,
                child: Container(
                  decoration: BoxDecoration(
                    color: barColor,
                    borderRadius: BorderRadius.circular(9999),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 96, // w-24
          child: Text(
            '${stat.count} · ${_formatNum(stat.percentage)}%',
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 12,
              color: ink.muted,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}
