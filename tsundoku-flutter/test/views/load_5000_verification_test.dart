import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/app/app.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/jobs_client.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/views/history_view.dart';
import 'package:tsundoku_flutter/views/home_view.dart';
import 'package:tsundoku_flutter/views/media_detail_view.dart';
import 'package:tsundoku_flutter/views/settings_view.dart';
import 'package:tsundoku_flutter/views/stats_view.dart';
import 'package:tsundoku_flutter/widgets/stats/top_genres_bar.dart';

class _NoopJobs extends JobsClientController {
  @override
  void connect() {}
}

class _Load5000StubAdapter implements HttpClientAdapter {
  _Load5000StubAdapter({this.itemCount = 5000}) {
    final genresPool = [
      'Action',
      'Adventure',
      'Comedy',
      'Drama',
      'Fantasy',
      'Sci-Fi',
      'Mystery',
      'Psychological',
    ];
    final items = <Map<String, dynamic>>[];
    final movieItems = <Map<String, dynamic>>[];
    final animeItems = <Map<String, dynamic>>[];
    for (var i = 0; i < itemCount; i++) {
      final mod = i % 5;
      final type = switch (mod) {
        0 => 'movie',
        1 => 'tvshow',
        2 => 'game',
        3 => 'book',
        _ => 'manga',
      };
      final isAnime = type == 'tvshow' && i % 2 == 1;
      final status = i % 5; // 0..4
      final day = (i % 28) + 1;
      final month = ((i ~/ 28) % 12) + 1;
      final year = 2020 + ((i ~/ 336) % 6);
      final stamp =
          '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}T12:00:00Z';
      final json = <String, dynamic>{
        'id': 'item-$i',
        'type': type,
        'isAnime': isAnime,
        'title': 'Bench Item $i',
        'status': status,
        'score': (i % 3 == 0) ? null : 5 + (i % 6),
        'genres':
            '${genresPool[i % genresPool.length]},${genresPool[(i + 2) % genresPool.length]}',
        'releaseYear': 1990 + (i % 35),
        'createdAt': stamp,
        'updatedAt': stamp,
        'lastActivityAt': stamp,
        'finishedAt': status == 2 ? stamp : null,
        'currentEpisode': type == 'tvshow' ? (i % 12) : null,
        'totalEpisodes': type == 'tvshow' ? 24 : null,
        'currentPage': type == 'book' ? (i % 150) : null,
        'totalPages': type == 'book' ? 320 : null,
        'currentChapter': type == 'manga' ? (i % 60) : null,
        'totalChapters': type == 'manga' ? 120 : null,
        'hoursPlayed': type == 'game' ? (i % 90) : null,
      };
      items.add(json);
      if (type == 'movie') movieItems.add(json);
      if (isAnime) animeItems.add(json);
    }
    _allMedia = items;
    _movies = movieItems;
    _anime = animeItems;

    // Full TV detail with 10 seasons * 12 eps = 120 episodes + 40 related entries
    final seasons = <Map<String, dynamic>>[];
    for (var s = 1; s <= 10; s++) {
      final eps = <Map<String, dynamic>>[];
      for (var e = 1; e <= 12; e++) {
        eps.add({
          'id': 'ep-$s-$e',
          'episodeNumber': e,
          'title': 'Episode $s.$e',
          'watched': s == 1,
        });
      }
      seasons.add({
        'id': 'season-$s',
        'seasonNumber': s,
        'name': 'Season $s',
        'episodeCount': 12,
        'currentEpisode': s == 1 ? 12 : 0,
        'episodes': eps,
      });
    }
    final related = <Map<String, dynamic>>[];
    for (var r = 0; r < 40; r++) {
      related.add({
        'id': 'rel-$r',
        'title': 'Related Work $r',
        'type': 'anime',
        'relationType': 'SEQUEL',
        'rawRelationType': 'SEQUEL',
        'year': 2010 + (r % 15),
        'score': 8.2,
      });
    }
    _detailJsonById = {
      for (var k = 0; k < 5; k++)
        'item-$k': jsonEncode({
          'id': 'item-$k',
          'type': 'tvshow',
          'isAnime': true,
          'title': 'Bench Item $k',
          'status': 1,
          'score': 8,
          'totalEpisodes': 120,
          'currentEpisode': 12,
          'createdAt': '2024-01-01T00:00:00Z',
          'updatedAt': '2025-01-01T00:00:00Z',
          'seasons': seasons,
          'relatedMediaJson': jsonEncode(related),
          'relatedSource': 'anilist',
          'gallery': [
            for (var g = 0; g < 12; g++)
              {
                'id': 'gal-$g',
                'url': 'https://example.com/g$g.jpg',
                'caption': 'Cap $g',
              },
          ],
          'recommendations': [
            for (var rec = 0; rec < 12; rec++)
              {
                'id': 'rec-$rec',
                'title': 'Rec $rec',
                'source': 'anilist',
                'rating': 8.5,
              },
          ],
        }),
    };

    final dailyActivity = <String, double>{};
    final now = DateTime.now();
    for (var d = 0; d < 200; d++) {
      final dt = now.subtract(Duration(days: d));
      final key =
          '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
      dailyActivity[key] = ((d % 8) + 1).toDouble();
    }

    _statsCompletedJson = jsonEncode({
      'totalTitles': itemCount,
      'completedTitles': 1000,
      'completionRatePercent': 20.0,
      'totalHours': 4200.0,
      'totalDays': 175.0,
      'averageScore': 7.8,
      'currentStreakDays': 14,
      'gameHours': 1200.0,
      'movieHours': 800.0,
      'seriesHours': 900.0,
      'animeHours': 700.0,
      'bookHours': 400.0,
      'mangaHours': 200.0,
      'totalMoviesWatched': 200,
      'totalEpisodesWatched': 1500,
      'totalPagesRead': 45000,
      'totalChaptersRead': 3200,
      'gamesCompleted': 200,
      'moviesCompleted': 200,
      'seriesCompleted': 200,
      'animeCompleted': 100,
      'booksCompleted': 200,
      'mangaCompleted': 200,
      'scoreDistribution': {
        '5': 100,
        '6': 200,
        '7': 300,
        '8': 500,
        '9': 400,
        '10': 250,
      },
      'averageScoreByType': {
        'game': 7.9,
        'movie': 7.7,
        'series': 8.0,
        'anime': 8.5,
        'book': 7.6,
        'manga': 7.8,
      },
      'monthlyCompletions': [
        for (var m = 1; m <= 12; m++)
          {
            'monthYear': '2026-${m.toString().padLeft(2, '0')}',
            'count': 40 + (m * 5),
          },
      ],
      'topGenres': [
        for (var g = 0; g < genresPool.length; g++)
          {
            'genre': genresPool[g],
            'count': 500 - g * 30,
            'percentage': 18.0 - g,
          },
        {'genre': 'Anime', 'count': 999, 'percentage': 99.0},
      ],
      'topGenresByType': {
        for (final typeKey in [
          'game',
          'movie',
          'series',
          'anime',
          'manga',
          'book',
        ])
          typeKey: [
            for (var g = 0; g < genresPool.length; g++)
              {
                'genre': genresPool[g],
                'count': 120 - g * 10,
                'percentage': 20.0 - g,
              },
          ],
      },
      'dailyActivity': dailyActivity,
      'plannedTitles': 1000,
      'unlockedBadgesCount': 6,
      'badges': <dynamic>[],
    });
    _statsAllJson = _statsCompletedJson.replaceFirst(
      '"completedTitles":1000',
      '"completedTitles":3500',
    );

    _tasteJson = jsonEncode({
      'persona': {
        'icon': 'critic',
        'title': 'Строгий критик',
        'description': 'Аналитический подход к 5000 тайтлов',
        'traits': ['Анализ', 'Глубина', 'Дисциплина'],
      },
      'sunkCost': {
        'lowScoreHours': 210.0,
        'percentageOfTotal': 5.0,
        'titlesCount': 85,
        'categoryBreakdown': {'game': 110.0, 'anime': 100.0},
      },
      'divergence': {'hiddenGem': null, 'disappointment': null},
      'genreParadox': [
        {
          'genre': 'Action',
          'total': 400,
          'completed': 320,
          'dropped': 20,
          'completionRate': 80.0,
          'dropRate': 5.0,
        },
      ],
      'eraAffinity': [
        {'era': '2020s', 'count': 2400, 'percentage': 48.0},
        {'era': '2010s', 'count': 1600, 'percentage': 32.0},
      ],
      'genreRadar': [
        for (var g = 0; g < 6; g++)
          {
            'genre': genresPool[g],
            'volumeScore': 0.9 - g * 0.1,
            'averageScore': 7.5 + (g * 0.2),
          },
      ],
      'dropAnalytics': null,
    });

    _historyEventsJson = jsonEncode([
      for (var e = 0; e < 200; e++)
        {
          'id': 'ev-$e',
          'mediaId': 'item-${e % itemCount}',
          'mediaTitle': 'Bench Item ${e % itemCount}',
          'mediaType': 'movie',
          'type': 'StatusChanged',
          'oldValue': '0',
          'newValue': '2',
          'createdAt':
              '2026-01-${((e % 28) + 1).toString().padLeft(2, '0')}T10:00:00Z',
        },
    ]);
  }

