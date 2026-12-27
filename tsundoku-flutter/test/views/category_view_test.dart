import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/jobs_client.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';
import 'package:tsundoku_flutter/features/filter-and-sort/filter_bar.dart';
import 'package:tsundoku_flutter/views/category_model.dart';
import 'package:tsundoku_flutter/views/home_view.dart';
import 'package:tsundoku_flutter/widgets/media-grid/media_grid.dart';

class StubAdapter implements HttpClientAdapter {
  final ResponseBody Function(RequestOptions options) handler;
  final List<RequestOptions> seen = <RequestOptions>[];
  StubAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    seen.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonBody(Object? json, [int status = 200]) =>
    ResponseBody.fromString(
      jsonEncode(json),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );

void main() {
  late ProviderContainer container;
  late StubAdapter adapter;
  late List<MediaItem> library;

  List<MediaItem> gameItems() => List.generate(
    18,
    (i) => MediaItem.fromJson({
      'id': 'game-$i',
      'title': 'Game $i',
      'type': 'game',
      'status': 0,
      'createdAt': '2026-01-01T00:00:00Z',
    }),
  );

  List<MediaItem> mangaItems() => List.generate(
    18,
    (i) => MediaItem.fromJson({
      'id': 'manga-$i',
      'title': 'Manga $i',
      'type': 'manga',
      'status': 0,
      'createdAt': '2026-01-01T00:00:00Z',
    }),
  );

  Future<void> renderView(WidgetTester tester, String? category) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                HomeView(
                  selectedCategory: category,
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
  }

  Future<void> pumpView(WidgetTester tester, String? category) async {
    await renderView(tester, category);
    await tester.pumpAndSettle(const Duration(milliseconds: 600));
  }

  setUp(() {
    library = [...gameItems(), ...mangaItems()];
    SharedPreferences.setMockInitialValues(<String, Object>{});
    adapter = StubAdapter((options) {
      if (options.path.contains('/api/media')) {
        final items = library.map((m) => m.toJson()).toList();
        // getMediaWithCount читает голый массив + x-total-count header.
        return ResponseBody.fromString(
          jsonEncode(items),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
            'x-total-count': ['${items.length}'],
          },
        );
      }
      // navigation-categories: пустой конфиг.
      return jsonBody([]);
    });
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    dio.httpClientAdapter = adapter;
    final api = TsundokuApi(dio);
    container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(api)],
    );
    addTearDown(container.dispose);
  });

  testWidgets('рендерит элементы новой категории после переключения', (
    tester,
  ) async {
    await pumpView(tester, null);
    final homeGrid = tester.widget<MediaGrid>(find.byType(MediaGrid));
    expect(
      homeGrid.sections!.single.items,
      hasLength(6 * columnsForWidth(1440)),
    );
    await pumpView(tester, 'game');
    expect(find.text('Game 0'), findsOneWidget);
    // Нативная слайвер-виртуализация: хвост прокручивается в окно.
    await tester.scrollUntilVisible(
      find.text('Game 17'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Game 17'), findsOneWidget);
    expect(find.text('Manga 0'), findsNothing);

    tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .jumpTo(0);
    await pumpView(tester, 'manga');
    expect(find.text('Manga 0'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Manga 17'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Manga 17'), findsOneWidget);
    expect(find.text('Game 0'), findsNothing);
    // Флаш dio/sequence-таймеров (invariant pending timers).
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets(
    'category changes preserve the toolbar and animate surviving cards',
    (tester) async {
      library = [gameItems().first, mangaItems().first];
      await pumpView(tester, null);
      final toolbar = tester.element(find.byType(FilterBar));
      final search = tester.element(find.byType(EditableText));
      final manga = tester.element(find.text('Manga 0'));
      final start = tester.getCenter(find.text('Manga 0'));
      final calls = adapter.seen
          .where((request) => request.path == '/api/media')
          .length;
      await renderView(tester, 'manga');
      expect(tester.element(find.byType(FilterBar)), same(toolbar));
      expect(tester.element(find.byType(EditableText)), same(search));
      expect(tester.element(find.text('Manga 0')), same(manga));
      expect(find.text('Game 0'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 90));
      final midpoint = tester.getCenter(find.text('Manga 0'));
      await tester.pumpAndSettle();
      final end = tester.getCenter(find.text('Manga 0'));
      expect(midpoint.dx, inExclusiveRange(end.dx, start.dx));
      expect(find.text('Game 0'), findsNothing);
      expect(
        adapter.seen.where((request) => request.path == '/api/media'),
        hasLength(calls),
      );
    },
  );

  testWidgets(
    'CategoryView обновляет карточку в середине списка при завершении задачи в jobsClient',
    (tester) async {
      var enriched = false;
      adapter = StubAdapter((options) {
        if (options.path.contains('/api/media')) {
          final items = [
            {
              'id': 'a1',
              'title': 'Alpha',
              'type': 'tvshow',
              'isAnime': true,
              'status': 1,
              'createdAt': '2026-01-01T00:00:00Z',
              'updatedAt': '2026-01-01T00:00:00Z',
            },
            {
              'id': 'a2',
              'title': 'Middle Syncing',
              'type': 'tvshow',
              'isAnime': true,
              'status': 1,
              'syncStatus': enriched ? 0 : 1,
              'createdAt': '2026-01-01T00:00:00Z',
              'updatedAt': enriched
                  ? '2026-01-01T00:05:00Z'
                  : '2026-01-01T00:00:00Z',
            },
            {
              'id': 'a3',
              'title': 'Omega',
              'type': 'tvshow',
              'isAnime': true,
              'status': 1,
              'createdAt': '2026-01-01T00:00:00Z',
              'updatedAt': '2026-01-01T00:00:00Z',
            },
          ];
          return ResponseBody.fromString(
            jsonEncode(items),
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
              'x-total-count': ['3'],
            },
          );
        }
        return jsonBody([]);
      });
      final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
      dio.httpClientAdapter = adapter;
      final api = TsundokuApi(dio);
      container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(api)],
      );
      addTearDown(container.dispose);

      final jobs = container.read(jobsClientProvider.notifier);
      jobs.attachApi(api);
      jobs.applyJson(
        jsonEncode({
          'jobId': 'job-cat-1',
          'mediaId': 'a2',
          'title': 'Middle Syncing',
          'progressPercent': 40,
          'currentStep': 'Обогащение',
          'status': 'Running',
          'startedAt': '2026-01-01T00:00:00Z',
        }),
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: CustomScrollView(
                slivers: [
                  HomeView(
                    key: const ValueKey('anime'),
                    selectedCategory: 'anime',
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
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Middle Syncing'), findsOneWidget);
      final badge = find.byTooltip('Синхронизация');
      expect(badge, findsOneWidget);
      final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await pointer.addPointer(location: Offset.zero);
      await pointer.moveTo(tester.getCenter(badge));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Синхронизация'), findsOneWidget);
      await pointer.removePointer();
      await tester.pump();

      enriched = true;
      jobs.applyJson(
        jsonEncode({
          'jobId': 'job-cat-1',
          'mediaId': 'a2',
          'title': 'Middle Syncing',
          'progressPercent': 100,
          'currentStep': 'Готово',
          'status': 'Completed',
          'startedAt': '2026-01-01T00:00:00Z',
        }),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle(const Duration(seconds: 5));

      expect(find.text('Middle Syncing'), findsOneWidget);
      expect(badge, findsNothing);
      expect(find.text('Синхронизация'), findsNothing);
    },
  );

  testWidgets(
    'CategoryView сортирует по completedAt и сохраняет приоритеты при смене раздела',
    (tester) async {
      adapter = StubAdapter((options) {
        if (options.path.contains('/api/media')) {
          final items = [
            {
              'id': 'b1',
              'title': 'Book No Date',
              'type': 'book',
              'status': 2,
              'createdAt': '2026-01-01T00:00:00Z',
            },
            {
              'id': 'b2',
              'title': 'Book Finished',
              'type': 'book',
              'status': 2,
              'finishedAt': '2025-11-01T00:00:00Z',
              'createdAt': '2026-01-01T00:00:00Z',
            },
            {
              'id': 'm1',
              'title': 'Zeta HentaiLib',
              'type': 'manga',
              'status': 2,
              'createdAt': '2026-01-01T00:00:00Z',
            },
            {
              'id': 'm2',
              'title': 'Alpha AniList',
              'type': 'manga',
              'status': 2,
              'finishedAt': '2025-10-01T00:00:00Z',
              'createdAt': '2024-01-01T00:00:00Z',
            },
          ];
          return ResponseBody.fromString(
            jsonEncode(items),
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
              'x-total-count': ['${items.length}'],
            },
          );
        }
        return jsonBody([]);
      });
      final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
      dio.httpClientAdapter = adapter;
      final api = TsundokuApi(dio);
      container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(api)],
      );
      addTearDown(container.dispose);

      await pumpView(tester, 'manga');
      expect(find.text('Дата завершения · +1'), findsOneWidget);

      // Alpha AniList (has finishedAt) appears before Zeta HentaiLib (null finishedAt)
      final alphaPos = tester.getTopLeft(find.text('Alpha AniList'));
      final zetaPos = tester.getTopLeft(find.text('Zeta HentaiLib'));
      expect(
        alphaPos.dy < zetaPos.dy ||
            (alphaPos.dy == zetaPos.dy && alphaPos.dx < zetaPos.dx),
        isTrue,
        reason:
            'Alpha AniList ($alphaPos) should appear before Zeta HentaiLib ($zetaPos)',
      );

      // Change sort direction via popover and switch category -> configuration persists
      await tester.tapAt(tester.getCenter(find.text('Дата завершения · +1')));
      await tester.pumpAndSettle();
      expect(
        find.byIcon(LucideIcons.gripVertical),
        findsNWidgets(defaultSortPriorities.length),
      );
      await tester.tap(find.text('По убыванию').first);
      await tester.pumpAndSettle();

      await pumpView(tester, 'book');
      expect(find.text('Дата завершения · +1'), findsOneWidget);
      expect(find.text('По возрастанию'), findsNWidgets(2));
    },
  );

  testWidgets('status drag changes section order in Home and category views', (
    tester,
  ) async {
    library = [
      mangaItems().first,
      mangaItems().last.copyWithFields(status: MediaStatus.completed),
    ];
    await pumpView(tester, null);
    final trigger = find.text('Дата завершения · +1');
    await tester.tapAt(tester.getCenter(trigger));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Порядок статусов'));
    await tester.pumpAndSettle();
    final handles = find.byIcon(LucideIcons.gripVertical);
    expect(handles, findsNWidgets(5));
    final start = tester.getCenter(handles.at(2));
    final end = tester.getCenter(handles.first) + const Offset(0, 10);
    final drag = await tester.startGesture(start);
    await drag.moveBy(const Offset(0, -24));
    await tester.pump(const Duration(milliseconds: 100));
    await drag.moveTo(end);
    await tester.pump(const Duration(milliseconds: 250));
    await drag.up();
    await tester.pumpAndSettle();
    expect(
      container.read(uiSettingsProvider).statusGroupOrder.first,
      MediaStatus.completed,
    );
    await tester.tapAt(tester.getCenter(trigger));
    await tester.pumpAndSettle();
    for (final category in [null, 'manga']) {
      await pumpView(tester, category);
      expect(
        tester.getTopLeft(find.text('Завершено')).dy,
        lessThan(tester.getTopLeft(find.text('В планах')).dy),
      );
    }
  });
}
