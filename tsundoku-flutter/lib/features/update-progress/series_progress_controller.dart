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

class SeriesStepContext {
  final MediaItem item;
  final int previousTotal;
  final MediaStatus? previousStatus;
  final void Function(String id)? onCommitted;
  final void Function(MediaItem item, MediaStatus status)? onStatusChange;
  final void Function(int revertedTotal)? onReverted;

  const SeriesStepContext({
    required this.item,
    required this.previousTotal,
    required this.previousStatus,
    required this.onCommitted,
    required this.onStatusChange,
    required this.onReverted,
  });
}

class SeriesProgressController {
  final Ref _ref;
  final int _serverRevision;
  ProviderContainer get ref => _ref.container;
  final Map<String, SeriesStepContext> _contexts = {};
  final Map<String, ProgressDebouncer> _debouncers = {};

  SeriesProgressController(this._ref, this._serverRevision);

  bool get _isCurrent =>
      _ref.mounted && _serverRevision == _ref.read(serverDataRevisionProvider);

  void _dispose() {
    for (final debouncer in _debouncers.values) {
      debouncer.cancel().ignore();
    }
    _debouncers.clear();
    _contexts.clear();
  }

  ProgressDebouncer _getDebouncer(String id) => _debouncers.putIfAbsent(
    id,
    () => ProgressDebouncer(
      ProgressDebounceOptions(
        send: (id, value) =>
            _writeTotal(ref.read(apiClientProvider), id, value),
        onCommitted: (id, value) {
          if (!_isCurrent) return;
          resolveOptimisticProgress(ref, id, value);
          ref.read(mediaDetailCacheProvider).invalidate(id);
          if (_debouncers[id]?.hasPending ?? false) return;
          _contexts.remove(id)?.onCommitted?.call(id);
          _debouncers.remove(id);
        },
        onError: (id, failure) {
          if (!_isCurrent) return;
          ref.read(mediaDetailCacheProvider).invalidate(id);
          if (_debouncers[id]?.hasPending ?? false) return;
          final context = _contexts.remove(id);
          _debouncers.remove(id);
          clearOptimisticProgress(ref, id);
          if (context == null) return;
          final previousStatus = context.previousStatus;
          if (previousStatus != null) {
            final reverted = writeCardProgress(
              context.item,
              context.previousTotal,
            ).copyWithFields(status: previousStatus);
            context.onStatusChange?.call(reverted, previousStatus);
          }
          context.onReverted?.call(context.previousTotal);
          context.onCommitted?.call(id);
          _showFailure(failure);
        },
      ),
    ),
  );

  void _showFailure(Object error) {
    ref
        .read(toastStoreProvider.notifier)
        .show(
          ToastOptions(
            title: ref.read(tProvider).toast.actionFailed,
            description: errorMessage(error, ref.read(i18nProvider)),
            type: ToastType.error,
          ),
        );
  }

  Future<void> _writeTotal(
    TsundokuApi api,
    String id,
    int value, {
    MediaStatus? status,
  }) async {
    // Fetch persisted season values because the prefetched detail can already
    // contain optimistic edits. A burst can update multiple seasons.
    final detail = await api.getMediaItem(id);
    final seasons = detail.seasons ?? const <TvSeason>[];
    if (seasons.isEmpty) throw StateError('Series has no seasons');
    for (final step in seriesStepsToTotal(seasons, value)) {
      await api.setSeasonProgress(step.seasonId, step.currentEpisode);
    }
    if (status != null) await api.updateStatus(id, status);
  }

  void _patchCachedSeasonStep(String id, int delta, MediaStatus status) {
    final cache = ref.read(mediaDetailCacheProvider);
    final cached = cache.peek(id);
    if (cached == null) return;
    final seasons = cached.seasons;
    final step = seasons == null ? null : nextSeriesEpisodeStep(seasons, delta);
    cache.set(
      id,
      cached.copyWithFields(
        status: status,
        seasons: step == null
            ? seasons
            : [
                for (final season in seasons!)
                  if (season.id == step.seasonId)
                    TvSeason.fromJson({
                      ...season.toJson(),
                      'currentEpisode': step.currentEpisode,
                    })
                  else
                    season,
              ],
      ),
    );
  }

