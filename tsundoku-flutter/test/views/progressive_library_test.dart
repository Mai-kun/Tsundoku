import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/features/filter-and-sort/filter_bar.dart';
import 'package:tsundoku_flutter/features/update-progress/optimistic_progress.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/jobs_client.dart';
import 'package:tsundoku_flutter/shared/api/server_session.dart';
import 'package:tsundoku_flutter/shared/search/omni_library.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/views/home_view.dart';
import 'package:tsundoku_flutter/widgets/media-grid/media_grid.dart';

Map<String, dynamic> _book(int id) => {
  'id': 'b$id',
  'title': 'Book $id',
  'type': 'book',
  'status': 1,
  'createdAt': '2025-01-01T00:00:00Z',
};

ResponseBody _body(List<Object> rows, {int? total, int status = 200}) =>
    ResponseBody.fromString(
      jsonEncode(rows),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
        if (total != null) 'x-total-count': ['$total'],
      },
    );

class _Pages implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  final responses = <Completer<ResponseBody>>[];
  List<int> get offsets => [
    for (final request in requests) request.queryParameters['offset'] as int,
  ];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path != mediaEndpoint) return _body([]);
    requests.add(options);
    final gate = Completer<ResponseBody>();
    responses.add(gate);
    return gate.future;
  }

  @override
  void close({bool force = false}) {}
}

class _Library extends OmniLibrary {
  int? failAt;
  int builds = 0;

  @override
  OmniLibraryIndex buildIndex(
    Iterable<MediaItem> items,
    List<MediaItem> groups,
  ) {
    if (++builds == failAt) throw StateError('Index unavailable');
    return super.buildIndex(items, groups);
  }
}

