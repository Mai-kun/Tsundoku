import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/ui/panel.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_image.dart';

/// Shows titles where the user’s score diverges most from the provider rating.
class CriticalDivergenceCard extends ConsumerWidget {
  final CriticalDivergence divergence;
  final ValueChanged<String>? onOpenMedia;

  const CriticalDivergenceCard({
    super.key,
    required this.divergence,
    this.onOpenMedia,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final theme = TsundokuTheme.of(context);

    final hasGem = divergence.hiddenGem != null;
    final hasDisappointment = divergence.disappointment != null;
    final isEmpty = !hasGem && !hasDisappointment;

    return TsundokuPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                LucideIcons.sparkles,
                size: 16,
                color: theme.roles.warning,
              ),
              const SizedBox(width: 8),
              Text(
                t.stats.taste.divergenceTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),

          if (isEmpty)
            Container(
              constraints: const BoxConstraints(minHeight: 128), // min-h-32
              alignment: Alignment.center,
              child: Text(
                t.stats.taste.divergenceEmpty,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: theme.textSecondary,
                ),
              ),
            )
          else ...[
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 640;

                final cards = <Widget>[
                  if (hasGem)
                    _DivergenceItemCard(
                      item: divergence.hiddenGem!,
                      isGem: true,
                      onTap: onOpenMedia != null
                          ? () => onOpenMedia!(divergence.hiddenGem!.id)
                          : null,
                      t: t,
                    ),
                  if (hasDisappointment)
                    _DivergenceItemCard(
                      item: divergence.disappointment!,
                      isGem: false,
                      onTap: onOpenMedia != null
                          ? () => onOpenMedia!(divergence.disappointment!.id)
                          : null,
                      t: t,
                    ),
                ];

                if (isWide) {
                  if (cards.length == 2) {
                    return IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: cards[0]),
                          const SizedBox(width: 16),
                          Expanded(child: cards[1]),
                        ],
                      ),
                    );
                  } else {
                    return cards[0];
                  }
                } else {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (int i = 0; i < cards.length; i++) ...[
                        if (i > 0) const SizedBox(height: 16),
                        cards[i],
                      ],
                    ],
                  );
                }
              },
            ),
            const SizedBox(height: 12),
            Text(
              t.stats.taste.scoreComparisonHeader,
              style: TextStyle(
                fontSize: 11,
                color: theme.roles.muted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DivergenceItemCard extends StatelessWidget {
  final DivergenceItem item;
  final bool isGem;
  final VoidCallback? onTap;
  final Translations t;

  const _DivergenceItemCard({
    required this.item,
    required this.isGem,
    required this.onTap,
    required this.t,
  });

  static String _formatScore(double score) {
    return score % 1 == 0 ? score.toInt().toString() : score.toStringAsFixed(1);
  }

  static String _formatDelta(double delta) {
    final prefix = delta >= 0 ? '+' : '';
    final val = delta % 1 == 0
        ? delta.toInt().toString()
        : delta.toStringAsFixed(1);
    return '$prefix$val';
  }

  static String _typeLabel(Translations t, String type) {
    const known = {'all', 'anime', 'book', 'game', 'manga', 'movie', 'series'};
    if (known.contains(type)) {
      return t['stats.genreCategories.$type'] as String;
    }
    return type;
  }

  @override
  Widget build(BuildContext context) {
    final ink = TsundokuTheme.of(context).roles;
    final headerText = isGem
        ? t.stats.taste.hiddenGem
        : t.stats.taste.disappointment;
    final hintText = isGem
        ? t.stats.taste.hiddenGemHint
        : t.stats.taste.disappointmentHint;
    final headerColor = isGem
        ? ink.success
        : ink.error; // emerald-300 / rose-300
    final borderColor = ink.line;
    final bgColor = ink.card;
    final deltaBg = ink.subdued;
    final deltaBorder = ink.line;
    final deltaText = item.delta >= 0
        ? ink.success
        : ink.error;

    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        border: Border.all(color: borderColor),
        borderRadius: BorderRadius.circular(Workspace.radius),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(Workspace.radius),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Icon(
                          isGem ? LucideIcons.gem : LucideIcons.heartCrack,
                          size: 13,
                          color: headerColor,
                        ),
                        const SizedBox(width: Workspace.tight),
                        Expanded(
                          child: Text(
                            headerText,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.5,
                              color: headerColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child:
                              item.coverUrl != null && item.coverUrl!.isNotEmpty
                              ? TsundokuImage(
                                  imageUrl: item.coverUrl!,
                                  width: 56, // w-14
                                  height: 80, // h-20
                                  fit: BoxFit.cover,
                                  errorWidget: Container(
                                    width: 56,
                                    height: 80,
                                    color: ink.line,
                                    alignment: Alignment.center,
                                    child: Icon(
                                      LucideIcons.image,
                                      size: 20,
                                      color: ink.muted,
                                    ),
                                  ),
                                )
                              : Container(
                                  width: 56,
                                  height: 80,
                                  color: ink.line,
                                  alignment: Alignment.center,
                                  child: Icon(
                                    LucideIcons.image,
                                    size: 20,
                                    color: ink.muted,
                                  ),
                                ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: ink.text,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${_typeLabel(t, item.type)} · $hintText',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: ink.muted,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 12,
                                runSpacing: 4,
                                children: isGem
                                    ? [
                                        Text(
                                          '★ ${_formatScore(item.userScore)}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                            color: ink.warning,
                                          ),
                                        ),
                                        Text(
                                          t.stats.taste.comparisonDivider,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: ink.muted,
                                          ),
                                        ),
                                        Text(
                                          '★ ${_formatScore(item.worldRating)}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                            color: ink.text,
                                          ),
                                        ),
                                      ]
                                    : [
                                        Text(
                                          '★ ${_formatScore(item.worldRating)}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                            color: ink.text,
                                          ),
                                        ),
                                        Text(
                                          t.stats.taste.comparisonDivider,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: ink.muted,
                                          ),
                                        ),
                                        Text(
                                          '★ ${_formatScore(item.userScore)}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                            color: ink.error,
                                          ),
                                        ),
                                      ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      t.stats.taste.divergenceBadge,
                      style: TextStyle(
                        fontSize: 12,
                        color: ink.muted,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: deltaBg,
                        border: Border.all(color: deltaBorder),
                        borderRadius: BorderRadius.circular(
                          9999,
                        ),
                      ),
                      child: Text(
                        _formatDelta(item.delta),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: deltaText,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
