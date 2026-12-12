library;

import 'package:flutter/foundation.dart';

import '../entities/media/model/progress_rules.dart';
import '../shared/api/navigation_categories.dart';
import '../shared/types/enums.dart';
import '../shared/types/models.dart';

/// `type LibrarySort = "newest" | "oldest" | "rating" | "title"` (FilterBar).
typedef LibrarySort = String;

/// Criteria for sorting the library with multiple priorities.
enum SortCriterion {
  completedAt('completedAt', SortOrder.desc),
  activityDate('sortActivityDate', SortOrder.desc),
  title('title', SortOrder.asc),
  userRating('userRating', SortOrder.desc),
  releaseYear('releaseYear', SortOrder.desc),
  createdAt('createdAt', SortOrder.desc),
  progress('progress', SortOrder.desc);

  final String wire;
  final SortOrder defaultDirection;

  const SortCriterion(this.wire, this.defaultDirection);

  static SortCriterion? tryFromWire(String? wire) {
    if (wire == null) return null;
    for (final value in values) {
      if (value.wire == wire) return value;
    }
    return null;
  }

  SortBy toSortBy() => switch (this) {
    SortCriterion.completedAt => SortBy.completedAt,
    SortCriterion.activityDate => SortBy.activityDate,
    SortCriterion.title => SortBy.title,
    SortCriterion.userRating => SortBy.score,
    SortCriterion.releaseYear => SortBy.releaseYear,
    SortCriterion.createdAt => SortBy.createdAt,
    SortCriterion.progress => SortBy.progress,
  };
}

/// A single priority in the library sort order.
@immutable
class SortRule {
  final SortCriterion criterion;
  final bool enabled;
  final SortOrder direction;

  const SortRule({
    required this.criterion,
    required this.enabled,
    required this.direction,
  });

  SortRule copyWith({
    SortCriterion? criterion,
    bool? enabled,
    SortOrder? direction,
  }) => SortRule(
    criterion: criterion ?? this.criterion,
    enabled: enabled ?? this.enabled,
    direction: direction ?? this.direction,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'criterion': criterion.wire,
    'enabled': enabled,
    'direction': direction.wire,
  };

