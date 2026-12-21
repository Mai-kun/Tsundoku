/// 1:1 port of `mediatracker-ui/src/features/update-progress/progressController.svelte.ts`.
///
/// Keep optimistic progress in a shared Riverpod registry and notify callers with item snapshots.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../entities/media/model/progress_rules.dart';
import '../../shared/api/api.dart';
import '../../shared/api/server_session.dart';
import '../../shared/i18n/index.dart';
import '../../shared/types/enums.dart';
import '../../shared/types/models.dart';
import '../../shared/utils/progress_debounce.dart';
import '../change-status/status_controller.dart' show OnStatusChanged;
import '../prefetch-details/media_detail_prefetch.dart';
import 'optimistic_progress.dart';
import 'status_promotion_toast.dart';

class CardProgressOptions {
  /// Accessor, not a value: the item prop is replaced when the grid refetches.
  final MediaItem Function() getItem;

  final Future<void> Function(String id, int currentProgress)? Function()
  getOnProgress;
  final void Function() Function() getOnProgressCommitted;
  final OnStatusChanged? Function()? getOnStatusChange;

  /// Optional presenter for the first-progress status toast.
  final StatusPromotionToastShower showPromotionToast;
  final ProviderContainer ref;

  /// Allow tests to shorten the debounce interval.
  final Duration? delayOverride;

  /// Notify the card when progress or an error changes so it can rebuild.
  final void Function()? onChange;

  const CardProgressOptions({
    required this.getItem,
    required this.getOnProgress,
    required this.getOnProgressCommitted,
    required this.showPromotionToast,
    required this.ref,
    this.getOnStatusChange,
    this.delayOverride,
    this.onChange,
  });
}

class CardProgressState {
  int _currentProgress;
  int _committedProgress;
  void Function()? _onProgressSaved;
  Object? _error;

  /// True while a scheduled step is newer than the tracked item's progress
  /// field.
  bool _hasOptimisticProgress = false;
  bool _disposed = false;
  late MediaItem _trackedItem;
  String? _sendingCycleToken;
  Future<void>? _promoting;
  late final ProgressDebouncer _debounce;
  late final OptimisticProgressController _optimistic;
  late final int _serverRevision;
  final List<void Function()> _changeListeners = <void Function()>[];
  final CardProgressOptions options;

  /// Notify the card after a UI-relevant mutation.
  void addChangeListener(void Function() listener) =>
      _changeListeners.add(listener);
  void removeChangeListener(void Function() listener) =>
      _changeListeners.remove(listener);
  void _notifyChanged() {
    for (final listener in List.of(_changeListeners)) {
      listener();
    }
  }

  CardProgressState(this.options)
    : _currentProgress = 0,
      _committedProgress = 0 {
    _optimistic = options.ref.read(optimisticProgressProvider.notifier);
    _serverRevision = options.ref.read(serverDataRevisionProvider);
    _trackedItem = options.getItem();
    _currentProgress = readCardProgress(_trackedItem);
    _committedProgress = _currentProgress;
    _debounce = ProgressDebouncer(
      ProgressDebounceOptions(
        delay: options.delayOverride,
        // Every scheduled step supplies its own sender with captured ownership.
        send: (id, value) async {},
        onCommitted: (id, value) {
          if (!_owns(id, _sendingCycleToken)) return;
          _committedProgress = value;
          options.ref
              .read(optimisticProgressProvider.notifier)
              .resolve(id, value, cycleToken: _sendingCycleToken);
          if (_currentProgress == value) {
            _hasOptimisticProgress = false;
            _onProgressSaved?.call();
          }
          if (!_disposed) _notifyChanged();
        },
        onError: (id, failure) {
          if (!_owns(id, _sendingCycleToken) || _debounce.hasPending) return;
          _currentProgress = _committedProgress;
          _committedProgress = _currentProgress;
          _hasOptimisticProgress = false;
          clearOptimisticProgress(
            options.ref,
            id,
            cycleToken: _sendingCycleToken,
          );
          updateCachedDetailProgressRef(
            options.ref,
            id,
            _currentProgress,
            cycleToken: _sendingCycleToken,
          );
          _error = failure;
          if (!_disposed) _notifyChanged();
        },
      ),
    );
  }

  bool get _isCurrent =>
      _optimistic.isActive &&
      _serverRevision == options.ref.read(serverDataRevisionProvider);

  bool _owns(String id, String? token) =>
      _isCurrent && _trackedItem.id == id && _trackedItem.cycleToken == token;

  /// An in-flight optimistic step is newer than the
  /// replaced item's progress field (e.g. the status flip swaps the object
  /// mid-step): keep it instead of snapping back to the stale snapshot.
  void onItemReplaced(MediaItem item) {
    if (!_isCurrent) return;
    if (item != _trackedItem) {
      if (!_owns(item.id, item.cycleToken)) {
        unawaited(_debounce.cancel());
        _hasOptimisticProgress = false;
        _error = null;
        _promoting = null;
        _onProgressSaved = null;
      }
      _trackedItem = item;
      if (!_hasOptimisticProgress) {
        _committedProgress = readCardProgress(item);
        // didUpdateWidget must not mutate providers while building.
        _currentProgress =
            options.ref.read(optimisticProgressProvider).valueFor(item) ??
            _committedProgress;
      }
      _notifyChanged();
    }
  }

  /// Flush the pending debounced write when disposing the controller.
  void dispose() {
    _disposed = true;
    unawaited(_debounce.flush());
  }