  int? stepSeriesEpisodes(
    MediaItem item,
    int delta, {
    void Function(String id)? onCommitted,
    void Function(MediaItem item, MediaStatus status)? onStatusChange,
    void Function(int revertedTotal)? onReverted,
  }) {
    if (!_isCurrent) return null;
    final existing = _contexts[item.id];
    final baseline = existing?.item ?? item;
    final current = baseline.totalEpisodesWatched ?? 0;
    final next = clampProgress(current + delta, item.totalEpisodesCount);
    if (next == current) return null;

    final api = ref.read(apiClientProvider);
    final shouldPromote =
        shouldPromoteToInProgress(current, next) &&
        baseline.status != MediaStatus.inProgress;
    final nextStatus = shouldPromote ? MediaStatus.inProgress : baseline.status;
    final stepped = writeCardProgress(
      baseline,
      next,
    ).copyWithFields(status: nextStatus);
    final context = SeriesStepContext(
      item: stepped,
      previousTotal: existing?.previousTotal ?? current,
      previousStatus:
          existing?.previousStatus ?? (shouldPromote ? baseline.status : null),
      onCommitted: onCommitted,
      onStatusChange: onStatusChange,
      onReverted: onReverted,
    );
    _contexts[item.id] = context;
    applyOptimisticProgress(ref, item.id, next);
    updateCachedDetailProgressRef(ref, item.id, next);
    _patchCachedSeasonStep(item.id, delta, nextStatus);
    final debouncer = _getDebouncer(item.id);
    debouncer.schedule(
      item.id,
      next,
      send: (id, value) => _writeTotal(
        api,
        id,
        value,
        // A 0 → N coalesced request may not trigger the server's 0 → 1 rule.
        status: context.previousStatus != null ? MediaStatus.inProgress : null,
      ),
    );

    if (shouldPromote) {
      onStatusChange?.call(stepped, nextStatus);
      notifyAutoInProgress(
        stepped,
        baseline.status,
        t: ref.read(tProvider),
        show: (spec) => ref
            .read(toastStoreProvider.notifier)
            .show(statusPromotionOptions(spec)),
        handlers: StatusPromotionHandlers(
          undo: () => _settlePromotion(api, item, baseline.status, 0, context),
          keepStatus: () =>
              _settlePromotion(api, item, baseline.status, null, context),
        ),
      );
    }
    return next;
  }

  Future<void> _settlePromotion(
    TsundokuApi api,
    MediaItem item,
    MediaStatus status,
    int? override,
    SeriesStepContext origin,
  ) async {
    if (!_isCurrent) return;
    final pending = _contexts.remove(item.id);
    if (override == null && pending == null) {
      try {
        await api.updateStatus(item.id, status);
        if (!_isCurrent) return;
        ref.read(mediaDetailCacheProvider).invalidate(item.id);
        origin.onCommitted?.call(item.id);
      } catch (error) {
        if (_isCurrent) _showFailure(error);
      }
      return;
    }
    final current = pending ?? origin;
    final value = override ?? current.item.totalEpisodesWatched ?? 0;
    final inFlight = _debouncers.remove(item.id)?.cancel();
    final changed = writeCardProgress(
      current.item,
      value,
    ).copyWithFields(status: status);
    clearOptimisticProgress(ref, item.id);
    ref.read(mediaDetailCacheProvider).invalidate(item.id);
    current.onReverted?.call(value);
    current.onStatusChange?.call(changed, status);
    try {
      await inFlight;
      if (!_isCurrent) return;
      await _writeTotal(api, item.id, value, status: status);
      if (_isCurrent) current.onCommitted?.call(item.id);
    } catch (error) {
      if (_isCurrent) _showFailure(error);
    }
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
