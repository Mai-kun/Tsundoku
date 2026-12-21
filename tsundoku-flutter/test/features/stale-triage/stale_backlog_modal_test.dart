import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tsundoku_flutter/features/drop-reason/drop_reason_prompt.dart';
import 'package:tsundoku_flutter/features/stale-triage/stale_backlog_modal.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/types/index.dart';

class _FakeTriageAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  int pageAttempts = 0;
  bool rejectFocus = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);

    if (options.method == 'PUT' && options.path == '$mediaEndpoint/item-1') {
      if (rejectFocus) return ResponseBody.fromString('', 409);
      final date = DateTime.now().toUtc().toIso8601String();
      return ResponseBody.fromString(
        jsonEncode({
          'id': 'item-1',
          'title': 'Steins;Gate',
          'type': MediaType.tvshow.wire,
          'status': 1,
          'createdAt': '2024-01-01T00:00:00Z',
          'updatedAt': date,
          'lastActivityAt': date,
        }),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }

    if (options.method == 'GET' && options.path == mediaEndpoint) {
      final offset = options.queryParameters['offset'];
      if (offset == 500 && pageAttempts++ == 0) {
        return ResponseBody.fromString('', 503);
      }
      final date = offset == 0
          ? DateTime.now().toUtc().toIso8601String()
          : '2000-01-01T00:00:00Z';
      return ResponseBody.fromString(
        jsonEncode(
          List.generate(
            offset == 0 ? 500 : 1,
            (i) => {
              'id': '$offset-$i',
              'title': 'Title $offset-$i',
              'type': 'game',
              'status': 1,
              'createdAt': date,
              'updatedAt': date,
              'lastActivityAt': date,
            },
          ),
        ),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
          'x-total-count': ['501'],
        },
      );
    }

    return ResponseBody.fromString(
      jsonEncode({'success': true}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

MediaItem _makeStaleItem({
  required String id,
  required String title,
  required MediaType type,
  required int daysInactive,
  int? totalEpisodesCount,
  int? totalEpisodesWatched,
}) {
  final date = DateTime.now()
      .subtract(Duration(days: daysInactive))
      .toUtc()
      .toIso8601String();

  return MediaItem.fromJson({
    'id': id,
    'title': title,
    'type': type.wire,
    'status': 1, // inProgress
    'createdAt': date,
    'updatedAt': date,
    'lastActivityAt': date,
    'totalEpisodesCount': totalEpisodesCount,
    'totalEpisodesWatched': totalEpisodesWatched,
  });
}

Widget _buildSubject({
  bool isOpen = true,
  List<MediaItem>? items,
  VoidCallback? onClose,
  VoidCallback? onMediaChanged,
  _FakeTriageAdapter? adapter,
}) {
  // The 500-row response exceeds Dio's background decoding threshold.
  // Keep the entire request sequence on the widget test's fake clock.
  final dio = Dio()
    ..transformer = SyncTransformer()
    ..httpClientAdapter = adapter ?? _FakeTriageAdapter();
  final api = TsundokuApi(dio);

  return ProviderScope(
    overrides: [apiClientProvider.overrideWithValue(api)],
    child: MaterialApp(
      home: Scaffold(
        body: StaleBacklogModal(
          isOpen: isOpen,
          onClose: onClose ?? () {},
          items: items,
          onMediaChanged: onMediaChanged,
        ),
      ),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('triage actions wrap and remain reachable at 320dp', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _buildSubject(
        items: [
          _makeStaleItem(
            id: 'item-1',
            title: 'A long title that spans more than one line',
            type: MediaType.game,
            daysInactive: 240,
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final action = find.text('В планы');
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    expect(action.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hides when isOpen is false', (tester) async {
    await tester.pumpWidget(_buildSubject(isOpen: false));
    await tester.pumpAndSettle();

    expect(find.text('Ревизия заброшенного бэклога'), findsNothing);
  });

  testWidgets('F12a retries the failed page before declaring completion', (
    tester,
  ) async {
    final adapter = _FakeTriageAdapter();
    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();
    expect(adapter.requests.map((r) => r.queryParameters['offset']), [0, 500]);
    expect(find.text('Отличная работа!'), findsNothing);
    expect(find.text('Найдено висяков: 0'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('retry-backlog')));
    await tester.pumpAndSettle();
    expect(find.text('Title 500-0'), findsOneWidget);
    expect(find.text('Отличная работа!'), findsNothing);
    expect(adapter.requests.map((r) => r.queryParameters['offset']), [
      0,
      500,
      500,
    ]);
    for (final request in adapter.requests) {
      expect(request.queryParameters['status'], MediaStatus.inProgress.value);
      expect(request.queryParameters['includeGroupMembers'], true);
      expect(request.queryParameters['limit'], 500);
    }
  });

  testWidgets('shows celebration state when no stale items exist', (
    tester,
  ) async {
    await tester.pumpWidget(_buildSubject(isOpen: true, items: []));
    await tester.pumpAndSettle();

    expect(find.text('Ревизия заброшенного бэклога'), findsOneWidget);
    expect(find.text('Отличная работа!'), findsOneWidget);
  });

  testWidgets('renders stale items with progress and days inactive', (
    tester,
  ) async {
    final item = _makeStaleItem(
      id: 'item-1',
      title: 'Steins;Gate',
      type: MediaType.tvshow,
      daysInactive: 200,
      totalEpisodesCount: 24,
      totalEpisodesWatched: 12,
    );

    await tester.pumpWidget(_buildSubject(isOpen: true, items: [item]));
    await tester.pumpAndSettle();

    expect(find.text('Steins;Gate'), findsOneWidget);
    expect(find.textContaining('12 / 24'), findsOneWidget);
    expect(find.textContaining('200 дн.'), findsOneWidget);
    expect(find.text('В фокус'), findsOneWidget);
    expect(find.text('На паузу'), findsOneWidget);
    expect(find.text('Бросить'), findsOneWidget);
    expect(find.text('В планы'), findsOneWidget);
  });

  testWidgets('threshold buttons filter items and update count', (
    tester,
  ) async {
    final item1 = _makeStaleItem(
      id: 'item-1',
      title: 'Active item',
      type: MediaType.game,
      daysInactive: 100, // Stale only for 90d, not 180d
    );
    final item2 = _makeStaleItem(
      id: 'item-2',
      title: 'Very stale item',
      type: MediaType.game,
      daysInactive: 200, // Stale for 90d and 180d
    );

    await tester.pumpWidget(_buildSubject(isOpen: true, items: [item1, item2]));
    await tester.pumpAndSettle();

    // Default threshold is 180d: only item2 is found
    expect(find.text('Найдено висяков: 1'), findsOneWidget);
    expect(find.text('Very stale item'), findsOneWidget);
    expect(find.text('Active item'), findsNothing);

    // Switch to 90d threshold
    await tester.tap(find.text('90 дней (3 мес)'));
    await tester.pumpAndSettle();

    expect(find.text('Найдено висяков: 2'), findsOneWidget);
    expect(find.text('Active item'), findsOneWidget);
    expect(find.text('Very stale item'), findsOneWidget);
  });

  testWidgets('clicking Focus updates media and removes from list', (
    tester,
  ) async {
    final adapter = _FakeTriageAdapter();
    final item = _makeStaleItem(
      id: 'item-1',
      title: 'Steins;Gate',
      type: MediaType.tvshow,
      daysInactive: 200,
    );

    await tester.pumpWidget(
      _buildSubject(isOpen: true, items: [item], adapter: adapter),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('В фокус'));
    await tester.pumpAndSettle();

    expect(find.text('Steins;Gate'), findsNothing);
    expect(
      adapter.requests.any((r) => r.path.contains('/api/media/item-1')),
      isTrue,
    );
  });

  testWidgets('a Focus conflict restores the item without reporting success', (
    tester,
  ) async {
    final adapter = _FakeTriageAdapter()..rejectFocus = true;
    final item = _makeStaleItem(
      id: 'item-1',
      title: 'Steins;Gate',
      type: MediaType.tvshow,
      daysInactive: 200,
    );
    var changed = false;
    await tester.pumpWidget(
      _buildSubject(
        items: [item],
        adapter: adapter,
        onMediaChanged: () => changed = true,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('В фокус'));
    await tester.pumpAndSettle();

    expect(
      adapter.requests.singleWhere((r) => r.method == 'PUT').path,
      '$mediaEndpoint/item-1',
    );
    expect(find.text('Steins;Gate'), findsOneWidget);
    expect(changed, isFalse);
  });

  testWidgets('clicking Pause pauses media status', (tester) async {
    final adapter = _FakeTriageAdapter();
    final item = _makeStaleItem(
      id: 'item-1',
      title: 'Steins;Gate',
      type: MediaType.tvshow,
      daysInactive: 200,
    );

    await tester.pumpWidget(
      _buildSubject(isOpen: true, items: [item], adapter: adapter),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('На паузу'));
    await tester.pumpAndSettle();

    expect(find.text('Steins;Gate'), findsNothing);
    expect(
      adapter.requests.any(
        (r) =>
            r.path.contains('/api/media/item-1/status') &&
            r.data['status'] == 3,
      ),
      isTrue,
    );
  });

  testWidgets('clicking Drop drops media status and opens drop prompt', (
    tester,
  ) async {
    final adapter = _FakeTriageAdapter();
    final item = _makeStaleItem(
      id: 'item-1',
      title: 'Steins;Gate',
      type: MediaType.tvshow,
      daysInactive: 200,
    );

    final container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(
          TsundokuApi(Dio()..httpClientAdapter = adapter),
        ),
      ],
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: StaleBacklogModal(
              isOpen: true,
              onClose: () {},
              items: [item],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Бросить'));
    await tester.pumpAndSettle();

    expect(find.text('Steins;Gate'), findsNothing);
    expect(container.read(dropPromptStateProvider)?.id, 'item-1');
  });
}
