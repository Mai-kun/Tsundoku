import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../entities/media/model/progress_rules.dart';
import '../../entities/media/model/series_step.dart';
import '../../shared/api/api.dart';
import '../../shared/api/server_session.dart';
import '../../shared/i18n/index.dart';
import '../../shared/types/enums.dart';
import '../../shared/types/models.dart';
import '../../shared/ui/toast.dart';
import '../../shared/utils/progress_debounce.dart';
import '../prefetch-details/media_detail_prefetch.dart';
import 'optimistic_progress.dart';
import 'status_promotion_toast.dart';

typedef _DetailChanged = void Function(MediaDetail detail);
typedef _DetailSaved = void Function(MediaDetail detail, Object? error);
typedef _DetailListener = ({_DetailChanged changed, _DetailSaved saved});

int _episodeTotal(List<TvSeason> seasons) =>
    seasons.fold(0, (total, season) => total + season.currentEpisode);

List<TvSeason> _applySteps(
  List<TvSeason> seasons,
  List<SeriesEpisodeStep> steps,
) {
  final episodes = {
    for (final step in steps) step.seasonId: step.currentEpisode,
  };
  return [
    for (final season in seasons)
      if (episodes[season.id] case final value?)
        TvSeason.fromJson({...season.toJson(), 'currentEpisode': value})
      else
        season,
  ];
}

class _SeriesEdit {
  final MediaItem before;
  final MediaItem after;
  final void Function(MediaItem)? onChanged;
  final void Function(MediaItem, Object?)? onSaved;
  final void Function()? onCommitted;
  final bool refreshAfterWrite;

  const _SeriesEdit({
    required this.before,
    required this.after,
    this.onChanged,
    this.onSaved,
    this.onCommitted,
    required this.refreshAfterWrite,
  });
}

class _SeriesPromotion {
  final String toastId;
  _SeriesEdit latest;

  _SeriesPromotion(this.toastId, this.latest);
}

class _PendingSeriesEdit {
  final MediaItem knownBeforeWrites;
  _SeriesEdit latest;
  Object? failure;

  _PendingSeriesEdit(this.knownBeforeWrites, this.latest);
}

class SeriesProgressController {
  final Ref _ref;
  final int _serverRevision;
  ProviderContainer get _container => _ref.container;
  final Map<String, _PendingSeriesEdit> _pending = {};
  final Map<String, ProgressDebouncer> _debouncers = {};
  final Map<String, Future<void>> _writes = {};
  final Map<String, _SeriesPromotion> _promotions = {};
  final Map<String, Set<_DetailListener>> _detailListeners = {};

  SeriesProgressController(this._ref, this._serverRevision);

  bool get _isCurrent =>
      _ref.mounted && _serverRevision == _ref.read(serverDataRevisionProvider);

  void _dispose() {
    for (final debouncer in _debouncers.values) {
      unawaited(debouncer.cancel());
    }
    _debouncers.clear();
    _pending.clear();
    _promotions.clear();
    _detailListeners.clear();
  }

  void Function() listenToDetail(
    String id, {
    required void Function(MediaDetail detail) onChanged,
    required void Function(MediaDetail detail, Object? error) onSaved,
  }) {
    final listener = (changed: onChanged, saved: onSaved);
    final listeners = _detailListeners.putIfAbsent(id, () => {});
    listeners.add(listener);
    return () {
      listeners.remove(listener);
      if (listeners.isEmpty) _detailListeners.remove(id);
    };
  }

  /// Each title has one queue. Navigation leaves it running. A server-data
  /// revision change stops its unsent requests, including a multi-season write.
  Future<void> _enqueue(String id, Future<void> Function() send) {
    final previous = _writes[id] ?? Future<void>.value();
    final write = previous.then((_) async {
      if (_isCurrent) await send();
    });
    final tail = write.then<void>((_) {}, onError: (Object _) {});
    _writes[id] = tail;
    unawaited(
      tail.whenComplete(() {
        if (identical(_writes[id], tail)) _writes.remove(id);
      }),
    );
    return write;
  }

  void _flushCard(String id) => unawaited(_debouncers[id]?.flush());

  void _dismissPromotion(String id) {
    if (_promotions.remove(id) case final promotion?) {
      _ref.read(toastStoreProvider.notifier).dismiss(promotion.toastId);
    }
  }

  void _showFailure(Object error) {
    _ref
        .read(toastStoreProvider.notifier)
        .show(
          ToastOptions(
            title: _ref.read(tProvider).toast.actionFailed,
            description: errorMessage(error, _ref.read(i18nProvider)),
            type: ToastType.error,
          ),
        );
  }

  void _presentDetail(MediaDetail detail) {
    final id = detail.id;
    _ref.read(mediaDetailCacheProvider).set(id, detail);
    for (final listener
        in _detailListeners[id]?.toList() ?? <_DetailListener>[]) {
      listener.changed(detail);
    }
  }