  final int itemCount;
  late final List<Map<String, dynamic>> _allMedia;
  late final List<Map<String, dynamic>> _movies;
  late final List<Map<String, dynamic>> _anime;
  late final Map<String, String> _detailJsonById;
  late final String _statsCompletedJson;
  late final String _statsAllJson;
  late final String _tasteJson;
  late final String _historyEventsJson;

  final Map<String, int> requestCounts = <String, int>{};

  void resetCounts() => requestCounts.clear();

  void _bump(String key) {
    requestCounts[key] = (requestCounts[key] ?? 0) + 1;
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.path;
    final qp = options.queryParameters;

    ResponseBody ok(
      String body, [
      Map<String, List<String>> extra = const {},
    ]) => ResponseBody.fromString(
      body,
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
        ...extra,
      },
    );

    if (path.contains('/stats/advanced')) {
      final scope = qp['scope']?.toString() ?? 'completed';
      _bump('stats:$scope');
      return ok(scope == 'all' ? _statsAllJson : _statsCompletedJson);
    }
    if (path.contains('/stats/taste-profile')) {
      final scope = qp['scope']?.toString() ?? 'completed';
      _bump('taste:$scope');
      return ok(_tasteJson);
    }
    if (path.contains('/api/history')) {
      _bump('history');
      return ok(_historyEventsJson);
    }
    if (path.contains('/api/settings/sources')) {
      _bump('sources');
      return ok(
        jsonEncode([
          {
            'id': 'anilist',
            'name': 'AniList',
            'description': 'AniList source',
            'mediaTypes': ['anime', 'manga'],
            'requiresApiKey': false,
            'optionalApiKey': false,
            'isConfigured': true,
            'hasKey': false,
            'isEnabled': true,
            'isScraper': false,
            'hasSession': false,
          },
          {
            'id': 'tmdb',
            'name': 'TMDB',
            'description': 'TMDB source',
            'mediaTypes': ['movie', 'tvshow'],
            'requiresApiKey': false,
            'optionalApiKey': true,
            'isConfigured': true,
            'hasKey': false,
            'isEnabled': true,
            'isScraper': false,
            'hasSession': false,
          },
        ]),
      );
    }
    if (path.contains('/api/settings/storage')) {
      return ok(jsonEncode({'isFirstRunSetupRequired': false}));
    }
    if (path.contains('/api/settings/offline-databases')) {
      return ok(
        jsonEncode({'isEnabled': false, 'databases': [], 'isIndexing': false}),
      );
    }
    if (path.contains('/api/settings/proxy')) {
      return ok(
        jsonEncode({'enabled': false, 'proxyUrl': '', 'hasPassword': false}),
      );
    }
    if (path.contains('/api/settings/category-order') ||
        path.contains('/api/settings/navigation-categories') ||
        path.contains('/api/lists') ||
        path.contains('/api/goals')) {
      return ok('[]');
    }
    if (path.contains('/achievements') || path.contains('/recommendations')) {
      return ok('[]');
    }
    if (path.contains('/related') || path.contains('/enrich')) {
      return ok('[]');
    }
    if (path.contains('/api/calendar/backlog-deadlines')) {
      return ok('[]');
    }
    if (path.contains('/api/calendar')) {
      return ok(jsonEncode({'items': [], 'events': []}));
    }
    for (final entry in _detailJsonById.entries) {
      if (path.endsWith('/api/media/${entry.key}')) {
        _bump('detail:${entry.key}');
        return ok(entry.value);
      }
    }
    if (path.contains('/api/media')) {
      final type = qp['type']?.toString() ?? 'all';
      _bump('media:$type');
      final items = switch (type) {
        'movie' => _movies,
        'anime' => _anime,
        _ => _allMedia,
      };
      final offset = (qp['offset'] as int?) ?? 0;
      final limit = (qp['limit'] as int?) ?? items.length;
      if (path.endsWith('/cycle-chronicle')) {
        return ok(
          jsonEncode({
            'version': 1,
            'hasMore': offset + limit < items.length,
            'rows': [
              for (final item in items.skip(offset).take(limit))
                {...item, 'cycleId': item['id'], 'isCurrent': true},
            ],
          }),
        );
      }
      return ok(jsonEncode(items.skip(offset).take(limit).toList()), {
        'x-total-count': ['${items.length}'],
      });
    }
    return ok('{}');
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('UI 5000-item benchmark: nav switching, card open, stats & views', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final adapter = _Load5000StubAdapter(itemCount: 5000);
    final dio = Dio()
      ..options.baseUrl = 'http://127.0.0.1:5150'
      ..transformer = SyncTransformer()
      ..httpClientAdapter = adapter;
    final api = TsundokuApi(dio);

    // 1. Navigation menu switching under 5000-item library
    final appSw = Stopwatch()..start();
    await tester.pumpWidget(
      TsundokuApp(
        providerOverrides: [
          apiClientProvider.overrideWithValue(api),
          jobsClientProvider.overrideWith(_NoopJobs.new),
        ],
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();
    expect(
      ProviderScope.containerOf(tester.element(find.byType(HomeView)))
          .read(homeCacheProvider)
          .peek(homeKey),
      hasLength(5000),
    );
    final initialMediaRequests = adapter.requestCounts['media:all'];
    expect(initialMediaRequests, 10);
    final initialHomeMs = appSw.elapsedMilliseconds;

    Future<int> switchNav(String label) async {
      final sw = Stopwatch()..start();
      await tester.tap(find.text(label).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      sw.stop();
      return sw.elapsedMilliseconds;
    }

    final toMoviesMs = await switchNav('Фильмы');
    expect(adapter.requestCounts['media:all'], initialMediaRequests);
    expect(adapter.requestCounts['media:movie'], isNull);
    final toStatsMs = await switchNav('Статистика');
    final toHistoryMs = await switchNav('История');
    final toSettingsMs = await switchNav('Настройки');
    final backToMoviesMs = await switchNav('Фильмы');
    final backToStatsMs = await switchNav('Статистика');
    final backToHomeMs = await switchNav('Главная');
    final navReqCounts = Map<String, int>.from(adapter.requestCounts);
    expect(navReqCounts['media:movie'], isNull);

    // 2. StatsView standalone benchmark: initial load, tab switches, scope toggles, category toggles
    adapter.resetCounts();
    final statsMountSw = Stopwatch()..start();
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          apiClientProvider.overrideWithValue(api),
          tProvider.overrideWithValue(translationsFor(Locale.ru)),
        ],
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: const Scaffold(body: SingleChildScrollView(child: StatsView())),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();
    statsMountSw.stop();

    final scopeSw = Stopwatch()..start();
    await tester.tap(find.text('Все с прогрессом'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Только завершённые'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Все с прогрессом'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Только завершённые'));
    await tester.pumpAndSettle();
    scopeSw.stop();

    final tabSwitchSw = Stopwatch()..start();
    for (var k = 0; k < 2; k++) {
      await tester.tap(find.text('Профиль вкуса'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Сводка'));
      await tester.pumpAndSettle();
    }
    tabSwitchSw.stop();

    final statsReqCounts = Map<String, int>.from(adapter.requestCounts);

    // TopGenresBar category switch benchmark
    final genreBarSw = Stopwatch()..start();
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [tProvider.overrideWithValue(translationsFor(Locale.ru))],
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: Scaffold(
            body: TopGenresBar(
              genres: [
                for (var g = 0; g < 8; g++)
                  GenreCount(
                    genre: 'Action $g',
                    count: 500 - g * 20,
                    percentage: 15.0 - g,
                  ),
              ],
              genresByType: {
                for (final t in [
                  'game',
                  'movie',
                  'series',
                  'anime',
                  'manga',
                  'book',
                ])
                  t: [
                    for (var g = 0; g < 8; g++)
                      GenreCount(
                        genre: '$t-$g',
                        count: 100 - g * 5,
                        percentage: 16.0 - g,
                      ),
                  ],
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final catLabel in [
      'Игры',
      'Фильмы',
      'Сериалы',
      'Аниме',
      'Манга',
      'Книги',
      'Все',
    ]) {
      final category = find.widgetWithText(ChoiceChip, catLabel);
      await tester.tap(category);
      await tester.pump();
      expect(tester.widget<ChoiceChip>(category).selected, isTrue);
    }
    await tester.pumpAndSettle();
    genreBarSw.stop();

    // 3. HistoryView 5000-item mount & Chronicle <-> Activity switch benchmark
    adapter.resetCounts();
    final historyMountSw = Stopwatch()..start();
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          apiClientProvider.overrideWithValue(api),
          tProvider.overrideWithValue(translationsFor(Locale.ru)),
        ],
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: const Scaffold(
            body: SingleChildScrollView(child: HistoryView(refreshKey: 0)),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    historyMountSw.stop();

    final historySwitchSw = Stopwatch()..start();
    await tester.tap(find.text('Активность'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Хроника'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Активность'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Хроника'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    historySwitchSw.stop();
    final historyReqCounts = Map<String, int>.from(adapter.requestCounts);

    // 4. MediaDetailView card open (x3 in shared ProviderScope, as in real app) + sub-tab switches
    adapter.resetCounts();
    final sharedContainer = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(api),
        jobsClientProvider.overrideWith(_NoopJobs.new),
        tProvider.overrideWithValue(translationsFor(Locale.ru)),
      ],
    );
    addTearDown(sharedContainer.dispose);
    final cardOpenSw = Stopwatch()..start();
    for (var cardIdx = 0; cardIdx < 3; cardIdx++) {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: sharedContainer,
          child: MaterialApp(
            theme: buildTsundokuTheme(),
            home: Scaffold(
              body: MediaDetailView(
                key: ValueKey('card-open-$cardIdx'),
                mediaId: 'item-$cardIdx',
                initialItem: MediaItem.fromJson({
                  'id': 'item-$cardIdx',
                  'type': 'tvshow',
                  'isAnime': true,
                  'title': 'Bench Item $cardIdx',
                  'status': 1,
                  'createdAt': '2024-01-01T00:00:00Z',
                }),
                refreshKey: 0,
                onBack: () {},
                onUpdate: () {},
                onDelete: (_) async {},
                onEdit: (_) {},
                onOpenRelated: (_) {},
                onSearch: (_) {},
                onOpenLists: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pumpAndSettle();
    }
    cardOpenSw.stop();
    final cardReqCounts = Map<String, int>.from(adapter.requestCounts);

    // Sub-tab switch inside MediaDetailView (120 episodes + 40 related)
    final detailTabSw = Stopwatch()..start();
    for (final tab in ['Эпизод', 'Связан', 'Галере', 'Обзор']) {
      final f = find.textContaining(tab);
      if (f.evaluate().isNotEmpty) {
        await tester.tap(f.first);
        await tester.pumpAndSettle();
      }
    }
    detailTabSw.stop();

    // 5. SettingsView tab switching across tabs + roundtrip
    adapter.resetCounts();
    final settingsSw = Stopwatch()..start();
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          apiClientProvider.overrideWithValue(api),
          tProvider.overrideWithValue(translationsFor(Locale.ru)),
        ],
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: const Scaffold(body: SettingsView()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final tabText in [
      'Источники и поиск',
      'Поиск',
      'Библиотека и данные',
      'Копии и экспорт',
      'Источники и поиск',
      'Провайдеры',
    ]) {
      await tester.tap(find.text(tabText).first);
      await tester.pumpAndSettle();
    }
    settingsSw.stop();
    final settingsSourcesReqs = adapter.requestCounts['sources'] ?? 0;

    // 6. HomeView 5000-item mount + group switch
    final home5000Sw = Stopwatch()..start();
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          apiClientProvider.overrideWithValue(api),
          jobsClientProvider.overrideWith(_NoopJobs.new),
          tProvider.overrideWithValue(translationsFor(Locale.ru)),
        ],
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                HomeView(refreshKey: 0, onOpen: (_) {}, onMediaChanged: () {}),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    // Measure hover/state-toggle rebuild cost on HomeView with 5000 items
    final homeGroupSw = Stopwatch()..start();
    final filterBtn = find.text('По типу');
    if (filterBtn.evaluate().isNotEmpty) {
      await tester.tap(filterBtn.first);
      await tester.pump();
    }
    homeGroupSw.stop();
    home5000Sw.stop();

    debugPrint(
      '[UI-5000] NavHome=${initialHomeMs}ms ->Movies=${toMoviesMs}ms ->Stats=${toStatsMs}ms ->Hist=${toHistoryMs}ms ->Set=${toSettingsMs}ms BackMovies=${backToMoviesMs}ms BackStats=${backToStatsMs}ms BackHome=${backToHomeMs}ms reqs=$navReqCounts',
    );
    debugPrint(
      '[UI-5000] StatsMount=${statsMountSw.elapsedMilliseconds}ms Scope4x=${scopeSw.elapsedMilliseconds}ms Tab2x=${tabSwitchSw.elapsedMilliseconds}ms reqs=$statsReqCounts GenreBar7=${genreBarSw.elapsedMilliseconds}ms',
    );
    debugPrint(
      '[UI-5000] HistoryMount=${historyMountSw.elapsedMilliseconds}ms HistSwitch4x=${historySwitchSw.elapsedMilliseconds}ms reqs=$historyReqCounts',
    );
    debugPrint(
      '[UI-5000] CardOpen3x=${cardOpenSw.elapsedMilliseconds}ms cardReqs=$cardReqCounts DetailTab4=${detailTabSw.elapsedMilliseconds}ms',
    );
    debugPrint(
      '[UI-5000] SettingsSwitch6=${settingsSw.elapsedMilliseconds}ms sourcesReqs=$settingsSourcesReqs',
    );
    debugPrint('[UI-5000] Home5000Mount=${home5000Sw.elapsedMilliseconds}ms');

    // Enforce optimization invariants under 5000-item load:
    expect(statsReqCounts['stats:completed'], 1);
    expect(statsReqCounts['taste:completed'], 1);
    expect(statsReqCounts['stats:all'], 1);
    expect(statsReqCounts['taste:all'], 1);
    expect(historyReqCounts['history'], 1);
    expect(cardReqCounts['sources'] ?? 0, lessThanOrEqualTo(1));
    expect(settingsSourcesReqs, lessThanOrEqualTo(1));
  });
}
