import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/entities/media/model/genre_label.dart';
import 'package:tsundoku_flutter/features/settings/tabs/search_tab.dart';
import 'package:tsundoku_flutter/features/settings/tabs/sources_tab.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/jobs_client.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/button.dart';
import 'package:tsundoku_flutter/shared/ui/image_lightbox.dart';
import 'package:tsundoku_flutter/shared/ui/lightbox.dart';
import 'package:tsundoku_flutter/shared/ui/popover_menu.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';
import 'package:tsundoku_flutter/views/home_view.dart';
import 'package:tsundoku_flutter/views/history_view.dart';
import 'package:tsundoku_flutter/views/media_detail_view.dart';
import 'package:tsundoku_flutter/views/settings_view.dart';
import 'package:tsundoku_flutter/views/stats_view.dart';
import 'package:tsundoku_flutter/widgets/stats/taste-profile/taste_persona_card.dart';
import 'package:tsundoku_flutter/widgets/stats/top_genres_bar.dart';

class _NoopJobs extends JobsClientController {
  @override
  void connect() {}
}

class _CountingStubAdapter implements HttpClientAdapter {
  final Map<String, int> calls = <String, int>{};

  void _hit(String key) => calls[key] = (calls[key] ?? 0) + 1;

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
      _hit('stats:$scope');
      return ok(
        jsonEncode({
          'totalTitles': 100,
          'completedTitles': scope == 'all' ? 80 : 50,
          'completionRatePercent': 50.0,
          'totalHours': 120.0,
          'totalDays': 5.0,
          'averageScore': 8.2,
          'currentStreakDays': 3,
          'gameHours': 40.0,
          'movieHours': 20.0,
          'seriesHours': 30.0,
          'animeHours': 20.0,
          'bookHours': 10.0,
          'mangaHours': 0.0,
          'totalMoviesWatched': 10,
          'totalEpisodesWatched': 40,
          'totalPagesRead': 800,
          'totalChaptersRead': 100,
          'gamesCompleted': 5,
          'moviesCompleted': 10,
          'seriesCompleted': 4,
          'animeCompleted': 3,
          'booksCompleted': 2,
          'mangaCompleted': 1,
          'scoreDistribution': {'8': 20, '9': 15},
          'averageScoreByType': {'game': 8.0, 'movie': 8.2},
          'monthlyCompletions': [
            {'monthYear': '2026-01', 'count': 4},
          ],
          'topGenres': [
            {'genre': 'Action', 'count': 30, 'percentage': 40.0},
            {'genre': 'Anime', 'count': 99, 'percentage': 90.0},
          ],
          'topGenresByType': {
            'game': [
              {'genre': 'RPG', 'count': 12, 'percentage': 60.0},
            ],
          },
          'dailyActivity': {'2026-01-05': 2.0},
          'plannedTitles': 20,
          'unlockedBadgesCount': 2,
          'badges': <dynamic>[],
        }),
      );
    }

    if (path.contains('/stats/taste-profile')) {
      final scope = qp['scope']?.toString() ?? 'completed';
      _hit('taste:$scope');
      return ok(
        jsonEncode({
          'persona': {
            'icon': 'critic',
            'title': 'Строгий критик',
            'description': 'Точный отбор',
            'traits': ['Вкус'],
          },
          'sunkCost': {
            'lowScoreHours': 5.0,
            'percentageOfTotal': 2.0,
            'titlesCount': 1,
            'categoryBreakdown': {'game': 5.0},
          },
          'divergence': {'hiddenGem': null, 'disappointment': null},
          'genreParadox': [],
          'eraAffinity': [],
          'genreRadar': [],
          'dropAnalytics': null,
        }),
      );
    }

    if (path.contains('/api/settings/sources')) {
      _hit('sources');
      return ok(
        jsonEncode([
          {
            'id': 'anilist',
            'name': 'AniList',
            'description': 'AniList API',
            'mediaTypes': ['anime', 'manga'],
            'requiresApiKey': false,
            'optionalApiKey': false,
            'isConfigured': true,
            'hasKey': false,
            'isEnabled': true,
            'isScraper': false,
            'hasSession': false,
          },
        ]),
      );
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
    if (path.contains('/api/settings/')) {
      return ok('[]');
    }

    if (path.contains('/api/history')) {
      _hit('history');
      return ok(
        jsonEncode([
          for (var e = 0; e < 75; e++)
            {
              'id': 'ev-$e',
              'mediaId': 'm-$e',
              'title': 'Event Item $e',
              'type': 'Added',
              'createdAt': '2026-01-10T10:00:00Z',
            },
        ]),
      );
    }

    if (path.endsWith('/api/media/card-1') ||
        path.endsWith('/api/media/card-2')) {
      final id = path.endsWith('card-1') ? 'card-1' : 'card-2';
      _hit('detail:$id');
      return ok(
        jsonEncode({
          'id': id,
          'type': 'book',
          'title': 'Card $id',
          'status': 1,
          'currentPage': 40,
          'totalPages': 200,
          'createdAt': '2025-01-01T00:00:00Z',
          'updatedAt': '2025-01-01T00:00:00Z',
        }),
      );
    }

    if (path.contains('/api/media')) {
      _hit('media:${qp['type'] ?? 'all'}');
      final count = qp['type'] != null ? 5 : 150;
      final list = [
        for (var i = 0; i < count; i++)
          {
            'id': 'h-$i',
            'type': 'movie',
            'title': 'Chronicle Item $i',
            'status': 2,
            'score': 8,
            'finishedAt': '${2020 + (i % 5)}-0${(i % 9) + 1}-15T12:00:00Z',
            'createdAt': '2020-01-01T00:00:00Z',
            'updatedAt': '2025-01-01T00:00:00Z',
          },
      ];
      if (path.endsWith('/cycle-chronicle')) {
        return ok(
          jsonEncode({
            'version': 1,
            'hasMore': false,
            'rows': [
              for (final item in list)
                {...item, 'cycleId': item['id'], 'isCurrent': true},
            ],
          }),
        );
      }
      return ok(jsonEncode(list), {
        'x-total-count': ['$count'],
      });
    }

    return ok('{}');
  }

  @override
  void close({bool force = false}) {}
}

