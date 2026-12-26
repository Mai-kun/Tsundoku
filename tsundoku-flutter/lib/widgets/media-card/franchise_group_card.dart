import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../entities/media/model/progress_rules.dart';
import '../../entities/media/ui/media_score_badge.dart';
import '../../entities/media/ui/placeholder404.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/models.dart';
import '../../shared/ui/context_menu_controller.dart';
import '../../shared/ui/tsundoku_image.dart';
import 'card_presentation_actions.dart';
import 'card_title_block.dart';
import 'card_types.dart';
import 'poster_card_surface.dart';

class FranchiseGroupCard extends ConsumerStatefulWidget {
  const FranchiseGroupCard({super.key, required this.props});

  final MediaCardProps props;

  @override
  ConsumerState<FranchiseGroupCard> createState() => _FranchiseGroupCardState();
}

class _FranchiseGroupCardState extends ConsumerState<FranchiseGroupCard>
    with CardPresentationActions<FranchiseGroupCard> {
  bool _hovered = false;
  bool _focused = false;
  final _cardFocus = FocusNode();

  @override
  void dispose() {
    _cardFocus.dispose();
    super.dispose();
  }

  @override
  MediaItem get presentationItem => widget.props.item;

  @override
  List<MenuItem> buildCardMenuItems() {
    final t = ref.read(tProvider);
    return [ratingMenu(t), ...coverBlurMenu(t)];
  }

  @override
  Widget build(BuildContext context) {
    final props = widget.props;
    final theme = TsundokuTheme.of(context);
    final item = props.item;
    final t = ref.watch(tProvider);
    final radius = BorderRadius.circular(Workspace.radius);
    final open = props.onOpen;
    final rating = cardRating;
    final current = item.sumCurrent ?? readCardProgress(item);
    final total = item.sumTotal ?? cardProgressTotal(item) ?? 0;
    final cover = item.coverUrl ?? item.coverUrls.firstOrNull;
    final blurControl = props.selecting
        ? null
        : coverBlurControl(t, hovered: _hovered || _focused);
    final count = t.franchiseNavigation.memberCount(count: item.memberCount);
    final label = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: theme.textPrimary,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    final card = AspectRatio(
      aspectRatio: 2 / 3,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          focusNode: _cardFocus,
          onFocusChange: (focused) => setState(() => _focused = focused),
          onHover: (hovered) => setState(() => _hovered = hovered),
          onTap: open == null || presentationSaving ? null : () => open(item),
          onSecondaryTapUp: (details) => showCardMenu(details.globalPosition),
          onLongPress: showCardMenu,
          borderRadius: radius,
          child: PosterCardSurface(
            showProgress: props.showProgress,
            borderRadius: radius,
            hovered: _hovered,
            focused: _focused,
            poster: Stack(
              fit: StackFit.expand,
              children: [
                // Offset layers convey multiple volumes without fetching
                // additional covers. Only the front image is decoded.
                for (
                  var layer = item.memberCount > 2 ? 1 : 0;
                  layer >= 0;
                  layer--
                )
                  Positioned(
                    key: ValueKey('franchise-poster-layer-$layer'),
                    top: Workspace.tight + layer * Workspace.tight,
                    bottom: Workspace.tight + layer * Workspace.tight,
                    left: Workspace.tight,
                    right: item.memberCount > 2 && layer == 0
                        ? Workspace.tight
                        : 0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: layer == 0 ? theme.bgCard : theme.bgElevated,
                        border: Border.all(color: theme.borderStrong),
                        borderRadius: radius,
                      ),
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.only(
                    right: item.memberCount > 2
                        ? Workspace.related
                        : Workspace.tight,
                  ),
                  child: ClipRRect(
                    borderRadius: radius,
                    child: cover != null && cover.isNotEmpty
                        ? TsundokuImage(
                            src: cover,
                            fit: BoxFit.cover,
                            cacheWidth: 384,
                            blurred: coverBlurred,
                            errorWidget: const Placeholder404(),
                          )
                        : const Placeholder404(),
                  ),
                ),
                // Keep the full blur target clear of both the score and the
                // count on narrow posters, even when its opacity is zero.
                if (rating != null && blurControl != null)
                  Positioned(
                    top: theme.target(context) + Workspace.related,
                    right: Workspace.field,
                    child: blurControl,
                  ),
                Positioned(
                  top: Workspace.tight,
                  left: Workspace.tight,
                  right: Workspace.field,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    spacing: Workspace.tight,
                    children: [
                      if (!props.selecting && rating != null)
                        Expanded(
                          child: SizedBox(
                            height: theme.target(context),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: MediaScoreBadge(score: rating),
                            ),
                          ),
                        ),
                      if (rating == null && blurControl != null) blurControl,
                      Tooltip(
                        message: count,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: Workspace.related,
                            vertical: Workspace.tight,
                          ),
                          decoration: BoxDecoration(
                            color: theme.bgCard,
                            borderRadius: radius,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            spacing: Workspace.tight,
                            children: [
                              Icon(
                                LucideIcons.layers,
                                size: Workspace.iconSmall,
                                color: theme.textPrimary,
                              ),
                              Text(item.memberCount.toString(), style: label),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            footer: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CardTitleBlock(
                  title: item.title,
                  subtitle: count,
                  deferTooltip: props.deferHover,
                ),
                if (props.showProgress)
                  CardProgressReadout((
                    label: total > 0
                        ? '$current / $total'
                        : current > 0
                        ? '$current'
                        : '',
                    current: current,
                    total: total,
                  )),
              ],
            ),
          ),
        ),
      ),
    );
    return Focus(
      canRequestFocus: false,
      onKeyEvent: (_, event) => handleMenuKey(_cardFocus, event),
      child: card,
    );
  }
}
