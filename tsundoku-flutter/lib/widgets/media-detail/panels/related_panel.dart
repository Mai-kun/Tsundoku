library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../entities/media/ui/media_status_badge.dart';
import '../../../shared/api/api.dart' show errorMessage;
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/index.dart';
import '../../../shared/ui/tsundoku_image.dart';
import '../detail_formatters.dart';
import '../detail_types.dart';
import '../relation_load_button.dart';


class RelatedPanel extends ConsumerStatefulWidget {
  final MediaItem media;
  final List<RelatedEntry> related;
  final bool loading;
  final Object? error;
  final RelatedViewMode viewMode;
  final List<RelationGroup> groups;
  final List<TimelineEntry> timeline;
  final VoidCallback onRetry;
  final void Function(RelatedViewMode mode) onSelectViewMode;

  final void Function(RelatedEntry entry) onOpen;

  /// Forcing a load bypasses the 30-day cache.
  final void Function(String source, {bool force}) onLoadFrom;

  const RelatedPanel({
    super.key,
    required this.media,
    this.related = const [],
    this.loading = false,
    this.error,
    this.viewMode = RelatedViewMode.grouped,
    this.groups = const [],
    this.timeline = const [],
    required this.onRetry,
    required this.onSelectViewMode,
    required this.onOpen,
    required this.onLoadFrom,
  });

  @override
  ConsumerState<RelatedPanel> createState() => _RelatedPanelState();
}