  Future<MediaDetail?> _loadStored(TsundokuApi api, String id) async {
    try {
      return await api.getMediaItem(id);
    } catch (_) {
      return null;
    }
  }

  // Keep the per-work FIFO, but never carry debounced values, promotion
  // handlers or failure state over to a different attempt at the same work.
  void _bindCycle(String id, String? token) {
    final pending = _pending[id];
    if (pending != null && pending.latest.after.cycleToken != token) {
      unawaited(_debouncers.remove(id)?.cancel());
      _pending.remove(id);
      clearOptimisticProgress(
        _container,
        id,
        cycleToken: pending.latest.after.cycleToken,
      );
    }
    if (_promotions[id]?.latest.after.cycleToken != token) {
      _dismissPromotion(id);
    }
  }

  void _publish(_SeriesEdit edit) {
    final item = edit.after;
    final id = item.id;
    _pending
            .putIfAbsent(id, () => _PendingSeriesEdit(edit.before, edit))
            .latest =
        edit;
    if (_promotions[id] case final promotion?) promotion.latest = edit;
    final count = item.totalEpisodesWatched ?? 0;
    applyOptimisticProgress(_container, id, count, cycleToken: item.cycleToken);
    final cache = _ref.read(mediaDetailCacheProvider);
    final cached = cache.peek(id);
    MediaDetail? detail;
    if (edit.refreshAfterWrite && item is MediaDetail) {
      detail = item;
    } else if (cached != null && cached.cycleToken == item.cycleToken) {
      final seasons = cached.seasons;
      detail = cached.copyWithFields(
        status: item.status,
        totalEpisodesWatched: count,
        seasons: seasons == null
            ? null
            : _applySteps(seasons, seriesStepsToTotal(seasons, count)),
      );
    }
    if (detail != null) _presentDetail(detail);
  }

  Future<void> _writeEdit(
    TsundokuApi api,
    _SeriesEdit edit,
    Future<void> Function() send, {
    bool reconcile = false,
  }) async {
    final id = edit.after.id;
    Object? error;
    try {
      await send();
    } catch (failure) {
      error = failure;
    }
    if (!_isCurrent) return;
    final pending = _pending[id];
    if (pending != null &&
        pending.latest.after.cycleToken != edit.after.cycleToken) {
      return;
    }
    if (error != null) {
      pending?.failure = error;
      _showFailure(error);
    }
    if (pending == null || !identical(pending.latest, edit)) return;

    final writeFailure = pending.failure;
    MediaDetail? stored;
    if (reconcile ||
        edit.refreshAfterWrite ||
        writeFailure != null ||
        _detailListeners.containsKey(id)) {
      stored = await _loadStored(api, id);
    }
    if (!_isCurrent || !identical(_pending[id]?.latest, edit)) return;
    _pending.remove(id);

    final cache = _ref.read(mediaDetailCacheProvider);
    if (stored != null) {
      cache.set(id, stored);
    } else {
      cache.invalidate(id);
    }
    final result =
        stored ??
        (writeFailure == null ? edit.after : pending.knownBeforeWrites);
    final reportedError = error ?? (stored == null ? writeFailure : null);
    clearOptimisticProgress(_container, id, cycleToken: edit.after.cycleToken);
    if (result is MediaDetail) {
      for (final listener
          in _detailListeners[id]?.toList() ?? <_DetailListener>[]) {
        listener.saved(result, reportedError);
      }
    }
    if (result.cycleToken != edit.after.cycleToken) {
      _dismissPromotion(id);
    } else {
      edit.onSaved?.call(result, reportedError);
    }
    edit.onCommitted?.call();
  }

  Future<void> _writeSteps(
    TsundokuApi api,
    List<SeriesEpisodeStep> steps,
    String? cycleToken,
  ) async {
    for (final step in steps) {
      if (!_isCurrent) return;
      await api.setSeasonProgress(
        step.seasonId,
        step.currentEpisode,
        cycleToken: cycleToken,
      );
    }
  }

