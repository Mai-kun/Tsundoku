library;

import 'dart:async';

import '../../shared/types/enums.dart';
import '../../shared/types/models.dart';

class CardTimeHint {
  final String label;
  final bool canFinishNow;

  const CardTimeHint({required this.label, required this.canFinishNow});
}

/// Every specialised card accepts the same callbacks, so MediaCard can spread
/// them.
class MediaCardProps {
  final MediaItem item;
  final CardTimeHint? timeHint;
  final bool showProgress;
  final bool deferHover;
  final bool selecting;
  final void Function(MediaItem item)? onOpen;
  final Future<void> Function(String id, int currentProgress)? onProgress;
  final void Function()? onProgressCommitted;
  final void Function(MediaItem item, MediaStatus newStatus)? onStatusChange;
  final Future<void> Function(MediaItem item)? onDelete;
  final void Function(MediaItem item)? onEdit;
  final void Function(String franchiseId)? onGroupCreated;

  /// Callbacks may be synchronous or asynchronous.
  final FutureOr<void> Function(MediaItem item, int newWatched)? onEpisodeStep;

  const MediaCardProps({
    required this.item,
    this.timeHint,
    this.showProgress = true,
    this.deferHover = false,
    this.selecting = false,
    this.onOpen,
    this.onProgress,
    this.onProgressCommitted,
    this.onStatusChange,
    this.onDelete,
    this.onEdit,
    this.onGroupCreated,
    this.onEpisodeStep,
  });

  /// Copies the configuration for a different media item.
  MediaCardProps withItem(MediaItem newItem) => MediaCardProps(
    item: newItem,
    timeHint: timeHint,
    showProgress: showProgress,
    deferHover: deferHover,
    selecting: selecting,
    onOpen: onOpen,
    onProgress: onProgress,
    onProgressCommitted: onProgressCommitted,
    onStatusChange: onStatusChange,
    onDelete: onDelete,
    onEdit: onEdit,
    onGroupCreated: onGroupCreated,
    onEpisodeStep: onEpisodeStep,
  );
}
