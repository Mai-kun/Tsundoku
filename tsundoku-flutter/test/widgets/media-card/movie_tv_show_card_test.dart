import 'package:flutter/gestures.dart' show PointerDeviceKind;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/entities/media/ui/media_status_badge.dart';
import 'package:tsundoku_flutter/features/update-progress/series_progress_controller.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/confirm_dialog.dart';
import 'package:tsundoku_flutter/shared/ui/toast.dart';
import 'package:tsundoku_flutter/shared/utils/progress_debounce.dart';
import 'package:tsundoku_flutter/widgets/media-card/card_types.dart';
import 'package:tsundoku_flutter/widgets/media-card/card_progress_controls.dart';
import 'package:tsundoku_flutter/widgets/media-card/movie_card.dart';
import 'package:tsundoku_flutter/widgets/media-card/tv_show_card.dart';

import '../../support/series_progress_server.dart';

/// Widget-тесты `MovieCard.svelte` (0/1 toggle) и `TvShowCard.svelte`
/// (оптимистичный счётчик серий / hover-бейдж без onEpisodeStep).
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

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    adapter = StubAdapter((options) => jsonBody(<String, Object?>{}));
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    dio.httpClientAdapter = adapter;
    final api = TsundokuApi(dio);
    container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(api)],
    );
    addTearDown(container.dispose);
  });

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    bool hover = false,
    Finder? hoverTarget,
  }) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Center(child: SizedBox(width: 300, height: 450, child: child)),
        ),
      ),
    );
    await tester.pump();
    if (hover) {
      final target = hoverTarget ?? find.byType(child.runtimeType);
      final center = tester.getCenter(target.first);
      final gesture = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        pointer: 7,
      );
      await gesture.addPointer(location: center);
      addTearDown(gesture.removePointer);
      await gesture.moveTo(center);
      await tester.pumpAndSettle();
    }
  }

  MediaItem mediaItem(String type, Map<String, Object?> extra) =>
      MediaItem.fromJson({
        'id': 'm1',
        'type': type,
        'title': 'Тестовый тайтл',
        'status': 1,
        'createdAt': '2024-01-01T00:00:00Z',
        ...extra,
      });

  group('MovieCard', () {
    testWidgets('подзаголовок: режиссёр → types.movie', (tester) async {
      await pump(
        tester,
        MovieCard(
          props: MediaCardProps(
            item: mediaItem('movie', {'director': 'Villeneuve'}),
          ),
        ),
      );
      expect(find.text('Villeneuve'), findsOneWidget);
      await pump(
        tester,
        MovieCard(props: MediaCardProps(item: mediaItem('movie', {}))),
      );
      expect(find.text('Фильм'), findsOneWidget);
    });

    testWidgets('0/1 ↔ 1/1: toggle через createCardStatus (onStatusChange)', (
      tester,
    ) async {
      final statuses = <MediaStatus>[];
      MediaItem item = mediaItem('movie', {'status': 0}); // planned → 0 / 1
      await pump(
        tester,
        StatefulBuilder(
          builder: (context, setState) {
            return MovieCard(
              props: MediaCardProps(
                item: item,
                showProgress: true,
                onStatusChange: (updated, next) {
                  setState(() => item = updated.copyWithFields(status: next));
                  statuses.add(next);
                },
              ),
            );
          },
        ),
      );

      // Hover активирует hover-слой (IgnorePointer без него).
      final center = tester.getCenter(find.byType(MovieCard).first);
      final gesture = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        pointer: 7,
      );
      await gesture.addPointer(location: center);
      addTearDown(gesture.removePointer);
      await gesture.moveTo(center);
      await tester.pumpAndSettle();

      // Плюс: 0/1 → 1/1 = changeStatus(completed).
      await tester.tap(find.byIcon(LucideIcons.plus));
      await tester.pumpAndSettle();
      expect(statuses, [MediaStatus.completed]);

      // При watched минус активен (decrementDisabled={!watched}):
      // 1/1 → 0/1 = changeStatus(planned).
      await tester.tap(find.byIcon(LucideIcons.minus));
      await tester.pumpAndSettle();
      expect(statuses, [MediaStatus.completed, MediaStatus.planned]);
    });

    testWidgets('«1 / 1» при completed', (tester) async {
      await pump(
        tester,
        MovieCard(
          props: MediaCardProps(item: mediaItem('movie', {'status': 2})),
        ),
      );
      expect(find.text('1 / 1'), findsOneWidget);
    });
  });

  group('TvShowCard', () {
    testWidgets('series card coalesces a same-season burst before promotion', (
      tester,
    ) async {
      final server = SeriesProgressServer(seasonLengths: [2, 1]);
      final providers = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(server.api)],
      );
      addTearDown(providers.dispose);
      final controller = providers.read(seriesProgressControllerProvider);
      final item = server.detail;
      controller.stepSeriesEpisodes(item, 1);
      controller.stepSeriesEpisodes(item, 1);
      await flushPendingProgressWrites();

      expect(server.writes, [
        ('s1', 2),
        ('status', MediaStatus.inProgress.value),
      ]);
      expect(server.episodes, [2, 0]);
      expect(server.seasonStatuses.first, MediaStatus.planned);
      expect(server.status, MediaStatus.inProgress);
    });

    testWidgets(
      'series card rebases coalesced progress after Completed reset',
      (tester) async {
        final server = SeriesProgressServer(
          status: MediaStatus.completed,
          seasonLengths: [2, 1],
        );
        server.episodes[1] = 1;
        final providers = ProviderContainer(
          overrides: [apiClientProvider.overrideWithValue(server.api)],
        );
        addTearDown(providers.dispose);
        final controller = providers.read(seriesProgressControllerProvider);
        final staleCard = server.detail.copyWithFields(totalEpisodesWatched: 0);
        controller.stepSeriesEpisodes(staleCard, 1);
        controller.stepSeriesEpisodes(staleCard, 1);
        await flushPendingProgressWrites();

        expect(server.writes, [
          ('status', MediaStatus.inProgress.value),
          ('s1', 2),
        ]);
        expect(server.episodes, [2, 0]);
        expect(server.status, MediaStatus.inProgress);
      },
    );

    testWidgets('series card queued writes stop on container disposal', (
      tester,
    ) async {
      final server = SeriesProgressServer();
      final providers = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(server.api)],
      );
      final controller = providers.read(seriesProgressControllerProvider);
      final firstWrite = server.gates[('s1', 1)] = Completer<bool>();
      final item = server.detail;
      controller.stepSeriesEpisodes(item, 1);
      final flush = flushPendingProgressWrites();
      await tester.pump();
      controller.stepSeriesEpisodes(item, 1);
      final toast = providers.read(toastStoreProvider).single;

      providers.dispose();
      toast.undo!();
      firstWrite.complete(true);
      await flush;

      expect(server.writes, [('s1', 1)]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Keep Status after card commit updates the parent and reload', (
      tester,
    ) async {
      final server = SeriesProgressServer(status: MediaStatus.onHold);
      final providers = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(server.api)],
      );
      addTearDown(providers.dispose);
      final controller = providers.read(seriesProgressControllerProvider);
      final statuses = <MediaStatus>[];

      expect(
        controller.stepSeriesEpisodes(
          server.detail,
          1,
          onStatusChange: (_, status) => statuses.add(status),
        ),
        1,
      );
      final flush = flushPendingProgressWrites();
      await tester.pump();
      await flush;
      final toast = providers.read(toastStoreProvider).single;
      toast.actions.single.onClick();
      toast.undo!();
      await tester.pump();

      expect(server.episodes, [1, 0]);
      expect(server.status, MediaStatus.onHold);
      expect(statuses, [MediaStatus.inProgress, MediaStatus.onHold]);
    });

    testWidgets('card Keep Status serializes a later cross-season step', (
      tester,
    ) async {
      final server = SeriesProgressServer(status: MediaStatus.onHold);
      final providers = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(server.api)],
      );
      addTearDown(providers.dispose);
      final controller = providers.read(seriesProgressControllerProvider);
      final firstWrite = server.gates[('s1', 1)] = Completer<bool>();
      final item = server.detail;

      expect(controller.stepSeriesEpisodes(item, 1), 1);
      final firstFlush = flushPendingProgressWrites();
      await tester.pump();
      providers.read(toastStoreProvider).single.actions.single.onClick();
      expect(
        controller.stepSeriesEpisodes(
          item.copyWithFields(totalEpisodesWatched: 1),
          1,
        ),
        2,
      );
      final secondFlush = flushPendingProgressWrites();
      await tester.pump();
      expect(server.writes, [('s1', 1)]);
      firstWrite.complete(true);
      await tester.pumpAndSettle();
      await firstFlush;
      await secondFlush;

      expect(server.episodes, [1, 1]);
      expect(server.status, MediaStatus.onHold);
      expect(
        server.writes.indexOf(('status', MediaStatus.onHold.value)),
        lessThan(server.writes.indexOf(('s2', 1))),
      );
    });

    test('a rapid episode burst crosses seasons and promotes once', () async {
      final item = mediaItem('tvshow', {
        'status': 0,
        'totalEpisodesWatched': 0,
        'totalEpisodesCount': 3,
      });
      final apiAdapter = StubAdapter((options) {
        if (options.method != 'GET') return jsonBody(null, 204);
        return jsonBody({
          ...item.toJson(),
          'seasons': [
            for (var index = 1; index <= 3; index++)
              {
                'id': 's$index',
                'tvShowId': item.id,
                'title': 'Season $index',
                'seasonNumber': index,
                'currentEpisode': 0,
                'totalEpisodes': 1,
                'status': 0,
              },
          ],
        });
      });
      final dio = Dio(BaseOptions(baseUrl: 'http://localhost:5150'))
        ..httpClientAdapter = apiAdapter;
      final providers = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
      );
      addTearDown(providers.dispose);
      final ctrl = providers.read(seriesProgressControllerProvider);
      final statuses = <MediaStatus>[];
      void recordStatus(MediaItem _, MediaStatus status) =>
          statuses.add(status);

      expect(ctrl.stepSeriesEpisodes(item, 1, onStatusChange: recordStatus), 1);
      expect(ctrl.stepSeriesEpisodes(item, 1, onStatusChange: recordStatus), 2);
      await flushPendingProgressWrites();

      expect(statuses, [MediaStatus.inProgress]);
      expect(
        apiAdapter.seen
            .where((request) => request.method == 'PUT')
            .map((request) => {request.path: request.data}),
        [
          {
            '/api/seasons/s1/progress': {'currentEpisode': 1},
          },
          {
            '/api/seasons/s2/progress': {'currentEpisode': 1},
          },
        ],
      );
      final toast = providers.read(toastStoreProvider).single;
      expect(toast.showOk, isTrue);
      expect(toast.undo, isNotNull);
      expect(toast.actions.single.id, 'keepStatus');
    });

    testWidgets('подзаголовок: cardTypeLabel + seasonsCount', (tester) async {
      await pump(
        tester,
        TvShowCard(
          props: MediaCardProps(item: mediaItem('tvshow', {'seasonsCount': 4})),
        ),
      );
      expect(find.text('Сериал • 4'), findsOneWidget);
      await pump(
        tester,
        TvShowCard(props: MediaCardProps(item: mediaItem('tvshow', {}))),
      );
      expect(find.text('Сериал'), findsOneWidget);
    });

    testWidgets('текст эпизодов: «N / total» и «N эп.» без total', (
      tester,
    ) async {
      await pump(
        tester,
        TvShowCard(
          props: MediaCardProps(
            item: mediaItem('tvshow', {
              'totalEpisodesWatched': 5,
              'totalEpisodesCount': 12,
            }),
            onEpisodeStep: (item, watched) async {},
          ),
        ),
      );
      expect(find.text('5 / 12'), findsOneWidget);
      await pump(
        tester,
        TvShowCard(
          props: MediaCardProps(
            item: mediaItem('tvshow', {'totalEpisodesWatched': 5}),
            onEpisodeStep: (item, watched) async {},
          ),
        ),
      );
      expect(find.text('5 эп.'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });

    testWidgets(
      'шаг: локальный счётчик мгновенно + onEpisodeStep с абсолютом',
      (tester) async {
        final steps = <int>[];
        await pump(
          tester,
          TvShowCard(
            props: MediaCardProps(
              item: mediaItem('tvshow', {
                'totalEpisodesWatched': 5,
                'totalEpisodesCount': 12,
              }),
              onEpisodeStep: (item, watched) async => steps.add(watched),
            ),
          ),
        );

        final center = tester.getCenter(find.byType(TvShowCard).first);
        final gesture = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
          pointer: 7,
        );
        await gesture.addPointer(location: center);
        addTearDown(gesture.removePointer);
        await gesture.moveTo(center);
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(LucideIcons.plus));
        await tester.pumpAndSettle();
        expect(steps, [6]);
        expect(find.text('6 / 12'), findsOneWidget);

        await tester.tap(find.byIcon(LucideIcons.minus));
        await tester.pumpAndSettle();
        expect(steps, [6, 5]);
        expect(find.text('5 / 12'), findsOneWidget);

        // Дебаунс серии (3s) — не оставить pending timer.
        await tester.pump(const Duration(seconds: 3, milliseconds: 200));
        await tester.pumpAndSettle();
      },
    );

    testWidgets('F05a poster badge cancellation preserves completed progress', (
      tester,
    ) async {
      final statuses = <MediaStatus>[];
      await pump(
        tester,
        TvShowCard(
          props: MediaCardProps(
            item: mediaItem('tvshow', {
              'status': MediaStatus.completed.value,
              'totalEpisodesWatched': 12,
            }),
            onStatusChange: (_, status) => statuses.add(status),
          ),
        ),
      );
      final badge = tester
          .widgetList<MediaStatusBadge>(find.byType(MediaStatusBadge))
          .single;
      badge.onSelect(MediaStatus.planned);
      await tester.pump();
      expect(container.read(confirmDialogProvider).current, isNotNull);
      container.read(confirmDialogProvider.notifier).cancel();
      await tester.pump();
      expect(statuses, isEmpty);
      expect(adapter.seen.where((request) => request.method == 'PUT'), isEmpty);
    });

    testWidgets('без onEpisodeStep остаётся одна кнопка статуса', (
      tester,
    ) async {
      await pump(
        tester,
        TvShowCard(
          props: MediaCardProps(
            item: mediaItem('tvshow', {'totalEpisodesWatched': 3}),
          ),
        ),
      );
      expect(find.byType(MediaStatusBadge), findsOneWidget);
      expect(find.byIcon(LucideIcons.play), findsOneWidget);
      // Степперных кнопок нет.
      expect(find.byIcon(LucideIcons.plus), findsNothing);
    });

    testWidgets('atLastEpisode: + задизейблен на последней серии', (
      tester,
    ) async {
      await pump(
        tester,
        TvShowCard(
          props: MediaCardProps(
            item: mediaItem('tvshow', {
              'totalEpisodesWatched': 12,
              'totalEpisodesCount': 12,
            }),
            onEpisodeStep: (item, watched) async {},
          ),
        ),
      );
      expect(find.text('12 / 12'), findsOneWidget);
      final controls = tester.widget<CardProgressControls>(
        find.byType(CardProgressControls),
      );
      expect(controls.incrementDisabled, isTrue);
      expect(controls.decrementDisabled, isFalse);
    });
  });
}