  Future<void> _writeTotal(
    TsundokuApi api,
    String id,
    int value, {
    required String? cycleToken,
    bool promote = false,
  }) async {
    final detail = await api.getMediaItem(id);
    if (!_isCurrent) return;
    if (detail.cycleToken != cycleToken) {
      throw ApiError(409);
    }
    final seasons = detail.seasons ?? const <TvSeason>[];
    if (seasons.isEmpty) throw StateError('Series has no seasons');

    var steps = seriesStepsToTotal(seasons, value);
    final serverWillPromote =
        _episodeTotal(seasons) == 0 && steps.firstOrNull?.currentEpisode == 1;
    final explicitPromotion =
        promote &&
        detail.status != MediaStatus.inProgress &&
        !serverWillPromote;
    // Leaving Completed resets progress. If a coalesced write needs the
    // explicit transition, apply it before writing the desired episodes.
    final promotesBeforeProgress =
        explicitPromotion && detail.status == MediaStatus.completed;
    if (promotesBeforeProgress) {
      await api.updateStatus(
        id,
        MediaStatus.inProgress,
        cycleToken: cycleToken,
      );
      final reset = _applySteps(seasons, [
        for (final season in seasons)
          if (season.currentEpisode != 0)
            SeriesEpisodeStep(seasonId: season.id, currentEpisode: 0),
      ]);
      steps = seriesStepsToTotal(reset, value);
    }
    await _writeSteps(api, steps, cycleToken);
    if (_isCurrent && explicitPromotion && !promotesBeforeProgress) {
      await api.updateStatus(
        id,
        MediaStatus.inProgress,
        cycleToken: cycleToken,
      );
    }
  }

  int? stepSeriesEpisodes(
    MediaItem item,
    int delta, {
    void Function(String id)? onCommitted,
    void Function(MediaItem item, MediaStatus status)? onStatusChange,
    void Function(int revertedTotal)? onReverted,
  }) {
    if (!_isCurrent) return null;
    final id = item.id;
    _bindCycle(id, item.cycleToken);
    final previous = _pending[id]?.latest.after ?? item;
    final current = previous.totalEpisodesWatched ?? 0;
    final next = clampProgress(current + delta, item.totalEpisodesCount);
    if (next == current) return null;

    final promote =
        shouldPromoteToInProgress(current, next) &&
        previous.status != MediaStatus.inProgress;
    final updated = item.copyWithFields(
      totalEpisodesWatched: next,
      status: promote ? MediaStatus.inProgress : previous.status,
    );
    final debouncing = _debouncers.containsKey(id);
    final edit = _SeriesEdit(
      before: debouncing ? _pending[id]!.knownBeforeWrites : previous,
      after: updated,
      refreshAfterWrite: false,
      onChanged: (changed) {
        onReverted?.call(changed.totalEpisodesWatched ?? 0);
        onStatusChange?.call(changed, changed.status);
      },
      onCommitted: onCommitted == null ? null : () => onCommitted(id),
      onSaved: (stored, _) {
        if (stored.totalEpisodesWatched != updated.totalEpisodesWatched) {
          onReverted?.call(stored.totalEpisodesWatched ?? 0);
        }
        if (stored.status != updated.status) {
          onStatusChange?.call(stored, stored.status);
        }
      },
    );
    _publish(edit);
    if (promote) {
      onStatusChange?.call(updated, updated.status);
      _showPromotion(edit);
    }
    final api = _ref.read(apiClientProvider);
    final retainFirstEpisode = _promotions.containsKey(id);
    final debouncer = _debouncers.putIfAbsent(
      id,
      () => ProgressDebouncer(
        ProgressDebounceOptions(
          send: (id, value) async {},
          onCommitted: (id, value) {},
        ),
      ),
    );
    debouncer.schedule(
      id,
      next,
      send: (id, value) {
        _debouncers.remove(id);
        return _enqueue(
          id,
          () => _writeEdit(
            api,
            edit,
            () => _writeTotal(
              api,
              id,
              value,
              cycleToken: item.cycleToken,
              promote: retainFirstEpisode,
            ),
          ),
        );
      },
    );
    return next;
  }

  /// Detail retains its own season presentation and supplies exact season
  /// edits. Only the overview stepper offers the promotion toast.
  Future<void> writeDetailEpisodes(
    MediaDetail item,
    List<SeriesEpisodeStep> steps, {
    void Function()? onSuccess,
    void Function()? onCommitted,
    bool showPromotion = false,
  }) async {
    if (!_isCurrent || steps.isEmpty) return;
    final id = item.id;
    final seasons = item.seasons ?? const <TvSeason>[];
    final updatedSeasons = _applySteps(seasons, steps);
    final count = _episodeTotal(updatedSeasons);
    final promote =
        shouldPromoteToInProgress(_episodeTotal(seasons), count) &&
        item.status != MediaStatus.inProgress;
    final updated = item.copyWithFields(
      seasons: updatedSeasons,
      totalEpisodesWatched: count,
      status: promote ? MediaStatus.inProgress : item.status,
    );
    final edit = _SeriesEdit(
      before: item.copyWithFields(totalEpisodesWatched: _episodeTotal(seasons)),
      after: updated,
      onCommitted: onCommitted,
      onSaved: (_, error) {
        if (error == null) onSuccess?.call();
      },
      refreshAfterWrite: true,
    );
    _bindCycle(id, item.cycleToken);
    _flushCard(id);
    if (!showPromotion) _dismissPromotion(id);
    _publish(edit);
    final api = _ref.read(apiClientProvider);
    final write = _enqueue(
      id,
      () =>
          _writeEdit(api, edit, () => _writeSteps(api, steps, item.cycleToken)),
    );
    if (promote && showPromotion) _showPromotion(edit);
    await write;
  }

