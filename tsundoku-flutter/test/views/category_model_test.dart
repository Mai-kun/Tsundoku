import 'package:flutter_test/flutter_test.dart';
import 'package:tsundoku_flutter/shared/api/navigation_categories.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/views/category_model.dart';

/// Прямой перенос vitest-кейсов `categoryModel.test.ts`.
void main() {
  final sections = <StatusSection>[
    StatusSection(status: MediaStatus.inProgress, title: 'In progress'),
    StatusSection(status: MediaStatus.planned, title: 'Planned'),
    StatusSection(status: MediaStatus.completed, title: 'Completed'),
    StatusSection(status: MediaStatus.onHold, title: 'On hold'),
    StatusSection(status: MediaStatus.dropped, title: 'Dropped'),
  ];

  // API присылает status числом; строка может прийти из JSON-parsed
  // localStorage — сравнение везде численное (1-в-1 Number()).
  // MediaItem.fromJson парсит status строго из num — строковый вариант
  // проверяется через filterByStatus/buildStatusGroups (int.tryParse).
  MediaItem item(String id, Object status) {
    return MediaItem.fromJson({
      'id': id,
      'type': 'game',
      'title': id,
      'status': status,
      'createdAt': '2026-11-21T00:00:00Z',
    });
  }

  test(
    'groups items by status and skips empty sections when filtering by all',
    () {
      final items = [item('a', 1), item('b', 1), item('c', 2)];

      final groups = buildStatusGroups(items, 'all', sections);

      expect(groups.map((g) => g.status).toList(), [
        MediaStatus.inProgress,
        MediaStatus.completed,
      ]);
      expect(groups[0].items.map((e) => e.id).toList(), ['a', 'b']);
      expect(groups[1].items.map((e) => e.id).toList(), ['c']);
    },
  );

  test('keeps only the selected section and compares statuses numerically', () {
    final items = [item('a', 2), item('b', 0)];

    final groups = buildStatusGroups(items, '2', sections);

    expect(groups, hasLength(1));
    expect(groups.single.status, MediaStatus.completed);
    expect(groups.single.items.map((e) => e.id).toList(), ['a']);
  });

  test('filters the flat list with numeric status comparison', () {
    final items = [item('a', 2), item('b', 0)];

    expect(filterByStatus(items, '2').map((e) => e.id).toList(), ['a']);
    expect(filterByStatus(items, 'all'), hasLength(2));
  });

  test('maps every category to the matching media query filters', () {
    final anime = categoryFilters('anime', '', 'newest');
    expect(anime.isAnime, isTrue);
    expect(anime.sortBy, SortBy.createdAt);
    expect(anime.sortOrder, SortOrder.desc);
    expect(anime.search, isNull);
    expect(anime.type, isNull);

    final tv = categoryFilters('tvshow', '', 'newest');
    expect(tv.type, MediaType.tvshow);
    expect(tv.isAnime, isFalse);

    final movie = categoryFilters('movie', '', 'newest');
    expect(movie.type, MediaType.movie);
    expect(movie.isAnime, isFalse);

    expect(categoryFilters('manga', '', 'newest').type, MediaType.manga);
    expect(categoryFilters('game', '', 'newest').type, MediaType.game);
    expect(categoryFilters('book', '', 'newest').type, MediaType.book);
  });

  test('search: пустая строка → null, непустая → trim', () {
    expect(categoryFilters('game', '  ', 'newest').search, isNull);
    expect(categoryFilters('game', '  ведьмак  ', 'newest').search, 'ведьмак');
  });

  test('sortFilters: newest/oldest/rating/title 1-в-1', () {
    expect(sortFilters('newest').sortBy, SortBy.createdAt);
    expect(sortFilters('newest').sortOrder, SortOrder.desc);
    expect(sortFilters('oldest').sortOrder, SortOrder.asc);
    expect(sortFilters('rating').sortBy, SortBy.score);
    expect(sortFilters('title').sortOrder, SortOrder.asc);
  });

  test('вынесенная подкатегория: type=parent + subId, без isAnime', () {
    final promoted = [
      const PromotedSubcategory(
        id: 'comics',
        label: 'Комиксы',
        icon: 'bookmark',
        parentType: 'Book',
        matchKind: 'format',
        matchValue: 'comics',
      ),
    ];
    final f = categoryFilters('comics', '', 'newest', promoted: promoted);
    expect(f.type, MediaType.book);
    expect(f.subId, 'comics');
    expect(f.isAnime, isNull, reason: 'isAnime не ставится для вынесенных');
  });

  test('baseCategories 1-в-1 с исходником', () {
    expect(baseCategories, [
      'tvshow',
      'movie',
      'anime',
      'manga',
      'game',
      'book',
    ]);
  });

  test(
    'group activity, decimal rating and total progress sort with titles',
    () {
      final ordinary = item('regular', 1).copyWithFields(
        hoursPlayed: 23,
        score: 9,
        lastActivityAt: '2026-03-01T00:00:00Z',
      );
      final group = MediaItem.fromJson({
        'id': 'group',
        'title': 'Long cycle',
        'type': 'game',
        'status': 1,
        'createdAt': '2026-01-01T00:00:00Z',
        'isGroup': true,
        'sortActivityDate': '2026-04-01T00:00:00Z',
        'score': 9,
        'userRating': 8.7,
        'sumCurrent': 30,
      });
      MediaItem first(SortCriterion criterion) => sortMediaItems(
        [ordinary, group],
        [
          SortRule(
            criterion: criterion,
            enabled: true,
            direction: SortOrder.desc,
          ),
        ],
      ).first;
      expect(first(SortCriterion.activityDate), same(group));
      expect(first(SortCriterion.userRating), same(ordinary));
      expect(first(SortCriterion.progress), same(group));
    },
  );

  group('multi-level cascade sort (SortCriterion / sortMediaItems)', () {
    MediaItem media({
      required String id,
      required String title,
      String type = 'manga',
      int status = 2,
      String? finishedAt,
      String? lastActivityAt,
      String? steamLastPlayedAt,
      String? sortActivityDate,
      String? completionSortDate,
      bool isGroup = false,
      int? score,
      int? releaseYear,
      String createdAt = '2026-01-01T00:00:00Z',
      int? currentChapter,
      int? totalEpisodesWatched,
    }) {
      return MediaItem.fromJson({
        'id': id,
        'type': type,
        'title': title,
        'status': status,
        'finishedAt': finishedAt,
        'lastActivityAt': lastActivityAt,
        'steamLastPlayedAt': steamLastPlayedAt,
        'sortActivityDate': sortActivityDate,
        'completionSortDate': completionSortDate,
        'isGroup': isGroup,
        'score': score,
        'releaseYear': releaseYear,
        'createdAt': createdAt,
        'currentChapter': currentChapter,
        'totalEpisodesWatched': totalEpisodesWatched,
      });
    }

    test(
      'defaultSortPriorities starts with completedAt desc then title asc',
      () {
        expect(defaultSortPriorities[0].criterion, SortCriterion.completedAt);
        expect(defaultSortPriorities[0].enabled, isTrue);
        expect(defaultSortPriorities[0].direction, SortOrder.desc);

        expect(defaultSortPriorities[1].criterion, SortCriterion.title);
        expect(defaultSortPriorities[1].enabled, isTrue);
        expect(defaultSortPriorities[1].direction, SortOrder.asc);

        expect(defaultSortPriorities.skip(2).every((r) => !r.enabled), isTrue);
      },
    );

    test('completedAt uses completion or Steam last-played dates and leaves undated items to the next rule', () {
      final items = [
        media(
          id: 'hl-z',
          title: 'Zeta HentaiLib',
          finishedAt: null,
          lastActivityAt: null,
        ),
        media(
          id: 'al-old',
          title: 'Old Read',
          finishedAt: '2024-02-10T00:00:00Z',
        ),
        media(
          id: 'al-tie-b',
          title: 'Bravo Tie',
          finishedAt: '2025-05-01T00:00:00Z',
        ),
        media(
          id: 'al-tie-a',
          title: 'Alpha Tie',
          finishedAt: '2025-05-01T00:00:00',
        ),
        media(
          id: 'al-active',
          title: 'Reading Now',
          status: 1,
          lastActivityAt: '2025-06-01T00:00:00Z',
        ),
        media(
          id: 'hl-a',
          title: 'Alpha HentaiLib',
          finishedAt: null,
          lastActivityAt: null,
        ),
        media(
          id: 'group',
          title: 'New Group',
          isGroup: true,
          sortActivityDate: '2026-07-01T00:00:00Z',
        ),
        media(
          id: 'dated-group',
          title: 'Dated Group',
          isGroup: true,
          completionSortDate: '2024-12-01T00:00:00Z',
          sortActivityDate: '2026-07-01T00:00:00Z',
        ),
        media(
          id: 'steam',
          title: 'Steam game',
          type: 'game',
          steamLastPlayedAt: '2025-06-01T00:00:00Z',
        ),
        media(
          id: 'steam-finished',
          title: 'Finished Steam game',
          type: 'game',
          steamLastPlayedAt: '2026-01-01T00:00:00Z',
          finishedAt: '2024-02-12T00:00:00Z',
        ),
      ];

      final descOrder = [
        'steam',
        'al-tie-a',
        'al-tie-b',
        'dated-group',
        'steam-finished',
        'al-old',
        'hl-a',
        'group',
        'al-active',
        'hl-z',
      ];
      final desc = sortMediaItems(items, defaultSortPriorities);
      expect(desc.map((e) => e.id), descOrder);
      final direct = [...items]
        ..sort((a, b) => compareMediaItems(a, b, defaultSortPriorities));
      expect(direct.map((e) => e.id), descOrder);

      final ascRules = [
        defaultSortPriorities[0].copyWith(direction: SortOrder.asc),
        defaultSortPriorities[1],
      ];
      final asc = sortMediaItems(items, ascRules);
      expect(asc.map((e) => e.id).toList(), [
        'al-old',
        'steam-finished',
        'dated-group',
        'al-tie-a',
        'al-tie-b',
        'steam',
        'hl-a',
        'group',
        'al-active',
        'hl-z',
      ]);
    });

    test('userRating and releaseYear keep nulls at bottom regardless of direction and cascade to next rule', () {
      final items = [
        media(id: '1', title: 'Charlie', score: null, releaseYear: 2020),
        media(id: '2', title: 'Beta', score: 8, releaseYear: null),
        media(id: '3', title: 'Alpha', score: 8, releaseYear: 2022),
        media(id: '4', title: 'Delta', score: 10, releaseYear: 2019),
        media(id: '5', title: 'Aaron', score: null, releaseYear: 2025),
      ];

      final byRatingAsc = sortMediaItems(items, const [
        SortRule(
          criterion: SortCriterion.userRating,
          enabled: true,
          direction: SortOrder.asc,
        ),
        SortRule(
          criterion: SortCriterion.releaseYear,
          enabled: true,
          direction: SortOrder.desc,
        ),
        SortRule(
          criterion: SortCriterion.title,
          enabled: true,
          direction: SortOrder.asc,
        ),
      ]);
      expect(byRatingAsc.map((e) => e.id).toList(), ['3', '2', '4', '5', '1']);
    });

    test('progress and createdAt cascade sorting works across media types', () {
      final items = [
        media(
          id: 'a',
          title: 'Manga 50',
          type: 'manga',
          currentChapter: 50,
          createdAt: '2024-01-01T00:00:00Z',
        ),
        media(
          id: 'b',
          title: 'Anime 50',
          type: 'tvshow',
          totalEpisodesWatched: 50,
          createdAt: '2025-01-01T00:00:00Z',
        ),
        media(
          id: 'c',
          title: 'Manga 120',
          type: 'manga',
          currentChapter: 120,
          createdAt: '2023-01-01T00:00:00Z',
        ),
      ];

      final sorted = sortMediaItems(items, const [
        SortRule(
          criterion: SortCriterion.progress,
          enabled: true,
          direction: SortOrder.desc,
        ),
        SortRule(
          criterion: SortCriterion.createdAt,
          enabled: true,
          direction: SortOrder.desc,
        ),
      ]);
      expect(sorted.map((e) => e.id).toList(), ['c', 'b', 'a']);
    });

    test('categoryFilters uses primary active sort priority for API query', () {
      final f = categoryFilters(
        'manga',
        '',
        'newest',
        sortPriorities: defaultSortPriorities,
      );
      expect(f.type, MediaType.manga);
      expect(f.sortBy, SortBy.completedAt);
      expect(f.sortOrder, SortOrder.desc);
    });
  });
}
