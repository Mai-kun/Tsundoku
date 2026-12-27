import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/types/index.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_types.dart';
import 'package:tsundoku_flutter/widgets/media-detail/panels/related_panel.dart';
import 'package:tsundoku_flutter/widgets/media-detail/tabs/related_tab.dart';
import 'package:tsundoku_flutter/widgets/media-detail/tabs/recommendations_tab.dart';

/// Тесты `RecommendationsTab.svelte` + `RelatedTab.svelte`.
class HttpClientAdapterStub implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode([]),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('recommendations: пусто → «Рекомендации отсутствуют»', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: const MaterialApp(
          home: Material(child: RecommendationsTab(items: [])),
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('Рекомендации отсутствуют'), findsOneWidget);
  });

  testWidgets('recommendations: карточки с рейтингом и источником', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Material(
            child: SingleChildScrollView(
              child: RecommendationsTab(
                items: [
                  const RecommendationItem(
                    id: 'r1',
                    title: 'Frieren',
                    coverUrl: null,
                    rating: 8.65,
                    source: 'anilist',
                  ),
                  const RecommendationItem(
                    id: 'r2',
                    title: 'Mushoku Tensei',
                    coverUrl: null,
                    rating: null,
                    source: 'kitsu',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Frieren'), findsOneWidget);
    expect(find.text('Mushoku Tensei'), findsOneWidget);
    expect(find.text('★ 8.7'), findsOneWidget); // toFixed(1)
    expect(find.text('anilist'), findsOneWidget);
    // Без рейтинга звезда не рендерится.
    expect(find.text('★ 8.7'), findsOneWidget);
    expect(find.textContaining('★ 0'), findsNothing);
  });

  testWidgets('related: обёртка передаёт пропсы в RelatedPanel', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // Stub-API: авто-загрузка панели дергает getSources (таймеры dio).
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    dio.httpClientAdapter = HttpClientAdapterStub();
    final container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
    );
    addTearDown(container.dispose);
    const related = RelatedEntry(
      id: '103',
      title: 'Prequel Story',
      type: 'anime',
    );
    var mode = RelatedViewMode.grouped;
    final opened = <String>[];
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Material(
            child: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, update) => RelatedTab(
                  media: MediaItem.fromJson({
                    'id': 'm1',
                    'type': 'manga',
                    'title': 'Frieren',
                    'status': 1,
                    'createdAt': '2024-01-01T00:00:00Z',
                  }),
                  related: const [related],
                  groups: const [
                    RelationGroup(id: 'g', title: 'Prequels', items: [related]),
                  ],
                  timeline: const [
                    TimelineEntry(
                      id: '103',
                      title: 'Timeline story',
                      coverUrl: null,
                      year: 2020,
                      formatDisplay: 'TV',
                      relationType: 'Prequel',
                      isCurrent: false,
                      rawItem: related,
                    ),
                  ],
                  viewMode: mode,
                  onRetry: () {},
                  onSelectViewMode: (next) => update(() => mode = next),
                  onOpen: (item) => opened.add(item.id),
                  onLoadFrom: (_, {force = false}) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    // 0ms-таймер dio/секций — флаш перед teardown.
    await tester.pump(const Duration(milliseconds: 10));

    await tester.pumpAndSettle();
    expect(find.text('Prequels'), findsOneWidget);
    await tester.tap(find.text('Prequel Story'));
    await tester.tap(find.byTooltip('Хронология'));
    await tester.pumpAndSettle();
    expect(mode, RelatedViewMode.timeline);
    expect(find.text('Prequels'), findsNothing);
    await tester.tap(find.text('Timeline story'));
    await tester.tap(find.byTooltip('Сетка'));
    await tester.pumpAndSettle();
    expect(mode, RelatedViewMode.grid);
    expect(find.text('Timeline story'), findsNothing);
    await tester.tap(find.text('Prequel Story'));
    await tester.tap(find.byTooltip('По группам'));
    await tester.pumpAndSettle();
    expect(find.text('Prequels'), findsOneWidget);
    expect(opened, ['103', '103', '103']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('RelatedPanel: компактная 5-колоночная сетка на 1920×1080', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    dio.httpClientAdapter = HttpClientAdapterStub();
    final container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
    );
    addTearDown(container.dispose);

    final entries = [
      for (var i = 1; i <= 6; i++)
        RelatedEntry(
          id: 'rel-$i',
          title: 'Related Title $i',
          type: 'anime',
          year: 2020 + i,
        ),
    ];

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Material(
            child: Center(
              // Симулируем ширину правой колонки детальной карточки (~1000px).
              child: SizedBox(
                width: 1000,
                child: SingleChildScrollView(
                  child: RelatedPanel(
                    media: MediaItem.fromJson({
                      'id': 'm1',
                      'type': 'manga',
                      'title': 'Frieren',
                      'status': 1,
                      'createdAt': '2024-01-01T00:00:00Z',
                    }),
                    related: entries,
                    viewMode: RelatedViewMode.grid,
                    onRetry: () {},
                    onSelectViewMode: (_) {},
                    onOpen: (_) {},
                    onLoadFrom: (_, {force = false}) {},
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));

    final rects = [
      for (var i = 1; i <= 6; i++)
        tester.getRect(find.text('Related Title $i')),
    ];
    // Первые 5 карточек лежат на одной строке (5 колонок).
    for (var i = 1; i < 5; i++) {
      expect((rects[i].top - rects[0].top).abs(), lessThanOrEqualTo(2.0));
    }
    // 6-я карточка переносится на вторую строку.
    expect(rects[5].top, greaterThan(rects[0].bottom));
    // Ширина каждой карточки компактна (~190px, а не 380px).
    final firstAspect = tester
        .widgetList<AspectRatio>(find.byType(AspectRatio))
        .first;
    final cardSize = tester.getSize(find.byWidget(firstAspect));
    expect(cardSize.width, inInclusiveRange(170.0, 200.0));
    expect(cardSize.height / cardSize.width, closeTo(1.5, 0.05));
  });
}
