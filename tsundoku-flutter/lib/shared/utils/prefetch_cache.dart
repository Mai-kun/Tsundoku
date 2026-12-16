/// 1:1 port of `mediatracker-ui/src/shared/utils/prefetchCache.ts`.
library;

import 'package:clock/clock.dart';
import 'package:meta/meta.dart';

/// `interface PrefetchCache<T>` — peek/has/load/invalidate.
abstract class PrefetchCache<T> {
  /// Fresh value for `id`, or null when absent/expired. Never triggers a
  /// fetch.
  T? peek(String id);

  bool has(String id);

  /// Returns the cached value, an already in-flight request for the same
  /// `id`, or starts `fetcher` and caches its result. Failures are not
  /// cached.
  Future<T> load(String id, Future<T> Function() fetcher);

  /// Overwrites the cached value for `key` (optimistic patch).
  void set(String key, T value);

  void invalidate(String id);

  void clear();

  @visibleForTesting
  int get retainedEntryCount;
}

class _PrefetchCacheImpl<T> implements PrefetchCache<T> {
  final int ttlMs;
  final Map<String, ({T value, DateTime expiresAt})> _entries = {};
  final Map<String, Future<T>> _inFlight = {};

  DateTime? _nextSweep;

  _PrefetchCacheImpl(this.ttlMs);

  @override
  int get retainedEntryCount => _entries.length;

  @override
  T? peek(String id) {
    final entry = _entries[id];
    if (entry == null) return null;
    if (clock.now().isAfter(entry.expiresAt)) {
      _entries.remove(id);
      return null;
    }
    return entry.value;
  }

  @override
  bool has(String id) => peek(id) != null;

  @override
  Future<T> load(String id, Future<T> Function() fetcher) {
    final cached = peek(id);
    if (cached != null) return Future<T>.value(cached);

    final running = _inFlight[id];
    if (running != null) return running;

    late final Future<T> request;
    request = fetcher()
        .then<T>((value) {
          if (!identical(_inFlight[id], request)) return peek(id) ?? value;
          _store(id, value);
          return value;
        })
        .whenComplete(() {
          if (identical(_inFlight[id], request)) _inFlight.remove(id);
        });

    _inFlight[id] = request;
    return request;
  }

  @override
  void set(String key, T value) {
    _inFlight.remove(key);
    _store(key, value);
  }

  void _store(String key, T value) {
    final existing = _entries[key];
    if (existing != null) {
      // An optimistic update does not renew or revive the cached response.
      _entries[key] = (value: value, expiresAt: existing.expiresAt);
      return;
    }
    final now = clock.now();
    final expiry = now.add(Duration(milliseconds: ttlMs));
    // A user may never revisit a prefetched title. Sweep on insertion at
    // most once per TTL, without waking an idle client or evicting fresh data.
    if (_nextSweep == null || now.isAfter(_nextSweep!)) {
      _entries.removeWhere((_, entry) => now.isAfter(entry.expiresAt));
      _nextSweep = expiry;
    }
    _entries[key] = (value: value, expiresAt: expiry);
  }

  @override
  void invalidate(String id) {
    _entries.remove(id);
    _inFlight.remove(id);
  }

  @override
  void clear() {
    _nextSweep = null;
    _entries.clear();
    _inFlight.clear();
  }
}

/// `createPrefetchCache<T>(ttlMs)`.
PrefetchCache<T> createPrefetchCache<T>(int ttlMs) =>
    _PrefetchCacheImpl<T>(ttlMs);