  int get value => _currentProgress;
  Object? get error => _error;

  // The toast can outlive the card. Only settle the cycle that promoted it,
  // even when a pending write or the initial status promotion is still in flight.
  Future<void> _settlePromotion(
    MediaItem target,
    MediaStatus previousStatus, {
    required bool undo,
  }) async {
    final token = target.cycleToken;
    if (!_owns(target.id, token)) return;
    final cached = options.ref.read(mediaDetailCacheProvider).peek(target.id);
    if (cached != null && cached.cycleToken != token) return;

    final value = undo ? 0 : _currentProgress;
    final writing = _debounce.cancel();
    _currentProgress = value;
    _committedProgress = value;
    _hasOptimisticProgress = false;
    _trackedItem = writeCardProgress(
      target,
      value,
    ).copyWithFields(status: previousStatus);
    if (undo) {
      clearOptimisticProgress(options.ref, target.id, cycleToken: token);
      updateCachedDetailProgressRef(
        options.ref,
        target.id,
        value,
        cycleToken: token,
      );
    }
    final api = options.ref.read(apiClientProvider);
    final committed = _onProgressSaved;
    if (!_disposed) {
      options.getOnStatusChange?.call()?.call(_trackedItem, previousStatus);
      _notifyChanged();
    }
    try {
      await writing;
      if (!_owns(target.id, token)) return;
      await _promoting;
      if (!_owns(target.id, token)) return;
      await api.setProgress(target.id, value, cycleToken: token);
      if (!_owns(target.id, token)) return;
      resolveOptimisticProgress(
        options.ref,
        target.id,
        value,
        cycleToken: token,
      );
      await api.updateStatus(target.id, previousStatus, cycleToken: token);
    } catch (failure) {
      if (!_owns(target.id, token)) return;
      clearOptimisticProgress(options.ref, target.id, cycleToken: token);
      options.ref.read(mediaDetailCacheProvider).invalidate(target.id);
      _error = failure;
      if (!_disposed) _notifyChanged();
      committed?.call();
    }
  }

  void step(int delta) {
    if (!_isCurrent) return;
    final item = _trackedItem;
    final sender = options.getOnProgress();
    if (sender == null || !supportsProgressStepper(item)) return;
    final api = options.ref.read(apiClientProvider);

    final next = nextCardProgress(item, _currentProgress, delta);
    if (next == _currentProgress) return;

    // Write through to the item BEFORE the status flip below: the flip's
    // parent map spreads this object into a new one, and the spread must
    // carry the stepped progress.
    final steppedItem = writeCardProgress(item, next);

    // Rule 1 of the status contract: only the exact 0 → 1 step implies the
    // title started and flips to InProgress. Every other step keeps the badge
    // as it is (dropped stays dropped, on hold stays on hold), mirroring the
    // server's single stored rule so an F5 never shows a different status.
    // The flip is announced by an interactive toast: OK accepts, Undo fully
    // reverts (progress 0 + previous status), keep-status keeps the progress
    // and restores the previous status.
    if (shouldPromoteToInProgress(_currentProgress, next) &&
        item.status != MediaStatus.inProgress) {
      final previousStatus = item.status;
      final flipped = transitionToInProgress(
        steppedItem,
        options.getOnStatusChange?.call(),
        updateStatus: (id, status) {
          final promotion = api.updateStatus(
            id,
            status,
            cycleToken: item.cycleToken,
          );
          _promoting = promotion.catchError((Object _) {});
          return promotion;
        },
      );
      notifyAutoInProgress(
        flipped,
        previousStatus,
        show: options.showPromotionToast,
        t: options.ref.read(tProvider),
        handlers: StatusPromotionHandlers(
          undo: () => _settlePromotion(flipped, previousStatus, undo: true),
          keepStatus: () =>
              _settlePromotion(flipped, previousStatus, undo: false),
        ),
      );
      _trackedItem = flipped;
    } else {
      _trackedItem = steppedItem;
    }

    _currentProgress = next;
    _hasOptimisticProgress = true;
    _error = null;
    applyOptimisticProgress(
      options.ref,
      item.id,
      next,
      cycleToken: item.cycleToken,
    );
    // The cached detail payload (hover prefetch) would otherwise open the
    // detail screen with the pre-step number and snap only after refetch.
    updateCachedDetailProgressRef(
      options.ref,
      item.id,
      next,
      cycleToken: item.cycleToken,
    );
    _onProgressSaved = options.getOnProgressCommitted();
    _debounce.schedule(
      item.id,
      next,
      send: (id, value) async {
        _sendingCycleToken = item.cycleToken;
        if (!_owns(id, item.cycleToken)) return;
        await _promoting;
        if (!_owns(id, item.cycleToken)) return;
        if (_disposed || item.cycleToken != null) {
          await api.setProgress(id, value, cycleToken: item.cycleToken);
        } else {
          await sender(id, value);
        }
      },
    );
    _notifyChanged();
  }
}

/// Optimistically start the item, persist its status, and return the updated snapshot.
MediaItem transitionToInProgress(
  MediaItem item,
  OnStatusChanged? onStatusChange, {
  required Future<void> Function(String id, MediaStatus status) updateStatus,
}) {
  if (item.status == MediaStatus.inProgress) return item;
  final next = item.copyWithFields(status: MediaStatus.inProgress);
  onStatusChange?.call(next, MediaStatus.inProgress);
  updateStatus(item.id, MediaStatus.inProgress).catchError((Object failure) {});
  return next;
}