TsundokuApi _apiFor(_CountingStubAdapter adapter) {
  final dio = Dio()
    ..options.baseUrl = 'http://127.0.0.1:5150'
    ..httpClientAdapter = adapter;
  return TsundokuApi(dio);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('ImageLightbox opens via AnimatedSwitcher and closes on Escape', (
    tester,
  ) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: const Scaffold(body: ImageLightbox()),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('lightbox-closed')), findsOneWidget);

    container
        .read(lightboxProvider.notifier)
        .openLightbox('https://example.com/poster.jpg', 'Poster Caption');
    await tester.pumpAndSettle();

    expect(find.text('Poster Caption'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Poster Caption'), findsNothing);
    expect(find.byKey(const ValueKey('lightbox-closed')), findsOneWidget);
  });

  testWidgets('TsundokuPopoverMenu closes on Escape', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTsundokuTheme(),
        home: Scaffold(
          body: TsundokuPopoverMenu<String>(
            id: 'test-pop',
            label: 'Test Menu',
            selected: 'a',
            options: const [
              PopoverOption(value: 'a', label: 'Alpha Option'),
              PopoverOption(value: 'b', label: 'Beta Option'),
            ],
            onSelect: (_) {},
            trigger: (_, _) => const Text('Open Menu'),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Open Menu'));
    await tester.pumpAndSettle();
    expect(find.text('Beta Option'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Beta Option'), findsNothing);
  });

  testWidgets(
    'TsundokuButton loading swap, disabled semantics, and holdProgress, plus TsundokuTextField hover & placeholder',
    (tester) async {
      final ctrl = TextEditingController();
      addTearDown(ctrl.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTsundokuTheme(),
          home: Scaffold(
            body: Column(
              children: [
                TsundokuButton(
                  loading: true,
                  disabled: true,
                  holdProgress: 0.4,
                  onPressed: () {},
                  child: const Text('Save'),
                ),
                TsundokuTextField(
                  controller: ctrl,
                  placeholder: 'Search titles...',
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byType(AnimatedFractionallySizedBox), findsOneWidget);
      final action = find.descendant(
        of: find.byType(TsundokuButton),
        matching: find.byType(InkWell),
      );
      expect(tester.widget<InkWell>(action).onTap, isNull);
      expect(tester.widget<InkWell>(action).canRequestFocus, isFalse);

      expect(find.text('Search titles...'), findsOneWidget);
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(
        location: tester.getCenter(find.byType(TsundokuTextField)),
      );
      await tester.pump();
      await tester.enterText(find.byType(EditableText), 'Dune');
      await tester.pump(const Duration(milliseconds: 200));
      expect(ctrl.text, 'Dune');
    },
  );

  testWidgets(
    'StatsView caches scope responses on completed<->all toggle and lazy-mounts TastePersonaCard',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final adapter = _CountingStubAdapter();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiClientProvider.overrideWithValue(_apiFor(adapter)),
            tProvider.overrideWithValue(translationsFor(Locale.ru)),
          ],
          child: MaterialApp(
            theme: buildTsundokuTheme(),
            home: const Scaffold(
              body: SingleChildScrollView(child: StatsView()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // TastePersonaCard is NOT built before the Taste tab is ever visited.
      expect(find.byType(TastePersonaCard, skipOffstage: false), findsNothing);
      expect(adapter.calls['stats:completed'], 1);
      expect(adapter.calls['taste:completed'], 1);

      // Toggle to 'all' and back to 'completed' -> 'all' -> 'completed'.
      await tester.tap(find.text('Все с прогрессом'));
      await tester.pumpAndSettle();
      expect(find.text('✓ Все с прогрессом'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Все с прогрессом')),
        isSemantics(isSelected: true, isButton: true, hasTapAction: true),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Только завершённые')),
        isSemantics(isSelected: false, hasSelectedState: true),
      );
      await tester.tap(find.text('Только завершённые'));
      await tester.pumpAndSettle();
      expect(find.text('✓ Только завершённые'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Только завершённые')),
        isSemantics(isSelected: true),
      );
      await tester.tap(find.text('Все с прогрессом'));
      await tester.pumpAndSettle();

      expect(adapter.calls['stats:completed'], 1);
      expect(adapter.calls['taste:completed'], 1);
      expect(adapter.calls['stats:all'], 1);
      expect(adapter.calls['taste:all'], 1);

      // Visiting Taste tab lazily mounts TastePersonaCard and keeps it alive on switch back.
      await tester.tap(find.text('Профиль вкуса'));
      await tester.pumpAndSettle();
      expect(find.byType(TastePersonaCard), findsOneWidget);

      await tester.tap(find.text('Сводка'));
      await tester.pumpAndSettle();
      expect(
        find.byType(TastePersonaCard, skipOffstage: false),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'TopGenresBar filters media types once and switches categories cleanly',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [tProvider.overrideWithValue(translationsFor(Locale.ru))],
          child: MaterialApp(
            theme: buildTsundokuTheme(),
            home: Scaffold(
              body: TopGenresBar(
                genres: const [
                  GenreCount(genre: 'Action', count: 30, percentage: 50),
                  GenreCount(genre: 'Anime', count: 99, percentage: 99),
                ],
                genresByType: const {
                  'game': [GenreCount(genre: 'RPG', count: 15, percentage: 75)],
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final expectedAction = genreLabel(
        'Action',
        translationsFor(Locale.ru),
        Locale.ru,
      );
      expect(find.text(expectedAction), findsOneWidget);
      expect(
        find.text('99%'),
        findsNothing,
      ); // 'Anime' stripped by media-type filter

      await tester.tap(find.text('Игры').first);
      await tester.pumpAndSettle();
      final expectedRpg = genreLabel(
        'RPG',
        translationsFor(Locale.ru),
        Locale.ru,
      );
      expect(find.text(expectedRpg), findsOneWidget);
    },
  );

  testWidgets(
    'SettingsView keeps visited tab state alive across tab switches',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final adapter = _CountingStubAdapter();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiClientProvider.overrideWithValue(_apiFor(adapter)),
            tProvider.overrideWithValue(translationsFor(Locale.ru)),
          ],
          child: MaterialApp(
            theme: buildTsundokuTheme(),
            home: const Scaffold(
              body: SettingsView(initialTab: SettingsTab.sources),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final initialSourcesState = tester.state(find.byType(SourcesTab));
      final initialSourcesCalls = adapter.calls['sources'] ?? 0;

      await tester.tap(find.text('Поиск'));
      await tester.pumpAndSettle();
      expect(find.byType(SearchTab), findsOneWidget);
      expect(find.byType(SourcesTab, skipOffstage: false), findsOneWidget);

      await tester.tap(find.text('Провайдеры'));
      await tester.pumpAndSettle();
      expect(find.byType(SourcesTab), findsOneWidget);
      // Re-visiting SourcesTab keeps mounted instance without duplicate fetch burst.
      expect(tester.state(find.byType(SourcesTab)), same(initialSourcesState));
      expect(adapter.calls['sources'] ?? 0, initialSourcesCalls);
    },
  );

  testWidgets(
    'HistoryView lazily collapses older years & caps initial activity rows above thresholds without duplicate fetches',
    (tester) async {
      final adapter = _CountingStubAdapter();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiClientProvider.overrideWithValue(_apiFor(adapter)),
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
      await tester.pumpAndSettle();

      // Only the latest year starts expanded when total items > 120; year chips auto-expand on tap.
      expect(find.text('2020'), findsWidgets);

      await tester.tap(find.text('Активность'));
      await tester.pumpAndSettle();
      expect(adapter.calls['history'], 1);
      expect(
        find.text('+25'),
        findsOneWidget,
      ); // 75 events capped at 50 initially

      await tester.ensureVisible(find.text('+25'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('+25'));
      await tester.pumpAndSettle();
      expect(find.text('+25'), findsNothing);

      await tester.ensureVisible(find.text('Хроника'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Хроника'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Активность'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Активность'));
      await tester.pumpAndSettle();
      expect(
        adapter.calls['history'],
        1,
      ); // no duplicate fetch on tab roundtrip
    },
  );

  testWidgets(
    'MediaDetailView shares cached sources across card opens and renders initialItem without spinner',
    (tester) async {
      final adapter = _CountingStubAdapter();
      final container = ProviderContainer(
        overrides: [
          apiClientProvider.overrideWithValue(_apiFor(adapter)),
          jobsClientProvider.overrideWith(_NoopJobs.new),
          tProvider.overrideWithValue(translationsFor(Locale.ru)),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildTsundokuTheme(),
            home: Scaffold(
              body: MediaDetailView(
                key: const ValueKey('detail-1'),
                mediaId: 'card-1',
                initialItem: MediaItem.fromJson({
                  'id': 'card-1',
                  'type': 'book',
                  'title': 'Instant Book Title',
                  'status': 1,
                  'createdAt': '2025-01-01T00:00:00Z',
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
      // Synchronous frame 1 renders initialItem immediately without waiting for network.
      expect(find.text('Instant Book Title'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(adapter.calls['sources'], 1);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildTsundokuTheme(),
            home: Scaffold(
              body: MediaDetailView(
                key: const ValueKey('detail-2'),
                mediaId: 'card-2',
                initialItem: MediaItem.fromJson({
                  'id': 'card-2',
                  'type': 'book',
                  'title': 'Second Book Title',
                  'status': 1,
                  'createdAt': '2025-01-01T00:00:00Z',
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
      expect(find.text('Second Book Title'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(adapter.calls['sources'], 1); // cached across card opens!
    },
  );

  testWidgets('An inactive library defers loading', (tester) async {
    final adapter = _CountingStubAdapter();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWithValue(_apiFor(adapter)),
          jobsClientProvider.overrideWith(_NoopJobs.new),
          tProvider.overrideWithValue(translationsFor(Locale.ru)),
        ],
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                HomeView(
                  selectedCategory: 'movie',
                  active: false,
                  refreshKey: 0,
                  onOpen: (_) {},
                  onMediaChanged: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Chronicle Item'), findsNothing);
    expect(adapter.calls['media:all'], isNull);
  });
}
