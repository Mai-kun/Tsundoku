import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/foundation.dart' show protected;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api.dart';
import '../api/server_session.dart';
import '../types/models.dart';

typedef OmniLibraryMatch = ({MediaItem item, String? alternateTitle});
typedef OmniLibraryState = ({
  OmniLibraryIndex? snapshot,
  bool isCurrent,
  List<MediaItem>? preview,
});

final omniLibraryProvider = NotifierProvider<OmniLibrary, OmniLibraryState>(
  OmniLibrary.new,
);

/// One pass belongs to a single library revision. Only a retry can continue
/// from its last successful offset. Home and search share the same future.
class _LibraryPass {
  _LibraryPass(this.serverRevision);

  final int serverRevision;
  // Dio's cancellation listeners can retain decoded responses. Only the
  // in-flight page needs to be reachable from this long-lived pass.
  CancelToken? activeRequest;
  final pending = <String, MediaItem>{};
  int offset = 0;
  int nextPreview = TsundokuApi.libraryPageSize;
  Future<List<MediaItem>>? request;
  void Function()? retryIndex;
}

/// The application refreshes this snapshot on startup and library changes.
/// Reading it from a search field never starts a request.
class OmniLibrary extends Notifier<OmniLibraryState> {
  Timer? _timer;
  late _LibraryPass _pass;

  @override
  OmniLibraryState build() {
    _pass = _LibraryPass(ref.watch(serverDataRevisionProvider));
    ref.onDispose(() {
      _timer?.cancel();
      _pass.activeRequest?.cancel();
    });
    return (snapshot: null, isCurrent: false, preview: null);
  }

  /// Mark the index stale immediately. Home can wait for visibility before
  /// requesting cards, while an incomplete search must not trigger remote lookup.
  void invalidate({bool clear = false}) {
    _pass.activeRequest?.cancel();
    _pass = _LibraryPass(ref.read(serverDataRevisionProvider));
    _timer?.cancel();
    state = (
      snapshot: clear ? null : state.snapshot,
      isCurrent: false,
      preview: null,
    );
  }

  void refresh({bool clear = false, bool immediate = false}) {
    invalidate(clear: clear);
    if (immediate) {
      loadCards().ignore();
    } else {
      _timer = Timer(
        const Duration(milliseconds: 200),
        () => loadCards().ignore(),
      );
    }
  }

  Future<List<MediaItem>> loadCards() {
    _timer?.cancel();
    final pass = _pass;
    if (pass.retryIndex case final retry?) {
      pass.retryIndex = null;
      scheduleMicrotask(() {
        if (pass == _pass && _sameServer(pass)) retry();
      });
    }
    return pass.request ??= _loadCards(pass);
  }

  void _preview(_LibraryPass pass) {
    state = (
      snapshot: state.snapshot,
      isCurrent: false,
      preview: List.unmodifiable(pass.pending.values),
    );
  }

  bool _sameServer(_LibraryPass pass) =>
      ref.mounted &&
      pass.serverRevision == ref.read(serverDataRevisionProvider);

  // The card and member passes run consecutively so they can reuse the same
  // accumulator. A failed page leaves both the offset and its prefix intact.
  Future<List<MediaItem>> _readPages(
    _LibraryPass pass, {
    required bool members,
  }) async {
    final api = ref.read(apiClientProvider);
    while (true) {
      // A listener can refresh synchronously when we publish a preview.
      if (pass != _pass || !_sameServer(pass)) return const [];
      final token = pass.activeRequest = CancelToken();
      final MediaListPage page;
      try {
        page = await api.getMediaPage(
          MediaFilters(limit: TsundokuApi.libraryPageSize, offset: pass.offset),
          includeGroupMembers: members,
          includeSearchFields: true,
          cancelToken: token,
        );
      } finally {
        pass.activeRequest = null;
      }
      if (pass != _pass || !_sameServer(pass)) return const [];
      for (final item in page.items) {
        pass.pending[item.id] = item;
      }
      final next = page.nextOffset(pass.offset);
      if (next == null) break;
      pass.offset = next;
      // Show page one immediately. Doubling the interval bounds total
      // copying and avoids sorting an ever larger snapshot on every page.
      if (!members && next >= pass.nextPreview && pass.pending.isNotEmpty) {
        _preview(pass);
        pass.nextPreview = next * 2;
      }
    }
    final items = pass.pending.values.toList();
    pass.pending.clear();
    pass.offset = 0;
    return items;
  }

