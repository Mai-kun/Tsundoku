import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/features/calendar/calendar_schedule_cache.dart';
import 'package:tsundoku_flutter/features/prefetch-details/media_detail_prefetch.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/server_connections.dart';
import 'package:tsundoku_flutter/shared/api/server_session.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/dtos.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/views/calendar_view.dart';
import 'package:tsundoku_flutter/views/history_view.dart';
import 'package:tsundoku_flutter/views/media_detail_view.dart';
import 'package:tsundoku_flutter/views/stats_view.dart';
import 'package:tsundoku_flutter/widgets/stats/stats_hero_banner.dart';

const _origin = 'https://session-fixture.invalid';
const _date = '2026-03-16';
const _statsPath = '/api/media/stats/advanced';
const _tastePath = '/api/media/stats/taste-profile';
const _mediaPath = '/api/media/cycle-chronicle';
const _historyPath = '/api/history';
const _calendarPath = '/api/media/calendar';
const _deadlinesPath = '/api/media/calendar/backlog-deadlines';
const _detailPath = '/api/media/shared';

class _Storage implements ServerConnectionsStorage {
  ServerConnectionsData data = const ServerConnectionsData(
    activeProfileId: 'a',
    profiles: [
      ServerProfile(id: 'a', name: 'A', url: _origin, apiToken: 'fixture-a'),
      ServerProfile(id: 'b', name: 'B', url: _origin, apiToken: 'fixture-b'),
    ],
  );

  @override
  Future<ServerConnectionsData> load() async => data;

  @override
  Future<void> save(ServerConnectionsData next) async => data = next;

  @override
  Future<List<String>> discoverLocalUrls() async => [];
}

class _Request {
  final String path;
  final String? token;
  final String method;
  final done = Completer<Object>();

  _Request(this.path, this.token, this.method);

  void reply(Object body) => done.complete(body);

  void fail() =>
      done.completeError(ApiError(500, detail: 'Fixture response failed'));
}

class _FixtureServer {
  final _requests = <_Request>[];

  Future<T> request<T>(
    String path,
    String? token,
    T Function(Object) parse, {
    String method = 'GET',
  }) {
    final request = _Request(path, token, method);
    _requests.add(request);
    return request.done.future.then(parse);
  }

  _Request take(String path, String token, {String method = 'GET'}) {
    final index = _requests.indexWhere(
      (r) =>
          r.path == path && r.method == method && r.token == 'fixture-$token',
    );
    expect(
      index,
      greaterThanOrEqualTo(0),
      reason:
          'Expected $method $path for fixture-$token. '
          'Saw ${_requests.map((r) => (r.path, r.token))}',
    );
    return _requests.removeAt(index);
  }
}

class _FixtureApi extends TsundokuApi {
  final _FixtureServer server;

  _FixtureApi(this.server, String url, String? token)
    : super(Dio(BaseOptions(baseUrl: url)), apiToken: token);

  Future<T> _read<T>(String path, T Function(Object) parse) =>
      server.request(path, apiToken, parse);

  @override
  Future<AdvancedStats> getAdvancedStats({
    String scope = 'completed',
    CancelToken? cancelToken,
  }) => _read(
    _statsPath,
    (body) => AdvancedStats.fromJson(body as Map<String, dynamic>),
  );

  @override
  Future<TasteProfile> getTasteProfile({
    String scope = 'completed',
    CancelToken? cancelToken,
  }) => _read(
    _tastePath,
    (body) => TasteProfile.fromJson(body as Map<String, dynamic>),
  );

  @override
  Future<T> requestJson<T>(
    String path, {
    String method = 'GET',
    Object? body,
    Map<String, dynamic>? query,
    T Function(Object? json)? parse,
    CancelToken? cancelToken,
    String? contentType,
    Duration? sendTimeout,
    Duration? receiveTimeout,
    bool trackActivity = true,
  }) => path != _mediaPath
      ? Future.error(ApiError(404))
      : _read(
          path,
          (body) => <String, dynamic>{
            'version': 1,
            'hasMore': false,
            'rows': [
              for (final item in (body as List).cast<Map<String, dynamic>>())
                {...item, 'cycleId': item['id'], 'isCurrent': true},
            ],
          } as T,
        );

