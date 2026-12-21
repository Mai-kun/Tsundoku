library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/i18n/index.dart';
import '../../../shared/theme/tsundoku_tokens.dart';
import '../../../shared/types/index.dart';
import '../../../shared/ui/panel.dart';

class MovieStatusSection extends ConsumerWidget {
  final MediaDetail media;
  final String statusLabel;
  final VoidCallback onEdit;
  final void Function(MediaStatus status)? onChangeStatus;

  const MovieStatusSection({
    super.key,
    required this.media,
    required this.statusLabel,
    required this.onEdit,
    this.onChangeStatus,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(tProvider);
    final th = TsundokuTheme.of(context);
    final movieStatus = t.mediaDetailUi.movieStatus;

    final duration = media.type == MediaType.movie
        ? (media.durationMinutes ?? 0)
        : 0;
    final hours = duration ~/ 60;
    final mins = duration % 60;
    final durationShort = duration > 0
        ? movieStatus.minutes(minutes: duration)
        : null;
    final durationLong = hours > 0
        ? movieStatus.approximateRuntime(hours: hours, minutes: mins)
        : null;

    final watchedOn = media.watchedOn;

    final isPlanned = media.status == MediaStatus.planned;
    final isCompleted = media.status == MediaStatus.completed;

    final text = Theme.of(context).textTheme;
    return TsundokuPanel(
      padding: EdgeInsets.all(th.padding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(movieStatus.heading, style: text.titleMedium),
                ),
              ),
              IconButton(
                tooltip: t.detailModal.edit,
                icon: const Icon(LucideIcons.pencil),
                onPressed: onEdit,
              ),
            ],
          ),
          if (durationShort != null) ...[
            const SizedBox(height: Workspace.related),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: Workspace.related,
              children: [
                Text(durationShort, style: text.titleLarge),
                if (durationLong != null)
                  Text(
                    '($durationLong)',
                    style: text.bodyMedium?.copyWith(color: th.textMuted),
                  ),
              ],
            ),
          ],
          const SizedBox(height: Workspace.inset),
          Wrap(
            spacing: Workspace.related,
            children: [
              Text(movieStatus.quickChange, style: text.labelLarge),
              if (!isPlanned && !isCompleted)
                Text(
                  statusLabel,
                  style: text.labelLarge?.copyWith(color: th.warning),
                ),
            ],
          ),
          const SizedBox(height: Workspace.related),
          Wrap(
            spacing: Workspace.related,
            runSpacing: Workspace.related,
            children: [
              ChoiceChip(
                label: Text(t.status.planned),
                selected: isPlanned,
                onSelected: onChangeStatus == null
                    ? null
                    : (_) => onChangeStatus?.call(MediaStatus.planned),
              ),
              ChoiceChip(
                label: Text(t.status.completed),
                selected: isCompleted,
                onSelected: onChangeStatus == null
                    ? null
                    : (_) => onChangeStatus?.call(MediaStatus.completed),
              ),
            ],
          ),
          if (watchedOn != null && watchedOn.isNotEmpty) ...[
            const SizedBox(height: Workspace.inset),
            Wrap(
              spacing: Workspace.related,
              children: [
                Text(
                  movieStatus.watchedOn,
                  style: text.bodyMedium?.copyWith(color: th.textMuted),
                ),
                Text(watchedOn, style: text.bodyMedium),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
