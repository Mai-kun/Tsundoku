/// 1:1 port of `mediatracker-ui/src/features/prefetch-details/mediaDetailPrefetch.ts`.
///
/// Skip duplicate network calls for cached details and requests already in flight.
///
/// The grid reports hover intent and scrolling; prefetch waits 150 ms for the pointer to settle.
library;

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../entities/media/model/progress_rules.dart';
import '../../shared/api/api.dart';
import '../../shared/api/server_session.dart';
import '../../shared/types/models.dart';
import '../../shared/utils/prefetch_cache.dart';

const Duration detailTtl = Duration(minutes: 5);
const Duration hoverIntent = Duration(milliseconds: 150);

/// `export const mediaDetailCache = createPrefetchCache<MediaDetail>(...)`.
final mediaDetailCacheProvider = Provider<PrefetchCache<MediaDetail>>((ref) {
  ref.watch(serverDataRevisionProvider);
  return createPrefetchCache<MediaDetail>(detailTtl.inMilliseconds);
});

/// Framework-independent loader entry point used by tests.
Future<MediaDetail> loadMediaDetail(
  PrefetchCache<MediaDetail> cache,
  TsundokuApi api,
  String id,
) {
  return cache.load(id, () => api.getMediaItem(id));
}

Future<MediaDetail> loadMediaDetailRef(ProviderContainer ref, String id) {
  return loadMediaDetail(
    ref.read(mediaDetailCacheProvider),
    ref.read(apiClientProvider),
    id,
  );
}

/// Patches the cached detail payload with an optimistic progress value, so
/// opening the detail screen right after stepping a card shows the new number
/// immediately instead of the pre-step one while the refetch is in flight.
void updateCachedDetailProgress(
  PrefetchCache<MediaDetail> cache,
  String id,
  int value, {
  String? cycleToken,
}) {
  final cached = cache.peek(id);
  if (cached != null && cached.id == id && cached.cycleToken == cycleToken) {
    final patched = writeCardProgress(cached, value);
    cache.set(id, patched as MediaDetail);
  }
}

void updateCachedDetailProgressRef(
  ProviderContainer ref,
  String id,
  int value, {
  String? cycleToken,
}) {
  updateCachedDetailProgress(
    ref.read(mediaDetailCacheProvider),
    id,
    value,
    cycleToken: cycleToken,
  );
}

/// Prefetch is best-effort. An error is shown only when the user opens the item.
void prefetchMediaDetail(
  PrefetchCache<MediaDetail> cache,
  TsundokuApi api,
  String id,
) {
  loadMediaDetail(cache, api, id).then((_) {}, onError: (Object _) {});
}

/// One timer covers the whole grid so only the most recently hovered card is loaded.
/// Do not schedule hover requests while scrolling.
class HoverPrefetchScheduler {
  final PrefetchCache<MediaDetail> cache;
  Timer? _hoverTimer;
  final _sinceScroll = clock.stopwatch();

  HoverPrefetchScheduler(this.cache);

  /// Cancel during scroll and resume after 150 ms of inactivity.
  void setScrolling() {
    _hoverTimer?.cancel();
    _sinceScroll
      ..reset()
      ..start();
  }

  /// The cancellation belongs to this request. A previous card can leave
  /// after the next one has already scheduled its own hover.
  void Function()? schedule(String id, void Function(String id) prefetch) {
    if (_sinceScroll.isRunning && _sinceScroll.elapsed < hoverIntent) {
      return null;
    }
    _hoverTimer?.cancel();
    _hoverTimer = Timer(hoverIntent, () {
      prefetch(id);
    });
    return _hoverTimer!.cancel;
  }

  void dispose() {
    _hoverTimer?.cancel();
  }
}

final hoverPrefetchSchedulerProvider = Provider<HoverPrefetchScheduler>((ref) {
  final scheduler = HoverPrefetchScheduler(ref.watch(mediaDetailCacheProvider));
  ref.onDispose(scheduler.dispose);
  return scheduler;
});
