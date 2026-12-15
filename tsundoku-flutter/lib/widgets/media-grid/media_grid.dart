library;

import 'dart:async';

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
import '../media-card/card_types.dart';
import '../media-card/media_card.dart';
import 'animated_media_grid.dart';

int columnsForWidth(double viewportWidth) {
  if (viewportWidth < 640) return 2;
  if (viewportWidth < 1024) return 3;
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

  Widget _card(MediaItem item, Translations t, Locale locale, WidgetRef ref) {
    final timeHint = _timeHint(ref, item, t);
    final key = ValueKey<String>(item.id);

    final remove = onRemoveFromList;

    final card = MediaCard(
      key: remove == null ? key : null,
      props: MediaCardProps(
        item: item,
        timeHint: timeHint,
        showProgress: showProgress,
        deferHover: true,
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

    if (remove == null) return card;

    return Stack(
      key: key,
      clipBehavior: Clip.none,
      children: [
        card,
        Positioned(
          top: 8, // top-2
          right: 8, // right-2
          child: _RemoveFromListButton(
            semanticLabel: t.views.listRemoveItem,
            onPressed: () => unawaited(remove(item)),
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
    final columnsCount = columnsForWidth(MediaQuery.sizeOf(context).width);
    if (sections case final sections?) {
      // Keep the builder stable across scroll offsets, but replace it whenever
      // the parent supplies new callbacks, settings or localized labels.
      Widget buildCard(MediaItem item) => _card(item, t, locale, ref);

      slivers.add(
        SliverLayoutBuilder(
          builder: (context, constraints) => AnimatedMediaGrid(
            sections: sections,
            columns: columnsCount,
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
      // Clean placeholder: a quiet empty box holds the layout without pulsing
      // skeleton cards, which strobed on every category switch.
      slivers.add(
        const SliverToBoxAdapter(
          child: SizedBox(
            height: 240,
            key: ValueKey('grid-loading'),
          ), // min-h-60
        ),
      );
      slivers.add(
        SliverToBoxAdapter(
          // sr-only role="status"
          child: Semantics(
            liveRegion: true,
            child: Visibility(
              visible: false,
              maintainState: true,
              child: Text(t.common.loading),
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
            margin: const EdgeInsets.only(top: 16, bottom: 16),
            constraints: const BoxConstraints(minHeight: 288), // min-h-72
            decoration: BoxDecoration(
              color: const Color(0x0DF43F5E), // bg-rose-400/5
              borderRadius: BorderRadius.circular(8), // rounded-lg
            ),
            padding: const EdgeInsets.all(24), // p-6
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  // role="alert"
                  errorMessage(error!, locale),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14, // text-sm
                    color: Color(0xFFFECDD3), // text-rose-200
                  ),
                ),
                const SizedBox(height: 12), // gap-3
                Center(
                  child: _RetryButton(
                    label: t.common.retry,
                    onRetry: onRetry ?? () {},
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
            constraints: const BoxConstraints(minHeight: 288), // min-h-72
            decoration: BoxDecoration(
              color: TsundokuTheme.of(context).bgSurface, // bg-surface
              borderRadius: BorderRadius.circular(8), // rounded-lg
            ),
            padding: const EdgeInsets.all(24), // p-6
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 48, // h-12 w-12
                  height: 48,
                  decoration: BoxDecoration(
                    color: TsundokuTheme.of(context).bgCard, // bg-card
                    borderRadius: BorderRadius.circular(8), // rounded-lg
                  ),
                  child: Icon(
                    LucideIcons.inbox, // Inbox size={22}
                    size: 22,
                    color: Colors.white.withAlpha(120), // text-muted
                  ),
                ),
                const SizedBox(height: 12), // gap-3
                Text(
                  t.library.emptyTitle,
                  style: TextStyle(
                    fontWeight: FontWeight.w600, // font-semibold
                    color: TsundokuTheme.of(context).textPrimary, // text-ink
                  ),
                ),
                const SizedBox(height: 4), // mt-1
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 384), // max-w-sm
                  child: Text(
                    t.library.emptyHint,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14, // text-sm
                      color: Colors.white.withAlpha(120), // text-muted
                    ),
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

    slivers.add(
      SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columnsCount,
          crossAxisSpacing: rowGap,
          mainAxisSpacing: rowGap,
          childAspectRatio: 2 / 3,
        ),
        delegate: SliverChildBuilderDelegate(
          (context, index) => _card(items[index], t, locale, ref),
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
        ),
      ),
    );

    return SliverMainAxisGroup(slivers: slivers);
  }
}

class _RemoveFromListButton extends StatefulWidget {
  final String semanticLabel;
  final VoidCallback onPressed;

  const _RemoveFromListButton({
    required this.semanticLabel,
    required this.onPressed,
  });

  @override
  State<_RemoveFromListButton> createState() => _RemoveFromListButtonState();
}

class _RemoveFromListButtonState extends State<_RemoveFromListButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.semanticLabel, // title + aria-label
        child: GestureDetector(
          onTap: widget.onPressed,
          child: Container(
            width: 32, // h-8 w-8
            height: 32,
            padding: const EdgeInsets.all(8.5),
            decoration: BoxDecoration(
              color: _hovered
                  ? const Color(0xFFF43F5E) // hover:bg-rose-500
                  : const Color(0xBF000000), // bg-black/75
              borderRadius: BorderRadius.circular(8), // rounded-lg
              border: Border.all(
                color: Colors.white.withAlpha(26),
              ), // border-white/10
            ),
            child: const Icon(LucideIcons.x, size: 15, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

class _RetryButton extends StatefulWidget {
  final String label;
  final VoidCallback onRetry;

  const _RetryButton({required this.label, required this.onRetry});

  @override
  State<_RetryButton> createState() => _RetryButtonState();
}

class _RetryButtonState extends State<_RetryButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final th = TsundokuTheme.of(context);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onRetry,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 8,
          ), // px-4 py-2
          decoration: BoxDecoration(
            color: _hovered ? th.accentHover : th.accent, // bg-accent(-hover)
            borderRadius: BorderRadius.circular(6), // rounded-md
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                LucideIcons.rotateCw, // RefreshCw size={15}
                size: 15,
                color: Colors.white,
              ),
              const SizedBox(width: 8), // gap-2
              Text(
                widget.label,
                style: const TextStyle(
                  fontSize: 14, // text-sm
                  fontWeight: FontWeight.w500, // font-medium
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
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
