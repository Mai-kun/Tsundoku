library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../entities/media/model/time_budget.dart';
import '../../shared/api/api.dart';
import '../../shared/i18n/index.dart';
import '../../shared/theme/tsundoku_tokens.dart';
import '../../shared/types/enums.dart' show MediaStatus;
import '../../shared/types/models.dart';
import '../../shared/utils/ui_settings.dart';
import '../media-card/card_title_block.dart';
import '../media-card/card_types.dart';
import '../media-card/media_card.dart';
import 'animated_media_grid.dart';

int columnsForWidth(double viewportWidth) {
  if (viewportWidth < 640) return 2;
  if (viewportWidth < Workspace.desktop) return 3;
  if (viewportWidth < 1280) return 4;
  if (viewportWidth < 1536) return 5;
  return 6;
}

/// Retained for caller compatibility. SliverGrid virtualizes regardless of item count.
const int flatLimit = 15;

/// Renders the status groups or the ungrouped library as lazy slivers.
class MediaGrid extends ConsumerWidget {
  final List<MediaItem> items;
  final List<MediaGridSection>? sections;
  final Widget? emptyContent;
  final TimeBudgetMinutes? timeBudget;
  final CardTimeHint? Function(MediaItem item)? getTimeHint;
  final bool showProgress;
  final bool loading;
  final bool isInitialLoading;
  final Object? error;
  final VoidCallback? onRetry;
  final void Function(MediaItem item)? onOpen;
  final Future<void> Function(String id, int currentProgress)? onProgress;
  final VoidCallback? onProgressCommitted;
  final void Function(MediaItem item, MediaStatus newStatus)? onStatusChange;
  final Future<void> Function(MediaItem item)? onDelete;
  final void Function(MediaItem item)? onEdit;
  final ValueChanged<String>? onGroupCreated;
  final FutureOr<void> Function(MediaItem item, int newWatched)? onEpisodeStep;
  final Future<void> Function(MediaItem item)? onRemoveFromList;
  final Set<String> selectedIds;
  final ValueChanged<String>? onToggleSelection;

  /// Kept for compatibility because Flutter slivers already render lazily.
  final bool forceFlat;

  const MediaGrid({
    super.key,
    required this.items,
    this.sections,
    this.emptyContent,
    this.timeBudget,
    this.getTimeHint,
    this.showProgress = true,
    this.loading = false,
    this.isInitialLoading = false,
    this.error,
    this.onRetry,
    this.onOpen,
    this.onProgress,
    this.onProgressCommitted,
    this.onStatusChange,
    this.onDelete,
    this.onEdit,
    this.onGroupCreated,
    this.onEpisodeStep,
    this.onRemoveFromList,
    this.selectedIds = const {},
    this.onToggleSelection,
    this.forceFlat = false,
  });

  CardTimeHint? _timeHint(WidgetRef ref, MediaItem item, Translations t) {
    final hint = getTimeHint?.call(item);
    if (hint != null) return hint;
    final budget = timeBudget;
    if (budget == null) return null;
    final settings = ref.read(uiSettingsProvider);
    final res = evaluateTimeFit(
      item,
      budget,
      settings.bookPageMinutes,
      settings.mangaChapterMinutes,
      t: t,
    );
    return CardTimeHint(
      label: res.sessionLabel,
      canFinishNow: res.canFinishNow,
    );
  }