class _RelatedPanelState extends ConsumerState<RelatedPanel> {
  @override
  Widget build(BuildContext context) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);

    final views = <({RelatedViewMode mode, String title, IconData icon})>[
      (
        mode: RelatedViewMode.grouped,
        title: t.detail.viewGrouped,
        icon: LucideIcons.layers,
      ),
      (
        mode: RelatedViewMode.timeline,
        title: t.detail.viewTimeline,
        icon: LucideIcons.gitBranch,
      ),
      (
        mode: RelatedViewMode.grid,
        title: t.detail.viewGrid,
        icon: LucideIcons.layoutGrid,
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
                  Text(
                    t.detail.relatedTitle.toUpperCase(),
                    style: TextStyle(
                      fontSize: 14, // text-sm
                      fontWeight: FontWeight.w700, // font-bold
                      letterSpacing: 0.6, // tracking-wider
                      color: th.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    t.detail.relatedSubtitle,
                    style: TextStyle(
                      fontSize: 12, // text-xs
                      color: th.textMuted, // text-muted
                    ),
                  ),
                  if (widget.related.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 12), // mt-3
                      child: RelationLoadButton(
                        media: widget.media,
                        loading: widget.loading,
                        kind: 'related',
                        currentSource: widget.media is MediaDetail
                            ? (widget.media as MediaDetail).relatedSource
                            : null,
                        onLoad: (source, {force = false}) =>
                            widget.onLoadFrom(source, force: force),
                      ),
                    ),
            if(widget.related.isNotEmpty) Wrap(spacing:Workspace.related,runSpacing:Workspace.related,children:[
            for(final view in views)
              IconButton.filledTonal(tooltip:view.title,isSelected:widget.viewMode==view.mode,
                icon:Icon(view.icon),onPressed:()=>widget.onSelectViewMode(view.mode)),
          ]),
        const SizedBox(height: 24), // space-y-6
        if (widget.loading)
          _loadingGrid(th)
        else if (widget.error != null)
          _errorBlock(t, th)
        else if (widget.related.isEmpty)
          _emptyBlock(t, th)
        else if (widget.viewMode == RelatedViewMode.grouped)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final group in widget.groups)
                Padding(
                  padding: const EdgeInsets.only(bottom: 32), // space-y-8
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.only(bottom: 10), // pb-2.5
                        margin: const EdgeInsets.only(bottom: 12), // space-y-3
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(color: th.borderSubtle),
                          ),
                        ),
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                group.title,
                                style: TextStyle(
                                  fontSize: 18, // sm:text-lg
                                  fontWeight: FontWeight.w700, // font-bold
                                  letterSpacing: -0.25, // tracking-tight
                                  color: th.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10), // gap-2.5
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 2,
                              ), // px-2.5 py-0.5
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                color: th.bgHover,
                              ),
                              child: Text(
                                '${group.items.length}',
                                style: TextStyle(
                                  fontSize: 12, // text-xs
                                  fontWeight: FontWeight.w700, // font-bold
                                  color: th.textMuted, // text-muted
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _cardGrid(context, group.items, th),
                    ],
                  ),
                ),
            ],
          )
        else if (widget.viewMode == RelatedViewMode.timeline)
          Column(
            children: [
              for (final item in widget.timeline)
                _TimelineRow(
                  item: item,
                  th: th,
                  t: t,
                  onOpen: () {
                    if (item.isCurrent || item.rawItem == null) return;
                    widget.onOpen(item.rawItem!);
                  },
                ),
            ],
          )
        else
          _cardGrid(context, widget.related, th),
      ],
    );
  }

  Widget _responsiveGrid(
    BuildContext context,
    List<Widget> Function(double cardWidth) buildItems,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final screenWidth = MediaQuery.sizeOf(context).width;
        final availableWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : screenWidth;
        final columns = screenWidth >= 1280
            ? 5
            : screenWidth >= 960
            ? 4
            : screenWidth >= 640
            ? 3
            : 2;
        const gap = 12.0; // gap-3
        final cardWidth = ((availableWidth - gap * (columns - 1)) / columns)
            .clamp(120.0, double.infinity)
            .floorToDouble();

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: buildItems(cardWidth),
        );
      },
    );
  }

  Widget _cardGrid(
    BuildContext context,
    List<RelatedEntry> entries,
    TsundokuTheme th,
  ) {
    return _responsiveGrid(
      context,
      (cardWidth) => [
        for (final rel in entries)
          SizedBox(
            width: cardWidth,
            child: _RelatedCard(
              rel: rel,
              th: th,
              onOpen: () => widget.onOpen(rel),
            ),
          ),
      ],
    );
  }

  Widget _loadingGrid(TsundokuTheme th) {
    return _responsiveGrid(
      context,
      (cardWidth) => [
        for (var idx = 0; idx < 5; idx++)
          SizedBox(
            width: cardWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12), // rounded-xl
                    color: th.bgSurface, // panel-line
                  ),
                  child: const AspectRatio(aspectRatio: 2 / 3),
                ),
                const SizedBox(height: 8), // space-y-2
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: 0.75, // w-3/4
                  child: Container(
                    height: 12, // h-3
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      color: th.bgSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _errorBlock(Translations t, TsundokuTheme th) {
    final locale = ref.read(i18nProvider);
    return Container(
      padding: const EdgeInsets.all(Workspace.inset), // p-5
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12), // rounded-xl
        border: Border.all(
          color: th.danger,
        ),
        color: th.bgSurface,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: true, // role="alert"
            child: Text(
              errorMessage(widget.error!, locale),
              style: TextStyle(
                fontSize: 14, // text-sm
                color: th.danger,
              ),
            ),
          ),
          const SizedBox(height: 12), // gap-3
          OutlinedButton(onPressed:widget.onRetry,child:Text(t.mediaDetailUi.relations.retry)),
        ],
      ),
    );
  }

  Widget _emptyBlock(Translations t, TsundokuTheme th) {
    return Container(
      padding: const EdgeInsets.all(32), // p-8
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12), // rounded-xl
        color: th.bgSurface, // panel-line
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            t.detail.relatedEmpty,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14, // text-sm
              fontWeight: FontWeight.w500, // font-medium
              color: th.textPrimary,
            ),
          ),
          const SizedBox(height: 4), // space-y-1
          Text(
            t.mediaDetailUi.relations.loadHint,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12, // text-xs
              color: th.textMuted, // text-muted
            ),
          ),
          const SizedBox(height: 16), // gap-4
          RelationLoadButton(
            media: widget.media,
            loading: widget.loading,
            kind: 'related',
            currentSource: widget.media is MediaDetail
                ? (widget.media as MediaDetail).relatedSource
                : null,
            onLoad: (source, {force = false}) =>
                widget.onLoadFrom(source, force: force),
          ),
        ],
      ),
    );
  }
}

class _RelatedCard extends ConsumerWidget {
  final RelatedEntry rel;
  final TsundokuTheme th;
  final VoidCallback onOpen;

