library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../entities/media/ui/media_status_badge.dart';
import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/index.dart';
import '../../../shared/ui/tsundoku_image.dart';
import '../detail_formatters.dart';
import '../detail_types.dart';
import '../relation_grid.dart';
import '../relation_load_button.dart';
import '../relation_section.dart';

class RelatedPanel extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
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

    return RelationSection(
      title: t.detail.relatedTitle,
      viewModes: related.isEmpty
          ? null
          : Wrap(
              spacing: Workspace.related,
              runSpacing: Workspace.related,
              children: [
                for (final view in views)
                  IconButton.filledTonal(
                    tooltip: view.title,
                    isSelected: viewMode == view.mode,
                    icon: Icon(view.icon),
                    onPressed: () => onSelectViewMode(view.mode),
                  ),
              ],
            ),
      controls: RelationLoadButton(
        key: ValueKey(media.id),
        media: media,
        loading: loading,
        kind: 'related',
        empty: related.isEmpty,
        error: error,
        onRetry: onRetry,
        currentSource: media is MediaDetail
            ? (media as MediaDetail).relatedSource
            : null,
        onLoad: onLoadFrom,
      ),
      results: related.isEmpty ? null : _results(context, t, th),
    );
  }

  Widget _results(BuildContext context, Translations t, TsundokuTheme th) {
    if (viewMode == RelatedViewMode.grouped && groups.isNotEmpty) {
      return Column(
        spacing: Workspace.inset,
        children: [
          for (final group in groups)
            Column(
              spacing: Workspace.related,
              children: [
                Row(
                  spacing: Workspace.related,
                  children: [
                    Flexible(
                      child: Text(
                        group.title,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    Text(
                      '${group.items.length}',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: th.textMuted),
                    ),
                  ],
                ),
                _cardGrid(context, group.items, t, th),
              ],
            ),
        ],
      );
    }
    if (viewMode == RelatedViewMode.timeline && timeline.isNotEmpty) {
      return Column(
        children: [
          for (final item in timeline)
            _TimelineRow(
              item: item,
              th: th,
              t: t,
              onOpen: () {
                if (item.isCurrent || item.rawItem == null) return;
                onOpen(item.rawItem!);
              },
            ),
        ],
      );
    }
    return _cardGrid(context, related, t, th);
  }

  Widget _cardGrid(
    BuildContext context,
    List<RelatedEntry> entries,
    Translations t,
    TsundokuTheme th,
  ) {
    return RelationGrid(
      children: [
        for (final rel in entries)
          RelationCard(
            title: rel.title,
            cover: rel.coverUrl,
            onOpen: () => onOpen(rel),
            subtitle:
                rel.relationType ??
                formatMediaDisplayType(rel.type, rel.format, t),
            trailing: rel.year == null
                ? null
                : Text(
                    '${rel.year}',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: th.textMuted),
                  ),
            badges: rel.localItem == null
                ? null
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: Workspace.tight,
                    children: [
                      MediaStatusBadge(
                        id: 'related-status-${rel.id}',
                        status: rel.localItem!.status,
                        onSelect: (_) => onOpen(rel),
                      ),
                      if ((rel.localItem!.score ?? 0) > 0)
                        CircleAvatar(
                          radius: Workspace.field,
                          backgroundColor: th.accent,
                          child: Text(
                            '${rel.localItem!.score}',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: th.roles.onAccent),
                          ),
                        ),
                    ],
                  ),
          ),
      ],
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

  Widget _statusMarker(MediaStatus status) {
    final (icon, ink) = mediaStatusMark(status, th);
    return DecoratedBox(
      decoration: BoxDecoration(color: th.roles.card, shape: BoxShape.circle),
      child: Padding(
        padding: const EdgeInsets.all(Workspace.tight),
        child: Icon(
          icon,
          color: ink,
          size: Workspace.iconSmall,
          semanticLabel: statusLabel(status, t),
        ),
      ),
    );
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
              color: isCurrent ? th.roles.selected : th.bgHover,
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
            child: InkWell(
              borderRadius: BorderRadius.circular(Workspace.panelRadius),
              onTap: isCurrent || item.rawItem == null ? null : onOpen,
              child: Ink(
                padding: const EdgeInsets.all(Workspace.field),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12), // rounded-xl
                  color: isCurrent ? th.roles.selected : th.bgSurface,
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
                                    child: _statusMarker(
                                      item.localItem!.status,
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
                    const SizedBox(width: Workspace.field),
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
                                  color: isCurrent ? th.bgSurface : th.bgHover,
                                ),
                                child: Text(
                                  item.relationType,
                                  style: TextStyle(
                                    fontSize: 10, // text-[10px]
                                    fontWeight:
                                        FontWeight.w600, // font-semibold
                                    color: th.textPrimary,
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
                                    ? th.accentSoft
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
                                borderRadius: BorderRadius.circular(6),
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