  Widget _card(
    BuildContext context,
    MediaItem item,
    Translations t,
    WidgetRef ref,
    double caption,
  ) {
    final timeHint = _timeHint(ref, item, t);
    final key = ValueKey<String>(item.id);

    final remove = onRemoveFromList;
    final toggle = onToggleSelection;

    final card = MediaCard(
      key: remove == null && toggle == null ? key : null,
      props: MediaCardProps(
        item: item,
        timeHint: timeHint,
        showProgress: showProgress,
        deferHover: true,
        selecting: toggle != null,
        onOpen: onOpen,
        onProgress: onProgress,
        onProgressCommitted: onProgressCommitted,
        onStatusChange: onStatusChange,
        onDelete: onDelete,
        onEdit: onEdit,
        onGroupCreated: onGroupCreated,
        onEpisodeStep: onEpisodeStep,
      ),
    );

    if (toggle != null) {
      return _SelectableCard(
        caption: caption,
        key: key,
        label: item.isGroup ? t.selectFlow.group(name: item.title) : item.title,
        selected: !item.isGroup && selectedIds.contains(item.id),
        onToggle: item.isGroup ? null : () => toggle(item.id),
        child: card,
      );
    }

    if (remove == null) return card;

    return Stack(
      key: key,
      fit: StackFit.expand,
      children: [
        card,
        Positioned(
          bottom: caption + Workspace.related,
          right: Workspace.related,
          child: Material(
            color: TsundokuTheme.of(context).bgCard,
            borderRadius: BorderRadius.circular(Workspace.radius),
            child: IconButton(
              tooltip: t.views.listRemoveItem,
              icon: Icon(
                LucideIcons.x,
                color: TsundokuTheme.of(context).danger,
              ),
              onPressed: () => unawaited(remove(item)),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final locale = ref.watch(i18nProvider);

    final slivers = <Widget>[];
    final th = TsundokuTheme.of(context);
    final gap = th.padding;
    final caption = cardCaptionHeight(context, progress: showProgress);
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final heading = math.max(
      math.max(th.target(context), th.rowHeight),
      Workspace.section * scale,
    );
    // Keep the user's column cap. A narrow panel or larger system text
    // can require fewer columns even on a wide host display.
    final requested = columnsForWidth(MediaQuery.sizeOf(context).width);
    int columns(double width) {
      final minimum =
          (Workspace.touch * 3 - Workspace.related) * math.max(1.0, scale);
      return math.max(
        1,
        math.min(requested, ((width + gap) / (minimum + gap)).floor()),
      );
    }

    if (sections case final sections?) {
      // Keep the builder stable across scroll offsets, but replace it whenever
      // the parent supplies new callbacks, settings or localized labels.
      Widget buildCard(MediaItem item) => _card(context, item, t, ref, caption);

      slivers.add(
        SliverLayoutBuilder(
          builder: (context, constraints) => AnimatedMediaGrid(
            sections: sections,
            columns: columns(constraints.crossAxisExtent),
            gap: gap,
            captionHeight: caption,
            headingHeight: heading,
            width: constraints.crossAxisExtent,
            windowStart: constraints.scrollOffset + constraints.cacheOrigin,
            windowEnd:
                constraints.scrollOffset +
                constraints.cacheOrigin +
                constraints.remainingCacheExtent,
            cardBuilder: buildCard,
          ),
        ),
      );
      if (sections.isNotEmpty) return SliverMainAxisGroup(slivers: slivers);
    }

    if ((loading || isInitialLoading) && items.isEmpty) {
      slivers.add(
        SliverToBoxAdapter(
          child: Semantics(
            liveRegion: true,
            child: Container(
              key: const ValueKey('grid-loading'),
              constraints: const BoxConstraints(minHeight: 240),
              alignment: Alignment.center,
              child: Text(
                t.common.loading,
                style: TextStyle(
                  color: TsundokuTheme.of(context).textSecondary,
                ),
              ),
            ),
          ),
        ),
      );
      return SliverMainAxisGroup(slivers: slivers);
    }

    if (error != null && items.isEmpty) {
      slivers.add(
        SliverToBoxAdapter(
          child: Container(
            padding: EdgeInsets.all(th.padding),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  // role="alert"
                  errorMessage(error!, locale),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: th.roles.error),
                ),
                SizedBox(height: th.gap),
                Center(
                  child: FilledButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(
                      LucideIcons.rotateCw,
                      size: Workspace.iconSmall,
                    ),
                    label: Text(t.common.retry),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      return SliverMainAxisGroup(slivers: slivers);
    }

    if (items.isEmpty && !loading && !isInitialLoading) {
      if (emptyContent case final content?) {
        return SliverMainAxisGroup(
          slivers: [
            ...slivers,
            SliverToBoxAdapter(child: content),
          ],
        );
      }
      slivers.add(
        SliverToBoxAdapter(
          child: Container(
            padding: EdgeInsets.all(th.padding),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  LucideIcons.inbox,
                  size: Workspace.iconLarge,
                  color: th.textMuted,
                ),
                SizedBox(height: th.gap),
                Text(
                  t.library.emptyTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: Workspace.tight),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 384), // max-w-sm
                  child: Text(
                    t.library.emptyHint,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(color: th.textMuted),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      return SliverMainAxisGroup(slivers: slivers);
    }

    Map<String, int>? indexById;

    final cards = SliverChildBuilderDelegate(
      (context, index) => _card(context, items[index], t, ref, caption),
      childCount: items.length,
      addAutomaticKeepAlives: false,
      addRepaintBoundaries: true,
      // Build ID->index map lazily on reconciliation so large 5000+ grids skip O(N) allocs per build.
      findChildIndexCallback: (key) {
        if (key is! ValueKey<String>) return null;
        indexById ??= <String, int>{
          for (var i = 0; i < items.length; i++) items[i].id: i,
        };
        return indexById![key.value];
      },
    );

    // A scroll offset change alone must not replace the child delegate.
    double? lastWidth;
    SliverGrid? grid;
    slivers.add(
      SliverLayoutBuilder(
        builder: (_, constraints) {
          final width = constraints.crossAxisExtent;
          if (width != lastWidth) {
            lastWidth = width;
            final count = columns(width);
            final cardWidth = (width - (count - 1) * gap) / count;
            grid = SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: count,
                crossAxisSpacing: gap,
                mainAxisSpacing: gap,
                mainAxisExtent: cardWidth * 1.5 + caption,
              ),
              delegate: cards,
            );
          }
          return grid!;
        },
      ),
    );

    return SliverMainAxisGroup(slivers: slivers);
  }
}

/// In selection mode the entire card is one checkbox. Keep card menus,
/// progress controls and detail links out of focus traversal as well.
class _SelectableCard extends StatefulWidget {
  const _SelectableCard({
    super.key,
    required this.label,
    required this.selected,
    required this.caption,
    required this.onToggle,
    required this.child,
  });

  final String label;
  final bool selected;
  final double caption;
  final VoidCallback? onToggle;
  final Widget child;

  @override
  State<_SelectableCard> createState() => _SelectableCardState();
}

class _SelectableCardState extends State<_SelectableCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    final onToggle = widget.onToggle;
    final selected = widget.selected;
    final enabled = onToggle != null;
    final radius = BorderRadius.circular(Workspace.radius);
    return Semantics(
      container: true,
      enabled: enabled,
      checked: enabled ? selected : null,
      label: widget.label,
      onTap: onToggle,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(
            child: ExcludeFocus(child: IgnorePointer(child: widget.child)),
          ),
          // Keep the focus stroke on the artwork. Captions and progress
          // reach both edges of the tile and remain part of the tap target.
          if (enabled && _focused)
            Positioned.fill(
              bottom: widget.caption,
              child: DecoratedBox(
                key: const ValueKey('poster-selection-ring'),
                decoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(
                    color: th.roles.ring,
                    width: Workspace.focusWidth,
                  ),
                ),
              ),
            ),
          Material(
            type: MaterialType.transparency,
            borderRadius: radius,
            child: InkWell(
              excludeFromSemantics: true,
              borderRadius: radius,
              onFocusChange: (value) => setState(() => _focused = value),
              // Ink paints over the poster and caption here. The theme's
              // opaque hover fill is intended for surfaces behind content.
              hoverColor: th.roles.focusOverlay,
              focusColor: Colors.transparent,
              onTap: onToggle,
              child: Container(
                padding: const EdgeInsets.all(Workspace.related),
                alignment: Alignment.topLeft,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: selected ? th.accent : th.bgSurface,
                    borderRadius: BorderRadius.circular(Workspace.radius),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(Workspace.related),
                    child: Icon(
                      !enabled
                          ? LucideIcons.lock
                          : selected
                          ? LucideIcons.squareCheck
                          : LucideIcons.square,
                      size: Workspace.icon,
                      color: selected ? th.roles.onAccent : th.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Wraps the grid slivers in a scroll view for standalone use.
class MediaGridView extends ConsumerWidget {
  final MediaGrid grid;

  const MediaGridView({super.key, required this.grid});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return CustomScrollView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      slivers: [grid.build(context, ref)],
    );
  }
}