  Future<void> changeSeriesStatus(
    String id,
    MediaStatus status, {
    String? cycleToken,
  }) {
    if (!_isCurrent) return Future<void>.value();
    _bindCycle(id, cycleToken);
    _flushCard(id);
    _dismissPromotion(id);
    if (_pending.remove(id) != null) {
      clearOptimisticProgress(_container, id, cycleToken: cycleToken);
    }
    final api = _ref.read(apiClientProvider);
    return _enqueue(id, () async {
      try {
        await api.updateStatus(id, status, cycleToken: cycleToken);
      } finally {
        if (_isCurrent && !_pending.containsKey(id)) {
          final stored = _detailListeners.containsKey(id)
              ? await _loadStored(api, id)
              : null;
          if (_isCurrent && !_pending.containsKey(id)) {
            if (stored != null) {
              _presentDetail(stored);
            } else {
              _ref.read(mediaDetailCacheProvider).invalidate(id);
            }
          }
        }
      }
    });
  }

  void _showPromotion(_SeriesEdit origin) {
    final id = origin.after.id;
    final visible = _ref
        .read(toastStoreProvider)
        .map((toast) => toast.id)
        .toSet();
    _promotions.removeWhere(
      (_, promotion) => !visible.contains(promotion.toastId),
    );
    _dismissPromotion(id);
    late final String toastId;
    notifyAutoInProgress(
      origin.after,
      origin.before.status,
      t: _ref.read(tProvider),
      show: (spec) {
        toastId = _ref
            .read(toastStoreProvider.notifier)
            .show(statusPromotionOptions(spec));
        _promotions[id] = _SeriesPromotion(toastId, origin);
      },
      handlers: StatusPromotionHandlers(
        undo: () => _settlePromotion(origin, toastId, undo: true),
        keepStatus: () => _settlePromotion(origin, toastId),
      ),
    );
  }

  void _settlePromotion(
    _SeriesEdit origin,
    String toastId, {
    bool undo = false,
  }) {
    final id = origin.after.id;
    final promotion = _promotions[id];
    if (!_isCurrent || promotion == null || promotion.toastId != toastId) {
      return;
    }
    final latest = promotion.latest;
    _dismissPromotion(id);
    _flushCard(id);
    final previous = origin.before;
    final cache = _ref.read(mediaDetailCacheProvider);
    final current = cache.peek(id) ?? latest.after;
    if (current.cycleToken != previous.cycleToken) return;
    final value = undo
        ? previous.totalEpisodesWatched ?? 0
        : current.totalEpisodesWatched ?? 0;
    MediaItem updated = current.copyWithFields(
      status: previous.status,
      totalEpisodesWatched: value,
      dropReason: previous.dropReason,
      dropNotes: previous.dropNotes,
    );
    if (updated is MediaDetail && undo) {
      final seasons = updated.seasons ?? const <TvSeason>[];
      updated = updated.copyWithFields(
        seasons: _applySteps(seasons, seriesStepsToTotal(seasons, value)),
      );
    }
    final edit = _SeriesEdit(
      before: current,
      after: updated,
      onChanged: latest.onChanged,
      onCommitted: latest.onCommitted,
      onSaved: (stored, error) {
        if (!latest.refreshAfterWrite) {
          if (stored.status != updated.status ||
              stored.totalEpisodesWatched != updated.totalEpisodesWatched) {
            latest.onChanged?.call(stored);
          }
        }
      },
      refreshAfterWrite: true,
    );
    _publish(edit);
    edit.onChanged?.call(updated);

    final api = _ref.read(apiClientProvider);
    unawaited(
      _enqueue(
        id,
        () => _writeEdit(api, edit, () async {
          if (undo) {
            await _writeTotal(api, id, value, cycleToken: previous.cycleToken);
          }
          if (!_isCurrent) return;
          if (previous.status == MediaStatus.dropped) {
            await api.updateStatusWithDropInfo(
              id,
              previous.status,
              dropReason: previous.dropReason,
              dropNotes: previous.dropNotes,
              cycleToken: previous.cycleToken,
            );
          } else {
            await api.updateStatus(
              id,
              previous.status,
              cycleToken: previous.cycleToken,
            );
          }
        }, reconcile: true),
      ),
    );
  }
}

final seriesProgressControllerProvider = Provider<SeriesProgressController>((
  ref,
) {
  final controller = SeriesProgressController(
    ref,
    ref.watch(serverDataRevisionProvider),
  );
  ref.onDispose(controller._dispose);
  return controller;
});