  static SortRule? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final criterion = SortCriterion.tryFromWire(raw['criterion'] as String?);
    if (criterion == null) return null;
    final enabled = raw['enabled'] is bool ? raw['enabled'] as bool : false;
    final direction =
        SortOrder.tryFromWire('${raw['direction'] ?? ''}') ??
        criterion.defaultDirection;
    return SortRule(
      criterion: criterion,
      enabled: enabled,
      direction: direction,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SortRule &&
      other.criterion == criterion &&
      other.enabled == enabled &&
      other.direction == direction;

  @override
  int get hashCode => Object.hash(criterion, enabled, direction);
}

/// Sort by completion date descending, then title ascending. Other criteria are disabled by default.
const List<SortRule> defaultSortPriorities = <SortRule>[
  SortRule(
    criterion: SortCriterion.completedAt,
    enabled: true,
    direction: SortOrder.desc,
  ),
  SortRule(
    criterion: SortCriterion.title,
    enabled: true,
    direction: SortOrder.asc,
  ),
  SortRule(
    criterion: SortCriterion.userRating,
    enabled: false,
    direction: SortOrder.desc,
  ),
  SortRule(
    criterion: SortCriterion.releaseYear,
    enabled: false,
    direction: SortOrder.desc,
  ),
  SortRule(
    criterion: SortCriterion.createdAt,
    enabled: false,
    direction: SortOrder.desc,
  ),
  SortRule(
    criterion: SortCriterion.progress,
    enabled: false,
    direction: SortOrder.desc,
  ),
  SortRule(
    criterion: SortCriterion.activityDate,
    enabled: false,
    direction: SortOrder.desc,
  ),
];

/// Populates missing sort criteria and removes duplicates.
List<SortRule> normalizeSortPriorities(List<SortRule> raw) {
  final seen = <SortCriterion>{};
  final result = <SortRule>[];
  for (final rule in raw) {
    if (seen.add(rule.criterion)) {
      result.add(rule);
    }
  }
  for (final fallback in defaultSortPriorities) {
    if (seen.add(fallback.criterion)) {
      result.add(fallback.copyWith(enabled: false));
    }
  }
  return List<SortRule>.unmodifiable(result);
}

List<SortRule> deserializeSortPriorities(Object? raw) {
  if (raw is! List) return defaultSortPriorities;
  final parsed = <SortRule>[];
  for (final item in raw) {
    final rule = SortRule.fromJson(item);
    if (rule != null) parsed.add(rule);
  }
  return parsed.isEmpty
      ? defaultSortPriorities
      : normalizeSortPriorities(parsed);
}

/// Compares active priorities in order. Missing values always sort last.
int compareMediaItems(MediaItem a, MediaItem b, List<SortRule> priorities) {
  for (final rule in priorities) {
    if (!rule.enabled) continue;
    final cmp = _compareByCriterion(a, b, rule);
    if (cmp != 0) return cmp;
  }
  return 0;
}

/// Sorts stably and computes each item's sort keys before comparing.
List<MediaItem> sortMediaItems(
  List<MediaItem> items,
  List<SortRule> priorities,
) {
  if (items.length <= 1) return List<MediaItem>.of(items);
  final activeRules = <SortRule>[
    for (final rule in priorities)
      if (rule.enabled) rule,
  ];
  if (activeRules.isEmpty) return List<MediaItem>.of(items);

  var needCompletedAt = false;
  var needActivityAt = false;
  var needTitle = false;
  var needCreatedAt = false;
  for (final r in activeRules) {
    switch (r.criterion) {
      case SortCriterion.completedAt:
        needCompletedAt = true;
      case SortCriterion.activityDate:
        needActivityAt = true;
      case SortCriterion.title:
        needTitle = true;
      case SortCriterion.createdAt:
        needCreatedAt = true;
      case SortCriterion.userRating:
      case SortCriterion.releaseYear:
      case SortCriterion.progress:
        break;
    }
  }

  final n = items.length;
  final completedMs = needCompletedAt ? List<int?>.filled(n, null) : null;
  final activityMs = needActivityAt ? List<int?>.filled(n, null) : null;
  final lowerTitles = needTitle ? List<String>.filled(n, '') : null;
  final createdMs = needCreatedAt ? List<int?>.filled(n, null) : null;

  for (var i = 0; i < n; i++) {
    final item = items[i];
    if (completedMs != null) completedMs[i] = _completionTimestampMs(item);
    if (activityMs != null) activityMs[i] = _activityTimestampMs(item);
    if (lowerTitles != null) lowerTitles[i] = item.title.trim().toLowerCase();
    if (createdMs != null) {
      createdMs[i] = DateTime.tryParse(item.createdAt)?.millisecondsSinceEpoch;
    }
  }

  final indices = List<int>.generate(n, (i) => i);
  indices.sort((ia, ib) {
    final a = items[ia];
    final b = items[ib];
    for (final rule in activeRules) {
      final desc = rule.direction == SortOrder.desc;
      int cmp;
      switch (rule.criterion) {
        case SortCriterion.completedAt:
          cmp = _compareNullableNumber(completedMs![ia], completedMs[ib], desc);
        case SortCriterion.activityDate:
          cmp = _compareNullableNumber(activityMs![ia], activityMs[ib], desc);
        case SortCriterion.title:
          cmp = lowerTitles![ia].compareTo(lowerTitles[ib]);
          if (desc) cmp = -cmp;
        case SortCriterion.userRating:
          cmp = _compareNullableNumber(
            _validPositive(a.userRating ?? a.score),
            _validPositive(b.userRating ?? b.score),
            desc,
          );
        case SortCriterion.releaseYear:
          cmp = _compareNullableNumber(
            _validPositive(a.releaseYear),
            _validPositive(b.releaseYear),
            desc,
          );
        case SortCriterion.createdAt:
          cmp = _compareNullableNumber(createdMs![ia], createdMs[ib], desc);
        case SortCriterion.progress:
          cmp = readCardProgress(a).compareTo(readCardProgress(b));
          if (desc) cmp = -cmp;
      }
      if (cmp != 0) return cmp;
    }
    return ia.compareTo(ib);
  });
  return [for (final i in indices) items[i]];
}

int _compareByCriterion(MediaItem a, MediaItem b, SortRule rule) {
  final desc = rule.direction == SortOrder.desc;
  switch (rule.criterion) {
    case SortCriterion.completedAt:
      return _compareNullableNumber(
        _completionTimestampMs(a),
        _completionTimestampMs(b),
        desc,
      );
    case SortCriterion.activityDate:
      return _compareNullableNumber(
        _activityTimestampMs(a),
        _activityTimestampMs(b),
        desc,
      );
    case SortCriterion.title:
      final cmp = a.title.trim().toLowerCase().compareTo(
        b.title.trim().toLowerCase(),
      );
      return desc ? -cmp : cmp;
    case SortCriterion.userRating:
      return _compareNullableNumber(
        _validPositive(a.userRating ?? a.score),
        _validPositive(b.userRating ?? b.score),
        desc,
      );
    case SortCriterion.releaseYear:
      return _compareNullableNumber(
        _validPositive(a.releaseYear),
        _validPositive(b.releaseYear),
        desc,
      );
    case SortCriterion.createdAt:
      return _compareNullableNumber(
        DateTime.tryParse(a.createdAt)?.millisecondsSinceEpoch,
        DateTime.tryParse(b.createdAt)?.millisecondsSinceEpoch,
        desc,
      );
    case SortCriterion.progress:
      final cmp = readCardProgress(a).compareTo(readCardProgress(b));
      return desc ? -cmp : cmp;
  }
}

final _sqliteTimestampWithoutOffset = RegExp(r'^\d{4}-\d{2}-\d{2}T[\d:.]+$');

int? _completionTimestampMs(MediaItem item) {
  final raw =
      item.completionSortDate ?? item.finishedAt ?? item.steamLastPlayedAt;
  if (raw == null || raw.isEmpty) return null;
  // SQLite stores completion timestamps in UTC and can return them without a zone.
  final utc = _sqliteTimestampWithoutOffset.hasMatch(raw) ? '${raw}Z' : raw;
  return DateTime.tryParse(utc)?.millisecondsSinceEpoch;
}

int? _activityTimestampMs(MediaItem item) => DateTime.tryParse(
  item.sortActivityDate ??
      item.lastActivityAt ??
      item.finishedAt ??
      item.updatedAt ??
      item.createdAt,
)?.millisecondsSinceEpoch;

num? _validPositive(num? value) => (value != null && value > 0) ? value : null;

int _compareNullableNumber(num? a, num? b, bool desc) {
  if (a == null && b == null) return 0;
  if (a == null) return 1;
  if (b == null) return -1;
  final cmp = a.compareTo(b);
  return desc ? -cmp : cmp;
}

/// Promoted category IDs are supplied by settings.
const List<String> baseCategories = <String>[
  'tvshow',
  'movie',
  'anime',
  'manga',
  'game',
  'book',
];

typedef Category = String;

const defaultStatusGroupOrder = [
  MediaStatus.inProgress,
  MediaStatus.planned,
  MediaStatus.completed,
  MediaStatus.onHold,
  MediaStatus.dropped,
];

List<MediaStatus> deserializeStatusGroupOrder(Object? value) {
  if (value is! List) return defaultStatusGroupOrder;
  final order = <MediaStatus>{
    for (final name in value)
      for (final status in defaultStatusGroupOrder)
        if (status.name == name) status,
    ...defaultStatusGroupOrder,
  };
  return List.unmodifiable(order);
}

class StatusSection {
  final MediaStatus status;
  final String title;