  Future<List<MediaItem>> _loadCards(_LibraryPass pass) async {
    final List<MediaItem> cards;
    try {
      cards = await _readPages(pass, members: false);
    } catch (_) {
      if (_sameServer(pass)) {
        if (pass != _pass) return loadCards();
        pass.request = null;
        if (pass.pending.isNotEmpty) _preview(pass);
      }
      rethrow;
    }
    if (!_sameServer(pass)) return const [];
    if (pass != _pass) return loadCards();
    final groups = cards.where((item) => item.isGroup).toList();
    _publishIndex(
      pass,
      cards.where((item) => !item.isGroup),
      groups,
      complete: groups.isEmpty,
    );
    if (groups.isNotEmpty) {
      unawaited(_loadMembers(groups, pass));
    }
    return cards;
  }

  @protected
  OmniLibraryIndex buildIndex(
    Iterable<MediaItem> items,
    List<MediaItem> groups,
  ) => OmniLibraryIndex(items, groups: groups);

  void _publishIndex(
    _LibraryPass pass,
    Iterable<MediaItem> items,
    List<MediaItem> groups, {
    required bool complete,
  }) {
    OmniLibraryIndex? index;
    try {
      index = buildIndex(items, groups);
    } catch (_) {
      // The card response remains valid. A full member pass supersedes a
      // provisional index. Otherwise retry indexing from already loaded rows.
      if (complete) {
        pass.retryIndex = () =>
            _publishIndex(pass, items, groups, complete: true);
      }
    }
    state = (
      snapshot: index ?? state.snapshot,
      isCurrent: complete && index != null,
      preview: null,
    );
  }

  Future<void> _loadMembers(List<MediaItem> groups, _LibraryPass pass) async {
    try {
      final items = await _readPages(pass, members: true);
      if (pass == _pass && _sameServer(pass)) {
        _publishIndex(pass, items, groups, complete: true);
      }
    } catch (_) {
      // Keep the usable cards. The next reader retries only the member suffix.
      if (ref.mounted && pass == _pass) {
        pass.retryIndex = () => unawaited(_loadMembers(groups, pass));
      }
    }
  }
}

class OmniLibraryIndex {
  OmniLibraryIndex(
    Iterable<MediaItem> items, {
    Iterable<MediaItem> groups = const [],
  }) : _titles = items.map(_IndexedTitle.new).toList(),
       _groups = groups.map(_IndexedTitle.new).toList(),
       recent = _recent<MediaItem>(groups.followedBy(items), (item) => item);

  final List<_IndexedTitle> _titles;
  final List<_IndexedTitle> _groups;
  final List<MediaItem> recent;
  late final _bySource = _indexSources();
  late final _itemsById = {
    for (final entry in [..._titles, ..._groups]) entry.item.id: entry.item,
  };

  /// Individual records, excluding group cards. Use only a current snapshot
  /// for identity lookups because the member pass may still be in flight.
  Iterable<MediaItem> get members => _titles.map((entry) => entry.item);

  MediaItem? itemById(String id) => _itemsById[id];

  static DateTime _activity(MediaItem item) =>
      DateTime.tryParse(
        item.lastActivityAt ?? item.updatedAt ?? item.createdAt,
      ) ??
      DateTime.fromMillisecondsSinceEpoch(0);

