library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/index.dart';
import '../../../shared/ui/modal.dart';
import '../../../shared/ui/popover_menu.dart';
import '../../../shared/ui/tsundoku_image.dart';
import '../../../shared/ui/tsundoku_scroll.dart';
import '../detail_formatters.dart';
import '../detail_types.dart';

class RelatedPreviewModal extends ConsumerWidget {
  final RelatedEntry? item;
  final List<RatingBadge> badges;
  final bool loading;
  final bool adding;
  final MediaStatus status;
  final void Function(MediaStatus status) onStatusChange;
  final void Function(MediaStatus status)? onAdd;
  final VoidCallback onClose;

  const RelatedPreviewModal({
    super.key,
    required this.item,
    required this.badges,
    required this.loading,
    required this.adding,
    required this.status,
    required this.onStatusChange,
    required this.onAdd,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entry = item;
    if (entry == null) return const SizedBox.shrink();

    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);

    final statusOptions = <MediaStatus>[
      MediaStatus.planned,
      MediaStatus.inProgress,
      MediaStatus.completed,
      MediaStatus.onHold,
      MediaStatus.dropped,
    ];

    ({int value, String unit})? count;
    if (entry.episodes != null && entry.episodes! > 0) {
      count = (value: entry.episodes!, unit: t.searchModal.countUnits.anime);
    } else if (entry.chapters != null && entry.chapters! > 0) {
      count = (value: entry.chapters!, unit: t.searchModal.countUnits.manga);
    } else if (entry.volumes != null && entry.volumes! > 0) {
      count = (value: entry.volumes!, unit: t.searchModal.countUnits.manga);
    }

    final isMangaLike =
        entry.type == 'manga' ||
        entry.format == 'NOVEL' ||
        entry.format == 'MANGA';

    final text = Theme.of(context).textTheme;
    final poster = ClipRRect(
      borderRadius: BorderRadius.circular(Workspace.radius),
      child: ColoredBox(
        color: th.bgCanvas,
        child: entry.coverUrl?.isNotEmpty == true
            ? TsundokuImage(
                imageUrl: entry.coverUrl,
                fit: BoxFit.cover,
                errorWidget: Center(
                  child: Icon(LucideIcons.image, color: th.textMuted),
                ),
              )
            : Center(child: Icon(LucideIcons.image, color: th.textMuted)),
      ),
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Workspace.related,
      children: [
        Text(entry.title, style: text.titleLarge),
        if (entry.originalTitle != null)
          Text(
            entry.originalTitle!,
            style: text.bodyMedium?.copyWith(color: th.textMuted),
          ),
        if (entry.relationType != null)
          Text(entry.relationType!, style: text.labelMedium),
        if (badges.isNotEmpty)
          Wrap(
            spacing: Workspace.field,
            runSpacing: Workspace.tight,
            children: [
              for (final r in badges)
                Wrap(
                  spacing: Workspace.tight,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('${r.source}:', style: text.bodySmall),
                    if (r.score != null && r.score! > 0) ...[
                      Icon(
                        LucideIcons.star,
                        size: Workspace.iconSmall,
                        color: th.warning,
                      ),
                      Text(r.score!.toStringAsFixed(1), style: text.labelLarge),
                    ] else if (loading)
                      const SizedBox.square(
                        dimension: Workspace.iconSmall,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      Text('—', style: text.bodySmall),
                  ],
                ),
            ],
          )
        else
          Text(t.detail.previewModal.noRatings, style: text.bodySmall),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _factRow(t, th, 'detail.previewModal.year', entry.year?.toString()),
            if (isMangaLike)
              _factRow(t, th, 'detail.previewModal.author', entry.author)
            else
              _factRow(t, th, 'detail.previewModal.studio', entry.studio),
            _factRow(
              t,
              th,
              'detail.previewModal.count',
              count == null ? null : '${count.value} ${count.unit}',
            ),
          ],
        ),
        if (onAdd != null) ...[
          Text(
            t.detail.previewModal.initialStatusLabel,
            style: text.labelMedium,
          ),
          TsundokuSelect<MediaStatus>(
            id: 'preview-status',
            options: [
              for (final opt in statusOptions)
                PopoverOption(value: opt, label: statusLabel(opt, t)),
            ],
            value: status,
            onChange: onStatusChange,
            label: t.detail.previewModal.initialStatus,
          ),
          FilledButton.icon(
            onPressed: adding ? null : () => onAdd!(status),
            icon: adding
                ? const SizedBox.square(
                    dimension: Workspace.iconSmall,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(LucideIcons.plus, size: Workspace.iconSmall),
            label: Text(
              adding
                  ? t.detail.previewModal.addingToLibrary
                  : t.detail.previewModal.addToLibrary,
            ),
          ),
        ],
      ],
    );
    return TsundokuModal(
      isOpen: true,
      onClose: onClose,
      size: ModalSize.md,
      contentPadding: const EdgeInsets.all(Workspace.inset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: Workspace.related,
            children: [
              Expanded(
                child: Wrap(
                  spacing: Workspace.related,
                  runSpacing: Workspace.tight,
                  children: [
                    Text(
                      formatMediaDisplayType(entry.type, entry.format, t),
                      style: text.labelMedium,
                    ),
                    Text(
                      t.mediaDetailUi.aniListName,
                      style: text.labelMedium?.copyWith(color: th.textMuted),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: t.detail.relatedPreview.close,
                icon: const Icon(LucideIcons.x, size: Workspace.icon),
                onPressed: onClose,
              ),
            ],
          ),
          const SizedBox(height: Workspace.related),
          Flexible(
            child: TsundokuSmoothScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LayoutBuilder(
                    builder: (context, bounds) {
                      // Reserve enough line length for the status selector and enlarged labels.
                      if (bounds.maxWidth <
                          160 +
                              Workspace.group +
                              20 * MediaQuery.textScalerOf(context).scale(14)) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: Workspace.inset,
                          children: [
                            Center(
                              child: SizedBox(
                                width: 96,
                                height: 144,
                                child: poster,
                              ),
                            ),
                            details,
                          ],
                        );
                      }
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: Workspace.group,
                        children: [
                          SizedBox(width: 160, height: 240, child: poster),
                          Expanded(child: details),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: Workspace.group),
                  Text(
                    t.detail.previewModal.description,
                    style: text.titleSmall,
                  ),
                  const SizedBox(height: Workspace.related),
                  Text(
                    entry.description?.isNotEmpty == true
                        ? entry.description!
                        : t.detail.previewModal.noDescription,
                    style: text.bodyMedium?.copyWith(color: th.textMuted),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _factRow(
    Translations t,
    TsundokuTheme th,
    String labelKey,
    String? value,
  ) {
    return Wrap(
      spacing: Workspace.related,
      children: [
        Text(
          '${t[labelKey] as String}:',
          style: TextStyle(color: th.textMuted),
        ),
        Text(value ?? t.detail.previewModal.noData),
      ],
    );
  }
}
