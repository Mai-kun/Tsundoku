import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api.dart';
import '../api/server_session.dart';
import '../types/models.dart';

typedef OmniLibraryMatch = ({MediaItem item, String? alternateTitle});
typedef OmniLibraryState = ({OmniLibraryIndex? snapshot, bool isCurrent});

final omniLibraryProvider = NotifierProvider<OmniLibrary, OmniLibraryState>(
  OmniLibrary.new,
);

/// The application refreshes this snapshot on startup and library changes.
/// Reading it from a search field never starts a request.
class OmniLibrary extends Notifier<OmniLibraryState> {
  Timer? _timer;
  int _revision = 0;
  Future<List<MediaItem>>? _cardRequest;

  @override
  OmniLibraryState build() {
    ref.watch(serverDataRevisionProvider);
    _revision++;
    _cardRequest = null;
    ref.onDispose(() => _timer?.cancel());
    return (snapshot: null, isCurrent: false);
  }

  void refresh({bool clear = false, bool immediate = false}) {
    ++_revision;
    _cardRequest = null;
    _timer?.cancel();
    state = (snapshot: clear ? null : state.snapshot, isCurrent: false);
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
    return _cardRequest ??= _loadCards(_revision);
  }

  Future<List<MediaItem>> _loadCards(int revision) async {
    final api = ref.read(apiClientProvider);
    final serverRevision = ref.read(serverDataRevisionProvider);
    bool isCurrentServer() =>
        ref.mounted && serverRevision == ref.read(serverDataRevisionProvider);
    final List<MediaItem> cards;
    try {
      cards = await api.getAllLibraryCards(includeSearchFields: true);
    } catch (_) {
      if (isCurrentServer()) {
        if (revision != _revision) return loadCards();
        _cardRequest = null;
      }
      rethrow;
    }
    if (!isCurrentServer()) return cards;
    if (revision != _revision) return loadCards();
    final groups = cards.where((item) => item.isGroup).toList();
    state = (
      snapshot: OmniLibraryIndex(
        cards.where((item) => !item.isGroup),
        groups: groups,
      ),
      isCurrent: groups.isEmpty,
    );
    if (groups.isNotEmpty) {
      unawaited(_loadMembers(api, groups, revision, serverRevision));
    }
    return cards;
  }

  Future<void> _loadMembers(
    TsundokuApi api,
    List<MediaItem> groups,
    int revision,
    int serverRevision,
  ) async {
    try {
      final items = await api.getAllMediaMembers(includeSearchFields: true);
      if (ref.mounted &&
          revision == _revision &&
          serverRevision == ref.read(serverDataRevisionProvider)) {
        state = (
          snapshot: OmniLibraryIndex(items, groups: groups),
          isCurrent: true,
        );
      }
    } catch (_) {
      // Keep the last snapshot usable without treating it as proof of a miss.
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
  late final _idByExternalId = {
    for (final entry in _titles)
      if (entry.item.externalId case final id? when id.isNotEmpty)
        (entry.category, id): entry.item.id,
  };
  late final _idByTitle = {
    for (final entry in _titles) entry.title: entry.item.id,
  };
  late final _itemsById = {
    for (final entry in [..._titles, ..._groups]) entry.item.id: entry.item,
  };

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

  String? addedId(String type, String externalId, String title) =>
      _idByExternalId[(type, externalId)] ?? _idByTitle[title.toLowerCase()];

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
