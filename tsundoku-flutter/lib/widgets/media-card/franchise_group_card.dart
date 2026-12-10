import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../entities/media/model/progress_rules.dart';
import '../../entities/media/ui/placeholder404.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_theme.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/models.dart';
import '../../shared/ui/context_menu_controller.dart';
import '../../shared/ui/tsundoku_image.dart';
import 'card_presentation_actions.dart';
import 'card_types.dart';

class FranchiseGroupCard extends ConsumerStatefulWidget {
  const FranchiseGroupCard({super.key, required this.props});

  final MediaCardProps props;

  @override
  ConsumerState<FranchiseGroupCard> createState() => _FranchiseGroupCardState();
}

class _FranchiseGroupCardState extends ConsumerState<FranchiseGroupCard>
    with CardPresentationActions<FranchiseGroupCard> {
  @override
  MediaItem get presentationItem => widget.props.item;

  static const _numbers = TextStyle(
    fontFamily: 'Inter',
    fontFeatures: [FontFeature.tabularFigures()],
  );

  @override
  Widget build(BuildContext context) {
    final props = widget.props;
    final theme = TsundokuTheme.of(context);
    final item = props.item;
    final t = ref.watch(tProvider);
    final radius = BorderRadius.circular(TsundokuPalette.radiusField);
    final open = props.onOpen;
    final rating = cardRating;
    final current = item.sumCurrent ?? readCardProgress(item);
    final total = item.sumTotal ?? cardProgressTotal(item) ?? 0;
    final cover = item.coverUrl ?? item.coverUrls.firstOrNull;

    return AspectRatio(
      aspectRatio: 2 / 3,
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (var layer = item.memberCount > 2 ? 1 : 0; layer >= 0; layer--)
            Positioned(
              key: ValueKey('franchise-poster-layer-$layer'),
              top: 5.0 + layer * 4,
              bottom: 3.0 - layer * 2,
              left: 6.0 + layer * 4,
              right: 4.0 - layer * 4,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: layer == 0 ? theme.bgCard : theme.bgSurface,
                  border: Border.all(color: theme.borderStrong),
                  borderRadius: radius,
                ),
              ),
            ),
          Positioned(
            top: 0,
            left: 0,
            right: item.memberCount > 2 ? 12 : 8,
            bottom: 9,
            child: Material(
              color: theme.bgCanvas,
              shape: RoundedRectangleBorder(
                borderRadius: radius,
                side: BorderSide(color: theme.borderStrong),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: open == null || presentationSaving
                    ? null
                    : () => open(item),
                onSecondaryTapUp: (details) => openContextMenu(
                  ref,
                  details.globalPosition.dx,
                  details.globalPosition.dy,
                  [ratingMenu(t), ?coverBlurMenu(t)],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (cover != null && cover.isNotEmpty)
                            TsundokuImage(
                              src: cover,
                              fit: BoxFit.cover,
                              cacheWidth: 384,
                              blurred: coverBlurred,
                              errorWidget: const Placeholder404(),
                            )
                          else
                            const Placeholder404(),
                          Positioned(
                            top: 7,
                            right: 7,
                            child: Tooltip(
                              message: t.franchiseNavigation.memberCount(
                                count: item.memberCount,
                              ),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: theme.bgCanvas.withValues(alpha: .93),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: theme.borderStrong),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 3,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        LucideIcons.layers,
                                        size: 12,
                                        color: theme.accentSoft,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        item.memberCount.toString(),
                                        style: _numbers.copyWith(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: theme.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 6, 8, 7),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: theme.textPrimary,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                          if (rating != null ||
                              (props.showProgress && total > 0))
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Row(
                                children: [
                                  if (props.showProgress && total > 0)
                                    Expanded(
                                      child: Text(
                                        '$current / $total',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: _numbers.copyWith(
                                          fontSize: 10,
                                          color: theme.textMuted,
                                        ),
                                      ),
                                    )
                                  else
                                    const Spacer(),
                                  if (rating != null) ...[
                                    Icon(
                                      LucideIcons.star,
                                      size: 10,
                                      color: theme.accentSoft,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      rating.toStringAsFixed(1),
                                      style: _numbers.copyWith(
                                        fontSize: 10,
                                        color: theme.textPrimary,
                                      ),
                                    ),
                                  ],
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
        ],
      ),
    );
  }
}
