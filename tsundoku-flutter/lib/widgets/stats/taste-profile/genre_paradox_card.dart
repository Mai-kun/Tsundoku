import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/ui/panel.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/widgets/stats/taste-profile/genre_label.dart';

class GenreParadoxCard extends ConsumerWidget {
  final List<GenreCompletionStat> paradox;

  const GenreParadoxCard({super.key, required this.paradox});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final locale = ref.watch(i18nProvider);
    final theme = TsundokuTheme.of(context);
    final filteredParadox = paradox
        .where((s) => !isMediaTypeGenre(s.genre))
        .toList();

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
                    LucideIcons.scale,
                    size: 16,
                    color: theme.roles.info,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    t.stats.taste.paradoxTitle,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
              Wrap(
                spacing:Workspace.field, runSpacing:Workspace.tight,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8, // size-2
                        height: 8,
                        decoration: BoxDecoration(
                          color: theme.roles.success,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: Workspace.tight),
                      Text(
                        t.stats.taste.paradoxCompletion,
                        style: TextStyle(
                          fontSize: 11,
                          color: theme.roles.muted,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8, // size-2
                        height: 8,
                        decoration: BoxDecoration(
                          color: theme.roles.error,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: Workspace.tight),
                      Text(
                        t.stats.taste.paradoxDrop,
                        style: TextStyle(
                          fontSize: 11,
                          color: theme.roles.muted,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          if (filteredParadox.isEmpty)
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
                for (int i = 0; i < filteredParadox.length; i++) ...[
                  if (i > 0) const SizedBox(height: 12),
                  _GenreParadoxRow(
                    stat: filteredParadox[i],
                    label: genreLabel(filteredParadox[i].genre, t, locale),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _GenreParadoxRow extends StatelessWidget {
  final GenreCompletionStat stat;
  final String label;

  const _GenreParadoxRow({required this.stat, required this.label});

  static String _formatNum(num val) {
    return val % 1 == 0 ? val.toInt().toString() : val.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    final ink = TsundokuTheme.of(context).roles;
    return Row(
      children: [
        SizedBox(
          width: 112, // w-28
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: ink.text,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(9999),
                child: Container(
                  height: 10, // h-2.5
                  width: double.infinity,
                  color: ink.line,
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: (stat.completionRate / 100.0).clamp(0.0, 1.0),
                    child: Container(
                      decoration: BoxDecoration(
                        color: ink.success,
                        borderRadius: BorderRadius.circular(9999),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(9999),
                child: Container(
                  height: 10, // h-2.5
                  width: double.infinity,
                  color: ink.line,
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: (stat.dropRate / 100.0).clamp(0.0, 1.0),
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
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 96, // w-24
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${_formatNum(stat.completionRate)}%',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.25, // leading-tight
                  color: ink.success,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                '${_formatNum(stat.dropRate)}%',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.25, // leading-tight
                  color: ink.error,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