  const StatusSection({required this.status, required this.title});
}

class StatusGroup {
  final MediaStatus status;
  final String title;
  final List<MediaItem> items;

  const StatusGroup({
    required this.status,
    required this.title,
    required this.items,
  });
}

/// API statuses are numeric. Persisted statuses can be strings, so compare them numerically.
List<MediaItem> filterByStatus(List<MediaItem> items, String status) {
  if (status == 'all') return items;
  final needle = int.tryParse(status);
  return items.where((item) => item.status.value == needle).toList();
}

List<StatusGroup> buildStatusGroups(
  List<MediaItem> items,
  String status,
  List<StatusSection> sections,
) {
  // Keep explicit status buckets because the planned status has value zero.
  final buckets = <int, List<MediaItem>>{};
  for (final section in sections) {
    buckets[section.status.value] = <MediaItem>[];
  }
  for (final item in items) {
    buckets[item.status.value]?.add(item);
  }

  return [
        for (final section in sections)
          StatusGroup(
            status: section.status,
            title: section.title,
            items: buckets[section.status.value] ?? <MediaItem>[],
          ),
      ]
      .where(
        (group) => status == 'all'
            ? group.items.isNotEmpty
            : group.status.value == int.tryParse(status),
      )
      .toList();
}

MediaFilters categoryFilters(
  String category,
  String search,
  String sort, {
  List<SortRule>? sortPriorities,
  List<PromotedSubcategory> promoted = const <PromotedSubcategory>[],
}) {
  final SortRule? primaryRule = sortPriorities?.cast<SortRule?>().firstWhere(
    (r) => r != null && r.enabled,
    orElse: () => null,
  );
  final MediaFilters baseSort = primaryRule != null
      ? MediaFilters(
          sortBy: primaryRule.criterion.toSortBy(),
          sortOrder: primaryRule.direction,
        )
      : sortFilters(sort);
  final base = baseSort.copyWithFields(
    search: search.trim().isEmpty ? null : search.trim(),
  );

  // Request a promoted category by parent type and subcategory ID. The server handles membership and excludes promoted items from the parent category.
  for (final promotedCategory in promoted) {
    if (promotedCategory.id == category) {
      return base.copyWithFields(
        type: MediaType.fromWire(promotedCategory.parentType.toLowerCase()),
        subId: promotedCategory.id,
      );
    }
  }

  switch (category) {
    case 'anime':
      return base.copyWithFields(isAnime: true);
    case 'tvshow':
      return base.copyWithFields(type: MediaType.tvshow, isAnime: false);
    case 'movie':
      return base.copyWithFields(type: MediaType.movie, isAnime: false);
    default:
      return base.copyWithFields(type: MediaType.fromWire(category));
  }
}

MediaFilters sortFilters(String value) {
  switch (value) {
    case 'oldest':
      return const MediaFilters(
        sortBy: SortBy.createdAt,
        sortOrder: SortOrder.asc,
      );
    case 'rating':
      return const MediaFilters(
        sortBy: SortBy.score,
        sortOrder: SortOrder.desc,
      );
    case 'title':
      return const MediaFilters(sortBy: SortBy.title, sortOrder: SortOrder.asc);
    default:
      return const MediaFilters(
        sortBy: SortBy.createdAt,
        sortOrder: SortOrder.desc,
      );
  }
}