  // Parse each timestamp once. Keep the same input order and descending
  // comparator, including equal timestamps and sub-millisecond differences.
  static List<T> _recent<T>(Iterable<T> entries, MediaItem Function(T) itemOf) {
    final ranked = [
      for (final entry in entries)
        (entry: entry, date: _activity(itemOf(entry))),
    ]..sort((a, b) => b.date.compareTo(a.date));
    return [for (final value in ranked.take(5)) value.entry];
  }

  // Keep the SocialLib sites distinct. Only canonicalize known aliases,
  // never provider IDs themselves (which can be case-sensitive).
  static String _source(String? value) => switch (value?.trim().toLowerCase()) {
    'movie database' => 'tmdb',
    'open library' => 'openlibrary',
    final source => source ?? '',
  };

  Map<(String, String, String), MediaItem?> _indexSources() {
    final index = <(String, String, String), MediaItem?>{};
    for (final entry in _titles) {
      final item = entry.item;
      void bind(String? source, String? id) {
        final provider = _source(source);
        if (provider.isEmpty || id == null || id.trim().isEmpty) return;
        final key = (entry.category, provider, id.trim());
        // Null means several different records claim this identity.
        index.update(
          key,
          (current) => current?.id == item.id ? current : null,
          ifAbsent: () => item,
        );
      }

      bind(item.externalSource, item.externalId);
      for (final link in item.searchLinks) {
        bind(link.source, link.externalId);
      }
    }
    return index;
  }

  String? addedId(ExternalMedia result) {
    final item =
        _bySource[(
          result.type,
          _source(result.externalSource),
          result.externalId.trim(),
        )];
    if (item == null) return null;
    final year = result.releaseYear;
    if (year != null &&
        year > 0 &&
        (item.releaseYear ?? 0) > 0 &&
        item.releaseYear != year) {
      return null;
    }
    return item.id;
  }

  List<OmniLibraryMatch> find(
    String query, {
    required String category,
    required String source,
  }) {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty && category == 'all' && source.isEmpty) {
      return [for (final item in recent) (item: item, alternateTitle: null)];
    }
    final hits = <({OmniLibraryMatch match, int rank})>[];
    final franchises = <String>{};
    for (final entry in _titles) {
      if (category != 'all' && entry.category != category) continue;
      if (source.isNotEmpty && !entry.sources.contains(source)) continue;
      final rank = entry.rank(needle);
      final alias = entry.title.contains(needle)
          ? null
          : entry.alternate(needle);
      if (rank == null && alias == null) continue;
      if (entry.item.franchiseId case final id?) franchises.add(id);
      hits.add((
        match: (item: entry.item, alternateTitle: alias),
        rank: rank ?? 3,
      ));
    }
    hits.sort((a, b) => a.rank.compareTo(b.rank));
    final matches = [
      for (final group in _groups)
        if (franchises.contains(group.item.id) ||
            category == 'all' && source.isEmpty && group.rank(needle) != null)
          (item: group.item, alternateTitle: null),
      for (final hit in hits) hit.match,
    ];
    if (needle.isEmpty) {
      return _recent(matches, (match) => match.item);
    }
    return matches.take(30).toList();
  }
}

class _IndexedTitle {
  _IndexedTitle(this.item)
    : title = item.title.toLowerCase(),
      groupTitle = item.franchiseName?.toLowerCase(),
      category = item.isAnime == true ? 'anime' : item.type.wire,
      sources = {
        ...item.searchSources,
        if (item.externalSource case final source?) source.toLowerCase(),
      },
      alternates = {
        for (final title in [...item.searchTitles, ?item.romajiTitle])
          title: title.toLowerCase(),
      };

  final MediaItem item;
  final String title;
  final String? groupTitle;
  final String category;
  final Set<String> sources;
  final Map<String, String> alternates;

  int? rank(String needle) {
    if (title == needle) return 0;
    if (title.startsWith(needle)) return 1;
    if (title.contains(needle) || groupTitle?.contains(needle) == true) {
      return 2;
    }
    return null;
  }

  String? alternate(String needle) {
    for (final entry in alternates.entries) {
      if (entry.value.contains(needle)) return entry.key;
    }
    return null;
  }
}