  const _RelatedCard({
    required this.rel,
    required this.th,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final th = this.th;
    final t = ref.watch(tProvider);
    return GestureDetector(
      onTap: onOpen,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12), // rounded-xl
          border: Border.all(color: th.borderSubtle),
          color: th.bgOverlay,
        ),
        child: AspectRatio(
          aspectRatio: 2 / 3, // aspect-[2/3]
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (rel.coverUrl != null && rel.coverUrl!.isNotEmpty)
                TsundokuImage(imageUrl: rel.coverUrl, fit: BoxFit.cover)
              else
                Container(
                  color: th.bgSurface, // color-field
                  child: Center(
                    child: Icon(
                      LucideIcons.image,
                      size: 32,
                      color: th.textMuted,
                    ),
                  ),
                ),
              if (rel.localItem != null)
                Positioned(
                  top: 10, // top-2.5
                  left: 10,
                  child: Row(
                    children: [
                      MediaStatusBadge(
                        id: 'related-status-${rel.id}',
                        status: rel.localItem!.status,
                        onSelect: (_) => onOpen(),
                      ),
                      if (rel.localItem!.score != null &&
                          rel.localItem!.score! > 0)
                        Transform.translate(
                          offset: const Offset(-8, 0), // -ml-2 (#27)
                          child: Tooltip(
                            message: '${rel.localItem!.score}',
                            child: Container(
                              width: 28, // h-7 w-7
                              height: 28,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: th.accent, // score-bg
                                border: Border.all(
                                  color: th.borderStrong,
                                ),
                              ),
                              child: Center(
                                child: Text(
                                  '${rel.localItem!.score}',
                                  style: TextStyle(
                                    fontSize: 12, // text-xs
                                    fontWeight: FontWeight.w900, // font-black
                                    color: th.roles.onAccent,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              Align(
                alignment: Alignment.bottomCenter,
                child: Container(
                  padding:const EdgeInsets.all(Workspace.related),
                  color:th.bgSurface,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        rel.title,
                        maxLines: 2, // line-clamp-2
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14, // text-sm
                          height: 1.375, // leading-snug
                          fontWeight: FontWeight.w700, // font-bold
                          color: th.textPrimary,
                        ),
                      ),
                      const SizedBox(height: Workspace.related), // mt-1.5
                      Row(
                        children: [
                          if (rel.relationType != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ), // px-2 py-0.5
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: th.textMuted,
                                ), // border-accent/40
                                color: th.borderStrong, // bg-accent/25
                              ),
                              child: Text(
                                rel.relationType!,
                                style: TextStyle(
                                  fontSize: 11, // text-[11px]
                                  fontWeight: FontWeight.w600, // font-semibold
                                  color: th.roles.link,
                                ),
                              ),
                            )
                          else
                            Text(
                              formatMediaDisplayType(rel.type, rel.format, t),
                              style: TextStyle(
                                fontSize: 11, // text-[11px]
                                color: th.textPrimary,
                              ),
                            ),
                          const Spacer(),
                          if (rel.year != null)
                            Text(
                              '${rel.year}',
                              style: TextStyle(
                                fontSize: 11, // text-[11px]
                                fontWeight: FontWeight.w500, // font-medium
                                color: th.textPrimary,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  final TimelineEntry item;
  final TsundokuTheme th;
  final Translations t;
  final VoidCallback onOpen;

  const _TimelineRow({
    required this.item,
    required this.th,
    required this.t,
    required this.onOpen,
  });

  Color relatedStatusColor(MediaStatus status) {
    final colors = relatedStatusColors(status);
    return colors.background;
  }

  @override
  Widget build(BuildContext context) {
    final isCurrent = item.isCurrent;
    final hasLocal = item.localItem != null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16), // space-y-4
      child: Row(
        children: [
          Container(
            width: 24, // h-6 w-6
            height: 24,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                width: 2,
                color: isCurrent
                    ? th
                          .accent // border-accent
                    : hasLocal
                    ? th.success
                    : th.borderStrong,
              ),
              color: th.bgSurface, // color-field
            ),
            child: Center(
              child: isCurrent
                  ? Container(
                      width: 8, // h-2 w-2
                      height: 8,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: th.textPrimary,
                      ),
                    )
                  : hasLocal
                  ? Icon(
                      LucideIcons.check,
                      size: 12,
                      color: th.success,
                    ) // emerald-400
                  : Container(
                      width: 6, // h-1.5 w-1.5
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: th.textMuted,
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 16), // gap-4
          Expanded(
            child: GestureDetector(
              onTap: onOpen,
              child: Container(
                padding: const EdgeInsets.all(10), // p-2.5
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12), // rounded-xl
                  border: Border.all(
                    color: isCurrent
                        ? th.accent.withAlpha(153) // border-accent/60
                        : th.borderSubtle,
                  ),
                  color: isCurrent
                      ? th.accent.withAlpha(26) // bg-accent/10
                      : th.bgSurface, // panel-line
                ),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 64,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8), // rounded-lg
                        color: th.bgSurface, // color-field
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: item.coverUrl != null && item.coverUrl!.isNotEmpty
                          ? Stack(
                              fit: StackFit.expand,
                              children: [
                                TsundokuImage(
                                  imageUrl: item.coverUrl,
                                  fit: BoxFit.cover,
                                ),
                                if (hasLocal)
                                  Positioned(
                                    top: 4, // top-1
                                    left: 4,
                                    child: Container(
                                      width: 16, // h-4 w-4
                                      height: 16,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: relatedStatusColor(
                                          item.localItem!.status,
                                        ),
                                      ),
                                      child:
                                          item.localItem!.status ==
                                              MediaStatus.completed
                                          ? Icon(
                                              LucideIcons.check,
                                              size: 8,
                                              color: th.textPrimary,
                                            )
                                          : null,
                                    ),
                                  ),
                              ],
                            )
                          : Center(
                              child: Icon(
                                LucideIcons.image,
                                size: 18,
                                color: th.textMuted,
                              ),
                            ),
                    ),
                    const SizedBox(width: 14), // gap-3.5
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8, // gap-2
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (item.year != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ), // px-1.5 py-0.5
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(4),
                                    color: th.bgHover,
                                  ),
                                  child: Text(
                                    '${item.year}',
                                    style: TextStyle(
                                      fontSize: 11, // text-[11px]
                                      fontWeight: FontWeight.w700, // font-bold
                                      color: th.roles.link,
                                    ),
                                  ),
                                ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(4),
                                  color: isCurrent
                                      ? th
                                            .accent // bg-accent
                                      : th.bgHover,
                                  border: isCurrent
                                      ? null
                                      : Border.all(
                                          color: th.bgHover,
                                        ),
                                ),
                                child: Text(
                                  item.relationType,
                                  style: TextStyle(
                                    fontSize: 10, // text-[10px]
                                    fontWeight:
                                        FontWeight.w600, // font-semibold
                                    color: isCurrent
                                        ? th.roles.onAccent
                                        : th.textPrimary, // slate-300
                                  ),
                                ),
                              ),
                              Text(
                                item.formatDisplay,
                                style: TextStyle(
                                  fontSize: 11, // text-[11px]
                                  color: th.textMuted, // text-muted
                                ),
                              ),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 4), // mt-1
                            child: Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14, // text-sm
                                fontWeight: FontWeight.w700, // font-bold
                                color: isCurrent
                                    ? th
                                          .accentSoft
                                    : th.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(right: 8), // pr-2
                      child: item.localItem?.score != null
                          ? Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 2,
                              ), // px-2.5 py-0.5
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(
                                  999,
                                ), // rounded-full
                                border: Border.all(
                                  color: th.borderStrong,
                                ),
                                color: th.accent, // score-bg
                              ),
                              child: Text(
                                '${item.localItem!.score}',
                                style: TextStyle(
                                  fontSize: 12, // text-xs
                                  fontWeight: FontWeight.w900, // font-black
                                  color: th.roles.onAccent,
                                ),
                              ),
                            )
                          : (!hasLocal && !isCurrent)
                          ? Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ), // px-2.5 py-1
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(
                                  6,
                                ),
                                border: Border.all(
                                  color: th.bgHover,
                                ),
                                color: th.bgHover,
                              ),
                              child: Text(
                                t.detail.overviewBadge,
                                style: TextStyle(
                                  fontSize: 12, // text-xs
                                  fontWeight: FontWeight.w500, // font-medium
                                  color: th.textPrimary, // slate-300
                                ),
                              ),
                            )
                          : null,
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
