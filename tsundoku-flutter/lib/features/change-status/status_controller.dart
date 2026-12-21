/// 1:1 port of `mediatracker-ui/src/features/change-status/statusController.svelte.ts`.
///
/// Optimistic status switch: the badge flips immediately and rolls back only
/// if the server rejects it. The single automatic progress rule (rule 2) is
/// applied optimistically too: leaving "Completed" resets the progress,
/// mirroring the server's ChangeStatus so a refetch or an F5 shows exactly the
/// same numbers.
///
/// Callbacks receive a new media item; a failed write restores the previous item.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../entities/media/model/progress_rules.dart';
import '../../shared/api/api.dart';
import '../../shared/api/server_session.dart';
import '../../shared/i18n/index.dart';
import '../../shared/types/enums.dart';
import '../../shared/types/models.dart';
import '../../shared/ui/confirm_dialog.dart';
import '../drop-reason/drop_reason_prompt.dart';
import '../prefetch-details/media_detail_prefetch.dart';
import '../update-progress/optimistic_progress.dart';
import '../update-progress/series_progress_controller.dart';

typedef OnStatusChanged = void Function(MediaItem item, MediaStatus newStatus);

class CardStatusOptions {
  final MediaItem Function() getItem;
  final OnStatusChanged? Function()? getOnStatusChange;
  final void Function() Function() getOnProgressCommitted;
  final ProviderContainer ref;

  const CardStatusOptions({
    required this.getItem,
    required this.getOnStatusChange,
    required this.getOnProgressCommitted,
    required this.ref,
  });
}

class CardStatusState {
  final Future<void> Function(MediaStatus newStatus) changeStatus;

  const CardStatusState({required this.changeStatus});
}

/// Manual status changes that apply the server's Completed reset require a
/// fresh decision for this title. Automatic progress promotions use their own
/// Undo and Keep Status flow.
Future<bool> confirmProgressReset(
  ProviderContainer container,
  MediaItem item,
  MediaStatus next,
) async {
  if (item.status != MediaStatus.completed ||
      next == MediaStatus.completed ||
      item.type == MediaType.movie) {
    return true;
  }
  final t = container.read(tProvider);
  final progress = [
    if ((item.currentPage ?? 0) > 0)
      t.detail.factsPages(count: item.currentPage!),
    if ((item.currentChapter ?? 0) > 0)
      t.detail.factsChapters(count: item.currentChapter!),
    if ((item.currentVolume ?? 0) > 0)
      t.detail.factsVolumes(count: item.currentVolume!),
    if ((item.hoursPlayed ?? 0) > 0)
      t.progress.durationH(hours: item.hoursPlayed!),
    // Season statuses are reset even if no episode is currently watched.
    if (item.type == MediaType.tvshow)
      t.detail.factsEpisodes(count: item.totalEpisodesWatched ?? 0),
  ];
  if (progress.isEmpty) return true;
  if (container.read(confirmDialogProvider).current != null) return false;
  return container
      .read(confirmDialogProvider.notifier)
      .request(
        ConfirmRequest(
          key: 'reset-completed-progress',
          title: t.detail.confirmProgressReset(title: item.title),
          description: t.detail.progressResetWarning(
            progress: progress.join(', '),
          ),
          danger: true,
          allowRemember: false,
        ),
      );
}

CardStatusState createCardStatus(CardStatusOptions options) {
  final ref = options.ref;
  final optimistic = ref.read(optimisticProgressProvider.notifier);
  final serverRevision = ref.read(serverDataRevisionProvider);
  bool isCurrent() =>
      optimistic.isActive &&
      serverRevision == ref.read(serverDataRevisionProvider);

  Future<void> changeStatus(MediaStatus newStatus) async {
    if (!isCurrent()) return;
    final item = options.getItem();
    bool ownsItem() {
      if (!isCurrent()) return false;
      final current = options.getItem();
      return current.id == item.id && current.cycleToken == item.cycleToken;
    }

    final prevItem = item;
    final prevStatus = item.status;
    final leavesCompleted =
        prevStatus == MediaStatus.completed &&
        newStatus != MediaStatus.completed;
    if (leavesCompleted && item.type != MediaType.movie) {
      final confirmed = await confirmProgressReset(ref, item, newStatus);
      if (!confirmed || !ownsItem()) return;
    }
    final progressBeforeReset = leavesCompleted ? readCardProgress(item) : null;
    var current = item.copyWithFields(status: newStatus);
    if (newStatus != MediaStatus.dropped) {
      current = current.clearDropReasons();
    }
    if (leavesCompleted) {
      // Rule 2: leaving Completed is the only status change that resets
      // progress.
      current = writeCardProgress(current, 0);
      updateCachedDetailProgressRef(
        ref,
        item.id,
        0,
        cycleToken: item.cycleToken,
      );
    }
    options.getOnStatusChange?.call()?.call(current, newStatus);
    try {
      if (item.type == MediaType.tvshow) {
        await ref
            .read(seriesProgressControllerProvider)
            .changeSeriesStatus(
              item.id,
              newStatus,
              cycleToken: item.cycleToken,
            );
      } else {
        await ref
            .read(apiClientProvider)
            .updateStatus(item.id, newStatus, cycleToken: item.cycleToken);
      }
      if (!ownsItem()) return;
      options.getOnProgressCommitted()();
      if (newStatus == MediaStatus.dropped) {
        ref
            .read(dropPromptStateProvider.notifier)
            .open(
              DropPromptTarget(
                id: current.id,
                cycleToken: current.cycleToken,
                title: current.title,
                type: current.type.wire,
                isAnime: current.isAnime,
                dropReason: current.dropReason,
                dropNotes: current.dropNotes,
                onSaved: (reason, notes) {
                  if (!ownsItem()) return;
                  final saved = current.copyWithFields(
                    dropReason: reason,
                    dropNotes: notes,
                  );
                  options.getOnStatusChange?.call()?.call(saved, newStatus);
                },
              ),
            );
      }
    } catch (error) {
      if (!ownsItem()) return;
      // Restore status, progress, and drop information from the original item.
      var restored = prevItem;
      if (progressBeforeReset != null) {
        // The reset never happened server-side: restore the old progress.
        restored = writeCardProgress(restored, progressBeforeReset);
        updateCachedDetailProgressRef(
          ref,
          item.id,
          progressBeforeReset,
          cycleToken: item.cycleToken,
        );
      }
      options.getOnStatusChange?.call()?.call(restored, prevStatus);
    }
  }

  return CardStatusState(changeStatus: changeStatus);
}