void main() {
  late ProviderContainer container;
  late _Pages pages;
  late _Library library;
  final first = List.generate(500, _book);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    pages = _Pages();
    final dio = Dio()
      ..options.baseUrl = 'http://127.0.0.1:5150'
      ..transformer = SyncTransformer()
      ..httpClientAdapter = pages;
    container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(TsundokuApi(dio)),
        omniLibraryProvider.overrideWith(_Library.new),
      ],
    );
    addTearDown(container.dispose);
    library = container.read(omniLibraryProvider.notifier) as _Library;
  });

  Future<void> home(
    WidgetTester tester, {
    bool active = true,
    String? category,
    int revision = 0,
    void Function(String)? open,
    VoidCallback? search,
    VoidCallback? importTitles,
  }) async {
    // The app obtains the current notifier when mounting a server's views.
    library = container.read(omniLibraryProvider.notifier) as _Library;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                HomeView(
                  active: active,
                  selectedCategory: category,
                  refreshKey: revision,
                  loadLibraryCards: library.loadCards,
                  invalidateLibraryCards: library.invalidate,
                  onOpen: (item) => open?.call(item.id),
                  onMediaChanged: () {},
                  onSearchLibrary: search,
                  onImportLibrary: importTitles,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // Flush Dio's queued zero-duration work, leaving network gates closed.
    await tester.pump(Duration.zero);
  }

  testWidgets('only a successful empty library offers search and import', (
    tester,
  ) async {
    final actions = <String>[];
    await home(
      tester,
      search: () => actions.add('search'),
      importTitles: () => actions.add('import'),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Загрузка…'), findsOneWidget);
    expect(tester.widget<FilterBar>(find.byType(FilterBar)).totalCount, isNull);
    expect(find.text('Найти тайтл'), findsNothing);

    pages.responses.single.complete(_body([], status: 503));
    await tester.pumpAndSettle();
    expect(find.text('Загрузка…'), findsNothing);
    expect(find.text('Импортировать'), findsNothing);
    await tester.tap(find.text('Повторить'));
    await tester.pump(Duration.zero);
    expect(find.byKey(const ValueKey('grid-loading')), findsOneWidget);
    pages.responses.last.complete(_body([]));
    await tester.pumpAndSettle();

    expect(find.text('В библиотеке пока нет тайтлов'), findsOneWidget);
    expect(find.text('Сбросить фильтры'), findsNothing);
    await tester.tap(find.text('Найти тайтл'));
    await tester.tap(find.text('Импортировать'));
    expect(actions, ['search', 'import']);
  });

  void job(String status) {
    final jobs = container.read(jobsClientProvider.notifier);
    jobs.applyJson(
      jsonEncode({
        'jobId': 'import',
        'title': 'Offline',
        'currentStep': status,
        'status': status,
        'startedAt': '2026-01-01T00:00:00Z',
        'progressPercent': status == 'Completed' ? 100 : 10,
      }),
    );
  }

  Future<void> startHiddenJob(WidgetTester tester) async {
    await home(tester);
    pages.responses.single.complete(_body([_book(1)]));
    await tester.pumpAndSettle();
    final lifecycle = tester.binding.handleAppLifecycleStateChanged;
    lifecycle(AppLifecycleState.resumed);
    lifecycle(AppLifecycleState.inactive);
    lifecycle(AppLifecycleState.hidden);
    job('Running');
    await tester.pump(const Duration(milliseconds: 201));
    expect(pages.offsets, [0]);
    final index = container.read(omniLibraryProvider);
    expect(index.isCurrent, isFalse);
    expect(index.snapshot!.itemById('b1'), isNotNull);
  }

  void show(WidgetTester tester) {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }

  for (final terminal in ['Completed', 'Cancelled']) {
    testWidgets('hidden $terminal refreshes Home and search once', (
      tester,
    ) async {
      await startHiddenJob(tester);
      job(terminal);
      await tester.pump(Duration.zero);
      expect(pages.offsets, [0, 0]);
      pages.responses.last.complete(_body([_book(2)]));
      await tester.pumpAndSettle();
      expect(container.read(omniLibraryProvider).isCurrent, isTrue);
      show(tester);
      await tester.pumpAndSettle();
      expect(pages.offsets, [0, 0]);
      expect(find.text('Book 2'), findsOneWidget);
      final snapshot = container.read(omniLibraryProvider).snapshot!;
      expect(snapshot.itemById('b1'), isNull);
      expect(snapshot.itemById('b2'), isNotNull);
      container.read(jobsClientProvider.notifier).disconnect();
    });
  }

  testWidgets('restoring an active job reloads and a newer edit wins', (
    tester,
  ) async {
    await startHiddenJob(tester);
    show(tester);
    await tester.pump(Duration.zero);
    expect(pages.offsets, [0, 0]);
    library.refresh(immediate: true);
    await home(tester, revision: 1);
    expect(pages.requests[1].cancelToken!.isCancelled, isTrue);
    pages.responses.last.complete(_body([_book(3)]));
    await tester.pump(Duration.zero);
    pages.responses[1].complete(_body([_book(2)]));
    await tester.pumpAndSettle();
    expect(pages.offsets, [0, 0, 0]);
    expect(find.text('Book 3'), findsOneWidget);
    expect(
      container.read(omniLibraryProvider).snapshot!.itemById('b2'),
      isNull,
    );
    container.read(jobsClientProvider.notifier).disconnect();
  });

  testWidgets('a stale hidden profile cannot reload on show', (tester) async {
    await startHiddenJob(tester);
    container.read(serverSessionProvider.notifier).activate((
      profileId: 'other',
      url: 'http://127.0.0.1:5150',
      token: null,
    ));
    // The old Home can receive onShow before the first frame of the new session.
    show(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(pages.offsets, [0]);
    await home(tester);
    pages.responses.last.complete(_body([_book(4)]));
    await tester.pumpAndSettle();
    expect(pages.offsets, [0, 0]);
    expect(find.text('Book 4'), findsOneWidget);
    container.read(jobsClientProvider.notifier).disconnect();
  });

  testWidgets('a hidden mutation is visible without another request on show', (
    tester,
  ) async {
    await startHiddenJob(tester);
    library.refresh();
    // In a hidden app the shell's 200 ms debounce runs without a widget frame.
    await tester.pump(const Duration(milliseconds: 200));
    expect(pages.offsets, [0, 0]);
    show(tester);
    await home(tester, revision: 1);
    expect(pages.offsets, [0, 0]);
    pages.responses.last.complete(_body([_book(5)]));
    await tester.pumpAndSettle();
    expect(pages.offsets, [0, 0]);
    expect(find.text('Book 5'), findsOneWidget);
    expect(
      container.read(omniLibraryProvider).snapshot!.itemById('b5'),
      isNotNull,
    );
    container.read(jobsClientProvider.notifier).disconnect();
  });

  testWidgets('visible progress still refreshes Home immediately', (
    tester,
  ) async {
    await home(tester);
    pages.responses.single.complete(_body([_book(1)]));
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    job('Running');
    await tester.pump(Duration.zero);
    expect(pages.offsets, [0, 0]);
    pages.responses.last.complete(_body([_book(6)]));
    await tester.pumpAndSettle();
    expect(find.text('Book 6'), findsOneWidget);
    container.read(jobsClientProvider.notifier).disconnect();
  });

  testWidgets(
    'a blocked second page leaves usable cards, no final counts and no complete cache',
    (tester) async {
      String? opened;
      final warm = library.loadCards();
      await home(tester, open: (id) => opened = id);
      expect(pages.offsets, [0]);
      pages.responses.single.complete(_body(first, total: 501));
      await tester.pump(Duration.zero);
      await tester.pump(Duration.zero);
      expect(pages.offsets, [0, 500]);
      expect(pages.requests.first.queryParameters, containsPair('limit', 500));
      expect(
        pages.requests.first.queryParameters,
        containsPair('includeSearchFields', true),
      );
      expect(
        pages.requests.first.queryParameters,
        containsPair('includeGroupMembers', false),
      );
      final grid = tester.widget<MediaGrid>(find.byType(MediaGrid));
      expect(grid.sections!.single.items.first.id, 'b0');
      expect(
        tester.widget<FilterBar>(find.byType(FilterBar)).totalCount,
        isNull,
      );
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(container.read(homeCacheProvider).peek(homeKey), isNull);
      expect(container.read(omniLibraryProvider).isCurrent, isFalse);
      // Titles now sit below the poster. At 800×600 this caption can be
      // below the fold while the second page is still pending.
      await tester.ensureVisible(find.text('Book 0'));
      await tester.pump();
      expect(find.text('Book 0').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Book 0'));
      expect(opened, 'b0');

      await home(tester, active: false);
      await home(tester, category: 'manga');
      expect(find.byKey(const ValueKey('grid-loading')), findsOneWidget);
      expect(pages.offsets, [0, 500]);
      pages.responses.last.complete(
        _body([
          {..._book(500), 'type': 'manga'},
        ], total: 501),
      );
      await tester.pumpAndSettle();
      expect(await warm, hasLength(501));
      expect(find.text('Book 500'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(container.read(homeCacheProvider).peek(homeKey), hasLength(501));
      expect(container.read(omniLibraryProvider).isCurrent, isTrue);
      expect(pages.offsets, [0, 500]);
    },
  );

  testWidgets(
    'a failed member page resumes without reloading cards or previous members',
    (tester) async {
      await home(tester);
      pages.responses.single.complete(
        _body([
          {..._book(999), 'isGroup': true, 'memberCount': 501},
        ], total: 1),
      );
      await tester.pump(Duration.zero);
      pages.responses.last.complete(_body(first, total: 501));
      await tester.pump(Duration.zero);
      pages.responses.last.complete(_body([], status: 503));
      await tester.pumpAndSettle();
      expect(container.read(omniLibraryProvider).isCurrent, isFalse);
      expect(pages.offsets, [0, 0, 500]);
      final retry = library.loadCards();
      await tester.pump(Duration.zero);
      expect((await retry).single.id, 'b999');
      expect(pages.offsets, [0, 0, 500, 500]);
      // A completed or failed request must not root the next page through
      // Dio's cancellation listeners, including retries at the same offset.
      final tokens = pages.requests.map((request) => request.cancelToken!);
      expect(tokens.toSet(), hasLength(4));
      pages.responses.last.complete(_body([_book(500)], total: 501));
      await tester.pumpAndSettle();
      final state = container.read(omniLibraryProvider);
      expect(state.isCurrent, isTrue);
      expect(state.snapshot!.itemById('b0'), isNotNull);
      expect(state.snapshot!.itemById('b500'), isNotNull);
    },
  );

  testWidgets('unsupported wire rows do not truncate the next offset', (
    tester,
  ) async {
    await home(tester);
    pages.responses.single.complete(
      _body([
        {...first.first, 'type': 'unknown'},
        ...first.skip(1),
      ]),
    );
    await tester.pump(Duration.zero);
    expect(pages.offsets, [0, 500]);
    pages.responses.last.complete(_body([_book(500)]));
    await tester.pumpAndSettle();
    final items = container.read(homeCacheProvider).peek(homeKey)!;
    expect(items, hasLength(500));
    expect(items.last.id, 'b500');
  });

  testWidgets(
    'a preview edit survives subsequent pages without caching an incomplete library',
    (tester) async {
      await home(tester);
      pages.responses.single.complete(_body(first, total: 1001));
      await tester.pump(Duration.zero);
      await tester.pump(Duration.zero);
      final grid = tester.widget<MediaGrid>(find.byType(MediaGrid));
      grid.onStatusChange!(
        grid.sections!.single.items.first,
        MediaStatus.completed,
      );
      expect(container.read(homeCacheProvider).peek(homeKey), isNull);
      pages.responses.last.complete(
        _body(List.generate(500, (i) => _book(i + 500)), total: 1001),
      );
      await tester.pump(Duration.zero);
      await tester.pump(Duration.zero);
      expect(container.read(omniLibraryProvider).preview, hasLength(1000));
      expect(container.read(homeCacheProvider).peek(homeKey), isNull);
      pages.responses.last.complete(_body([_book(1000)], total: 1001));
      await tester.pumpAndSettle();
      final cached = container.read(homeCacheProvider).peek(homeKey)!;
      expect(cached, hasLength(1001));
      expect(cached.first.status, MediaStatus.completed);
      expect(pages.offsets, [0, 500, 1000]);
    },
  );

  for (final failAt in [1, 2]) {
    testWidgets(
      'a failure building index $failAt keeps cards and recovers without repeating HTTP',
      (tester) async {
        library.failAt = failAt;
        await home(tester);
        pages.responses.single.complete(
          _body([
            {..._book(999), 'isGroup': true, 'memberCount': 2},
          ], total: 1),
        );
        await tester.pump(Duration.zero);
        await tester.pump(Duration.zero);
        expect(find.text('Book 999'), findsOneWidget);
        expect(pages.offsets, [0, 0]);
        pages.responses.last.complete(_body([_book(1), _book(2)], total: 2));
        await tester.pumpAndSettle();
        expect(container.read(omniLibraryProvider).isCurrent, failAt == 1);
        final retry = library.loadCards();
        await tester.pump(Duration.zero);
        expect((await retry).single.id, 'b999');
        expect(pages.offsets, [0, 0]);
        final state = container.read(omniLibraryProvider);
        expect(state.isCurrent, isTrue);
        expect(state.snapshot!.itemById('b1'), isNotNull);
      },
    );
  }

  testWidgets(
    'the preview and final page both reconcile pending reading progress',
    (tester) async {
      applyOptimisticProgress(container, 'b0', 42);
      await home(tester);
      pages.responses.single.complete(_body(first, total: 501));
      await tester.pump(Duration.zero);
      await tester.pump(Duration.zero);
      final grid = tester.widget<MediaGrid>(find.byType(MediaGrid));
      expect(grid.sections!.single.items.first.currentPage, 42);
      pages.responses.last.complete(_body([_book(500)], total: 501));
      await tester.pumpAndSettle();
      expect(
        container.read(homeCacheProvider).peek(homeKey)!.first.currentPage,
        42,
      );
    },
  );

  testWidgets(
    'partial failure retains the grid and retry resumes at the failed wire offset',
    (tester) async {
      await home(tester);
      pages.responses.single.complete(_body(first, total: 502));
      await tester.pump(Duration.zero);
      pages.responses.last.complete(_body([], status: 503));
      await tester.pumpAndSettle();
      expect(find.text('Book 0'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(container.read(homeCacheProvider).peek(homeKey), isNull);
      await tester.tap(find.byKey(const ValueKey('library-retry')));
      await tester.pump(Duration.zero);
      expect(pages.offsets, [0, 500, 500]);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('Book 0'), findsOneWidget);
      pages.responses.last.complete(
        _body([_book(499), _book(500)], total: 502),
      );
      await tester.pumpAndSettle();
      final items = container.read(homeCacheProvider).peek(homeKey)!;
      expect(items.map((item) => item.id), List.generate(501, (i) => 'b$i'));
      expect(find.byKey(const ValueKey('library-retry')), findsNothing);
    },
  );

  testWidgets(
    'member indexing leaves groups usable and a refresh cancels the superseded member pass',
    (tester) async {
      await home(tester);
      pages.responses.single.complete(
        _body([
          {..._book(0), 'isGroup': true, 'memberCount': 2},
        ], total: 1),
      );
      await tester.pump(Duration.zero);
      await tester.pump(Duration.zero);
      expect(pages.offsets, [0, 0]);
      expect(
        pages.requests.last.queryParameters,
        containsPair('includeGroupMembers', true),
      );
      expect(find.text('Book 0'), findsOneWidget);
      expect(container.read(omniLibraryProvider).isCurrent, isFalse);
      library.refresh(immediate: true);
      await home(tester, revision: 1);
      expect(pages.requests.first.cancelToken!.isCancelled, isFalse);
      expect(pages.requests[1].cancelToken!.isCancelled, isTrue);
      pages.responses[2].complete(_body([_book(999)], total: 1));
      await tester.pumpAndSettle();
      pages.responses[1].complete(_body(first, total: 501));
      await tester.pumpAndSettle();
      final state = container.read(omniLibraryProvider);
      expect(state.isCurrent, isTrue);
      expect(state.snapshot!.itemById('b999'), isNotNull);
      expect(state.snapshot!.itemById('b0'), isNull);
      expect(pages.offsets, [0, 0, 0]);
      expect(find.text('Book 999'), findsOneWidget);
    },
  );

  testWidgets(
    'session reset cancels pagination and late responses cannot populate the next profile',
    (tester) async {
      await home(tester);
      pages.responses[0].complete(_body(first, total: 1500));
      await tester.pump(Duration.zero);
      expect(pages.offsets, [0, 500]);
      container.read(serverSessionProvider.notifier).activate((
        profileId: 'other',
        url: 'http://127.0.0.1:5150',
        token: null,
      ));
      await tester.pumpWidget(const SizedBox.shrink());
      await home(tester);
      expect(pages.offsets, [0, 500, 0]);
      expect(pages.requests.first.cancelToken!.isCancelled, isFalse);
      expect(pages.requests[1].cancelToken!.isCancelled, isTrue);
      pages.responses[2].complete(_body([_book(999)], total: 1));
      await tester.pumpAndSettle();
      pages.responses[1].complete(_body(first, total: 1500));
      await tester.pumpAndSettle();
      expect(pages.offsets, [0, 500, 0]);
      expect(find.text('Book 999'), findsOneWidget);
      expect(find.text('Book 0'), findsNothing);
      expect(
        container.read(homeCacheProvider).peek(homeKey)!.single.id,
        'b999',
      );
      expect(
        container.read(omniLibraryProvider).snapshot!.itemById('b0'),
        isNull,
      );
    },
  );

  testWidgets(
    'refresh from a preview listener stops the old pass between pages',
    (tester) async {
      container.listen(omniLibraryProvider, (_, next) {
        if (next.preview != null) library.refresh(immediate: true);
      });
      final original = library.loadCards();
      await tester.pump(Duration.zero);
      pages.responses.single.complete(_body(first, total: 501));
      await tester.pump(Duration.zero);
      expect(pages.offsets, [0, 0]);
      pages.responses.last.complete(_body([_book(999)], total: 1));
      await tester.pump(Duration.zero);
      expect((await original).single.id, 'b999');
      expect(container.read(omniLibraryProvider).isCurrent, isTrue);
      expect(pages.offsets, [0, 0]);
    },
  );

  testWidgets(
    'a failed revision cannot resume stale offsets after invalidation',
    (tester) async {
      await home(tester);
      pages.responses.single.complete(_body(first, total: 501));
      await tester.pump(Duration.zero);
      pages.responses.last.complete(_body([], status: 503));
      await tester.pumpAndSettle();
      library.refresh(immediate: true);
      await home(tester, revision: 1);
      expect(pages.offsets, [0, 500, 0]);
      pages.responses.last.complete(_body([_book(999)], total: 1));
      await tester.pumpAndSettle();
      expect(
        container.read(homeCacheProvider).peek(homeKey)!.single.id,
        'b999',
      );
      expect(find.text('Book 0'), findsNothing);
      expect(find.text('Book 999'), findsOneWidget);
    },
  );

  testWidgets(
    'a profile with an existing library keeps the complete snapshot during refresh',
    (tester) async {
      await home(tester);
      pages.responses.single.complete(_body([_book(999)]));
      await tester.pumpAndSettle();
      library.refresh(immediate: true);
      await home(tester, revision: 1);
      pages.responses.last.complete(_body(first, total: 501));
      await tester.pump(Duration.zero);
      await tester.pump(Duration.zero);
      expect(find.text('Book 999'), findsOneWidget);
      expect(find.text('Book 0'), findsNothing);
      expect(
        container.read(homeCacheProvider).peek(homeKey)!.single.id,
        'b999',
      );
      pages.responses.last.complete(_body([_book(500)], total: 501));
      await tester.pumpAndSettle();
      expect(find.text('Book 0'), findsOneWidget);
      expect(find.text('Book 999'), findsNothing);
      expect(container.read(homeCacheProvider).peek(homeKey), hasLength(501));
    },
  );

  testWidgets(
    'group cards and their members share an index only after the complete second pass',
    (tester) async {
      await home(tester);
      pages.responses.single.complete(
        _body([
          {..._book(0), 'isGroup': true, 'memberCount': 2},
        ], total: 1),
      );
      await tester.pump(Duration.zero);
      final index = container.read(omniLibraryProvider);
      expect(index.snapshot!.itemById('b0')!.isGroup, isTrue);
      expect(index.isCurrent, isFalse);
      pages.responses.last.complete(
        _body([
          {
            ..._book(1),
            'franchiseId': 'b0',
            'searchTitles': ['Original'],
          },
          {..._book(2), 'franchiseId': 'b0'},
        ], total: 2),
      );
      await tester.pumpAndSettle();
      final loaded = container.read(omniLibraryProvider);
      expect(loaded.isCurrent, isTrue);
      final matches = loaded.snapshot!.find(
        'Original',
        category: 'all',
        source: '',
      );
      expect(matches.map((m) => m.item.id), ['b0', 'b1']);
      expect(container.read(homeCacheProvider).peek(homeKey)!.single.id, 'b0');
      expect(pages.offsets, [0, 0]);
    },
  );
}