  @override
  Future<List<HistoryEvent>> getHistoryEvents({
    String? mediaId,
    String? date,
  }) => _read(
    _historyPath,
    (body) => (body as List)
        .map((e) => HistoryEvent.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  @override
  Future<CalendarScheduleDto> getCalendar({
    String? from,
    String? to,
    CancelToken? cancelToken,
  }) => _read(
    _calendarPath,
    (body) => CalendarScheduleDto.fromJson(body as Map<String, dynamic>),
  );

  @override
  Future<List<BacklogDeadlineDto>> getBacklogDeadlines({
    CancelToken? cancelToken,
  }) => _read(
    _deadlinesPath,
    (body) => (body as List)
        .map((e) => BacklogDeadlineDto.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  @override
  Future<MediaDetail> getMediaItem(String id) => _read(
    '/api/media/$id',
    (body) => MediaDetail.fromJson(body as Map<String, dynamic>),
  );

  @override
  Future<MediaDetail> setAutoRefreshInterval(String mediaId, int? days) =>
      server.request(
        '/api/media/$mediaId/auto-refresh',
        apiToken,
        (body) => MediaDetail.fromJson(body as Map<String, dynamic>),
        method: 'PUT',
      );

  @override
  Future<List<SourceInfo>> getSources({bool forceRefresh = false}) async => [];
}

class _Harness {
  final ProviderContainer container;
  final _FixtureServer server;

  _Harness(this.container, this.server);

  ServerConnectionsController get connections =>
      container.read(serverConnectionsProvider.notifier);

  static Future<_Harness> start(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final server = _FixtureServer();
    final container = ProviderContainer.test(
      overrides: [
        apiClientProvider.overrideWith((ref) {
          ref.watch(serverSessionEpochProvider);
          return _FixtureApi(
            server,
            ref.watch(apiBaseUrlProvider),
            ref.watch(apiTokenProvider),
          );
        }),
        serverConnectionsProvider.overrideWith(
          () => ServerConnectionsController(
            storage: _Storage(),
            pinger: (_, {apiToken}) async =>
                const ServerPingResult(ServerPingStatus.online),
          ),
        ),
        tProvider.overrideWithValue(translationsFor(Locale.ru)),
      ],
    );
    final harness = _Harness(container, server);
    await harness.connections.resolveStartup();
    await tester.pump();
    return harness;
  }

  Future<void> show(WidgetTester tester, Widget view) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: Scaffold(
            body: Consumer(
              builder: (_, ref, _) => KeyedSubtree(
                key: ValueKey(ref.watch(serverDataRevisionProvider)),
                child: view,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }
}

Map<String, Object> _stats(int total) => {
  for (final key in [
    'completedTitles',
    'completionRatePercent',
    'totalHours',
    'totalDays',
    'gameHours',
    'movieHours',
    'seriesHours',
    'animeHours',
    'bookHours',
    'mangaHours',
    'totalPagesRead',
    'totalChaptersRead',
    'totalEpisodesWatched',
    'averageScore',
    'currentStreakDays',
  ])
    key: 0,
  'totalTitles': total,
};

Map<String, Object> _taste(String title) => {
  'persona': {'title': title, 'description': 'Fixture', 'icon': 'fixture'},
  'sunkCost': {'lowScoreHours': 0, 'percentageOfTotal': 0, 'titlesCount': 0},
  'divergence': <String, Object>{},
};

Map<String, Object> _media(String title) => {
  'id': 'shared',
  'type': 'manga',
  'title': title,
  'status': 2,
  'createdAt': '${_date}T00:00:00Z',
  'startedAt': '${_date}T00:00:00Z',
  'finishedAt': '${_date}T00:00:00Z',
};

Map<String, Object> _event(String title) => {
  'id': 'event',
  'mediaId': 'shared',
  'type': 'Added',
  'title': title,
  'createdAt': '${_date}T00:00:00Z',
};

Map<String, Object> _schedule(String title) => {
  'from': '2026-03-01',
  'to': '2026-03-31',
  'days': [
    {
      'date': _date,
      'items': [
        {
          'mediaId': 'shared',
          'title': title,
          'type': 'manga',
          'kind': 'release',
        },
      ],
    },
  ],
};

Map<String, Object> _deadline(String title) => {
  'mediaId': 'deadline',
  'title': title,
  'type': 'tvshow',
  'kind': 'air_date',
  'deadlineDate': '2026-03-21',
  'daysLeft': 5,
  'episodeNumber': 2,
  'behindCount': 1,
};

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('statistics and taste stay within the current credential epoch', (
    tester,
  ) async {
    final harness = await _Harness.start(tester);
    final take = harness.server.take;
    Future<void> show(int refresh) => harness.show(
      tester,
      SingleChildScrollView(child: StatsView(refreshKey: refresh)),
    );
    int displayedTitles() => tester
        .widget<StatsHeroBanner>(find.byType(StatsHeroBanner))
        .stats
        .totalTitles;

    await show(0);
    take(_statsPath, 'a').reply(_stats(41));
    take(_tastePath, 'a').reply(_taste('Persona A'));
    await tester.pumpAndSettle();
    expect(displayedTitles(), 41);
    await show(1);
    final oldStats = take(_statsPath, 'a');
    final oldTaste = take(_tastePath, 'a');

    await harness.connections.setActiveProfileApiToken('fixture-b');
    await tester.pump();
    expect(find.byType(StatsHeroBanner), findsNothing);
    take(_statsPath, 'b').fail();
    take(_tastePath, 'b').fail();
    await tester.pumpAndSettle();
    oldStats.reply(_stats(42));
    oldTaste.reply(_taste('Late persona A'));
    await tester.pumpAndSettle();
    expect(find.byType(StatsHeroBanner), findsNothing);
    expect(find.text('Late persona A'), findsNothing);
    await tester.tap(find.text(translationsFor(Locale.ru).stats.tabTaste));
    await tester.pumpAndSettle();
    expect(find.text('Persona A'), findsNothing);
    expect(find.text('Late persona A'), findsNothing);

    await harness.connections.setActiveProfileApiToken('fixture-a');
    await tester.pump();
    expect(find.byType(StatsHeroBanner), findsNothing);
    take(_statsPath, 'a').reply(_stats(43));
    take(_tastePath, 'a').reply(_taste('Current persona'));
    await tester.pumpAndSettle();
    expect(displayedTitles(), 43);
    await tester.tap(find.text(translationsFor(Locale.ru).stats.tabTaste));
    await tester.pumpAndSettle();
    expect(find.text('Current persona'), findsOneWidget);
  });

  testWidgets(
    'a failed same-origin switch cannot show cached history or late activity',
    (tester) async {
      final harness = await _Harness.start(tester);
      final take = harness.server.take;
      await harness.show(tester, const HistoryView(refreshKey: 0));
      take(_mediaPath, 'a').reply([_media('Chronicle A')]);
      await tester.pumpAndSettle();
      expect(find.text('Chronicle A'), findsWidgets);
      await tester.tap(find.text('Активность'));
      await tester.pump();
      take(_historyPath, 'a').reply([_event('Activity A')]);
      await tester.pumpAndSettle();
      expect(find.text('Activity A'), findsWidgets);

      await harness.show(tester, const HistoryView(refreshKey: 1));
      final oldItems = take(_mediaPath, 'a');
      final oldEvents = take(_historyPath, 'a');
      await harness.connections.switchToProfile('b');
      await tester.pump();
      expect(find.text('Chronicle A'), findsNothing);
      take(_mediaPath, 'b').fail();
      oldItems.reply([_media('Late chronicle A')]);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Активность'));
      await tester.pump();
      expect(find.text('Activity A'), findsNothing);
      take(_historyPath, 'b').fail();
      oldEvents.reply([_event('Late activity A')]);
      await tester.pumpAndSettle();
      expect(find.text('Late activity A'), findsNothing);

      await harness.connections.switchToProfile('a');
      await tester.pump();
      expect(find.text('Late chronicle A'), findsNothing);
      take(_mediaPath, 'a').reply([_media('Chronicle after return')]);
      await tester.pumpAndSettle();
      expect(find.text('Chronicle after return'), findsWidgets);
    },
  );

  testWidgets(
    'calendar invalidation reloads the same epoch and cannot bring back previous deadlines',
    (tester) async {
      final harness = await _Harness.start(tester);
      final take = harness.server.take;
      await harness.show(tester, CalendarView(now: DateTime.parse(_date)));
      take(_calendarPath, 'a').reply(_schedule('Schedule A'));
      take(_deadlinesPath, 'a').reply([_deadline('Deadline A')]);
      await tester.pumpAndSettle();
      expect(find.text('Schedule A'), findsOneWidget);
      expect(find.text('Deadline A'), findsOneWidget);
      final epoch = harness.container.read(serverSessionEpochProvider);
      harness.container.invalidate(calendarScheduleCacheProvider);
      await tester.pump();
      final oldSchedule = take(_calendarPath, 'a');
      expect(harness.container.read(serverSessionEpochProvider), epoch);
      expect(find.text('Schedule A'), findsOneWidget);

      await harness.connections.switchToProfile('b');
      await tester.pump();
      expect(find.text('Schedule A'), findsNothing);
      expect(find.text('Deadline A'), findsNothing);
      take(_calendarPath, 'b').reply(_schedule('Schedule B'));
      take(_deadlinesPath, 'b').fail();
      await tester.pumpAndSettle();
      expect(find.text('Schedule B'), findsOneWidget);
      oldSchedule.reply(_schedule('Late schedule A'));
      await tester.pumpAndSettle();
      expect(find.text('Late schedule A'), findsNothing);
      expect(find.text('Schedule B'), findsOneWidget);
      expect(find.text('Deadline A'), findsNothing);
    },
  );

  testWidgets(
    'details for reused IDs ignore the failed old read and late old write',
    (tester) async {
      final harness = await _Harness.start(tester);
      final take = harness.server.take;
      Future<void> show(int refresh) => harness.show(
        tester,
        MediaDetailView(
          mediaId: 'shared',
          refreshKey: refresh,
          onBack: () {},
          onUpdate: () {},
          onDelete: (_) async {},
          onEdit: (_) {},
          onOpenRelated: (_) {},
          onSearch: (_) {},
          onOpenLists: () {},
        ),
      );
      await show(0);
      take(_detailPath, 'a').reply(_media('Detail A'));
      await tester.pumpAndSettle();
      expect(find.text('Detail A'), findsWidgets);

      final write = harness.container.read(saveAutoRefreshIntervalProvider)(
        'shared',
        10,
      );
      final oldWrite = take('$_detailPath/auto-refresh', 'a', method: 'PUT');
      await show(1);
      final oldRead = take(_detailPath, 'a');

      await harness.connections.switchToProfile('b');
      await tester.pump();
      expect(find.text('Detail A'), findsNothing);
      take(_detailPath, 'b').reply(_media('Detail B'));
      await tester.pumpAndSettle();
      expect(find.text('Detail B'), findsWidgets);
      final currentCalendarCache = harness.container.read(
        calendarScheduleCacheProvider,
      );
      oldRead.fail();
      oldWrite.reply(_media('Old detail mutation'));
      await write;
      await tester.pumpAndSettle();
      expect(find.text('Detail B'), findsWidgets);
      expect(find.text('Old detail mutation'), findsNothing);
      expect(
        harness.container.read(calendarScheduleCacheProvider),
        same(currentCalendarCache),
      );
      expect(
        harness.container.read(mediaDetailCacheProvider).peek('shared')?.title,
        'Detail B',
      );
    },
  );
}
