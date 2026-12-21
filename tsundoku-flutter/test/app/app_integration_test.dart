import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RendererBinding;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart'
    show Dialog, ScrollbarTheme, SelectionArea, TextField;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/app/app.dart';
import 'package:tsundoku_flutter/entities/media/ui/media_poster.dart';
import 'package:tsundoku_flutter/features/create-media/create_modal.dart';
import 'package:tsundoku_flutter/features/filter-and-sort/filter_bar.dart';
import 'package:tsundoku_flutter/features/search-external/search_modal.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/franchise_counting.dart';
import 'package:tsundoku_flutter/shared/api/jobs_client.dart';
import 'package:tsundoku_flutter/shared/api/server_connections.dart';
import 'package:tsundoku_flutter/shared/platform/platform.dart';
import 'package:tsundoku_flutter/shared/types/dtos.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/context_menu.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';
import 'package:tsundoku_flutter/shared/ui/image_lightbox.dart';
import 'package:tsundoku_flutter/shared/ui/popover_menu.dart';
import 'package:tsundoku_flutter/shared/utils/window_geometry.dart';
import 'package:tsundoku_flutter/views/calendar_view.dart';
import 'package:tsundoku_flutter/views/goals_view.dart';
import 'package:tsundoku_flutter/views/history_view.dart';
import 'package:tsundoku_flutter/views/home_view.dart';
import 'package:tsundoku_flutter/views/lists_view.dart';
import 'package:tsundoku_flutter/views/media_detail_view.dart';
import 'package:tsundoku_flutter/views/franchise_group_detail_view.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';
import 'package:tsundoku_flutter/views/settings_view.dart';
import 'package:tsundoku_flutter/views/stats_view.dart';
import 'package:tsundoku_flutter/widgets/layout/close_app_modal.dart';
import 'package:tsundoku_flutter/widgets/layout/header.dart';
import 'package:tsundoku_flutter/widgets/layout/sidebar.dart';
import 'package:tsundoku_flutter/widgets/layout/toast_container.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_header.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_sidebar.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_tabs.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_types.dart';

class _PendingCreateApi extends TsundokuApi {
  _PendingCreateApi()
    : super(
        Dio(BaseOptions(baseUrl: 'http://127.0.0.1:5150'))
          ..httpClientAdapter = _StubAdapter(),
      );

  final save = Completer<MediaDetail>();
  int submissions = 0;

  @override
  Future<MediaDetail> createMedia(CreateMediaBase payload) {
    submissions++;
    return save.future;
  }
}

class _StubAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.path;

    if (path == '/api/media/cycle-chronicle') {
      return ResponseBody.fromString(
        jsonEncode({'version': 1, 'hasMore': false, 'rows': <dynamic>[]}),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path == '/api/media/calendar') {
      return ResponseBody.fromString(
        jsonEncode({
          'from': options.queryParameters['from'],
          'to': options.queryParameters['to'],
          'days': [],
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path.contains('/api/settings/storage')) {
      if (path.contains('/api/media/media-nav-1')) {
        return ResponseBody.fromString(
          jsonEncode({
            'id': 'media-nav-1',
            'type': 'tvshow',
            'isAnime': true,
            'title': 'Frieren Test',
            'status': 1,
            'currentEpisode': 3,
            'totalEpisodes': 28,
            'createdAt': '2025-01-01T00:00:00Z',
            'updatedAt': '2025-01-01T00:00:00Z',
            'lastActivityAt': '2025-01-02T00:00:00Z',
          }),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      }

      return ResponseBody.fromString(
        jsonEncode({'isFirstRunSetupRequired': false}),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path.contains('/api/stats')) {
      if (path.contains('/api/media/media-nav-1')) {
        return ResponseBody.fromString(
          jsonEncode({
            'id': 'media-nav-1',
            'type': 'tvshow',
            'isAnime': true,
            'title': 'Frieren Test',
            'status': 1,
            'currentEpisode': 3,
            'totalEpisodes': 28,
            'createdAt': '2025-01-01T00:00:00Z',
            'updatedAt': '2025-01-01T00:00:00Z',
            'lastActivityAt': '2025-01-02T00:00:00Z',
          }),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      }

      return ResponseBody.fromString(
        jsonEncode({
          'totalItems': 0,
          'completedItems': 0,
          'inProgressItems': 0,
          'plannedItems': 0,
          'pausedItems': 0,
          'droppedItems': 0,
          'totalDaysSpent': 0.0,
          'meanScore': 0.0,
          'scoreDistribution': <String, dynamic>{},
          'categoryDistribution': <String, dynamic>{},
          'monthlyCompletions': <dynamic>[],
          'yearComparison': <dynamic>[],
          'topGenres': <dynamic>[],
          'dropEarlyPercent': 0.0,
          'dropMidPercent': 0.0,
          'dropLatePercent': 0.0,
          'dropReasonStats': <dynamic>[],
          'badges': <dynamic>[],
          'plannedTitles': 0,
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path.contains('/api/lists')) {
      if (path.contains('/api/media/media-nav-1')) {
        return ResponseBody.fromString(
          jsonEncode({
            'id': 'media-nav-1',
            'type': 'tvshow',
            'isAnime': true,
            'title': 'Frieren Test',
            'status': 1,
            'currentEpisode': 3,
            'totalEpisodes': 28,
            'createdAt': '2025-01-01T00:00:00Z',
            'updatedAt': '2025-01-01T00:00:00Z',
            'lastActivityAt': '2025-01-02T00:00:00Z',
          }),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      }

      return ResponseBody.fromString(
        jsonEncode(<dynamic>[]),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path.contains('/api/goals')) {
      if (path.contains('/api/media/media-nav-1')) {
        return ResponseBody.fromString(
          jsonEncode({
            'id': 'media-nav-1',
            'type': 'tvshow',
            'isAnime': true,
            'title': 'Frieren Test',
            'status': 1,
            'currentEpisode': 3,
            'totalEpisodes': 28,
            'createdAt': '2025-01-01T00:00:00Z',
            'updatedAt': '2025-01-01T00:00:00Z',
            'lastActivityAt': '2025-01-02T00:00:00Z',
          }),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      }

      return ResponseBody.fromString(
        jsonEncode(<dynamic>[]),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path.contains('/api/history')) {
      if (path.contains('/api/media/media-nav-1')) {
        return ResponseBody.fromString(
          jsonEncode({
            'id': 'media-nav-1',
            'type': 'tvshow',
            'isAnime': true,
            'title': 'Frieren Test',
            'status': 1,
            'currentEpisode': 3,
            'totalEpisodes': 28,
            'createdAt': '2025-01-01T00:00:00Z',
            'updatedAt': '2025-01-01T00:00:00Z',
            'lastActivityAt': '2025-01-02T00:00:00Z',
          }),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      }

      return ResponseBody.fromString(
        jsonEncode(<dynamic>[]),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
          'x-total-count': ['0'],
        },
      );
    }

    if (path.contains('/api/media/media-nav-1')) {
      return ResponseBody.fromString(
        jsonEncode({
          'id': 'media-nav-1',
          'type': 'tvshow',
          'isAnime': true,
          'title': 'Frieren Test',
          'status': 1,
          'currentEpisode': 3,
          'totalEpisodes': 28,
          'createdAt': '2025-01-01T00:00:00Z',
          'updatedAt': '2025-01-01T00:00:00Z',
          'lastActivityAt': '2025-01-02T00:00:00Z',
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    return ResponseBody.fromString(
      jsonEncode(<dynamic>[]),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
        'x-total-count': ['0'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _NoopJobs extends JobsClientController {
  @override
  void connect() {}
}

class _LocalConnection extends ServerConnectionsController {
  @override
  ServerConnectionsState build() => const ServerConnectionsState(
    profiles: [
      ServerProfile(
        id: 'local',
        name: 'Local server',
        url: kDefaultLocalServerUrl,
        isLocalAuto: true,
      ),
    ],
    activeProfileId: 'local',
    isInitialized: true,
  );
}

class _FakeClosePlatformService implements PlatformService {
  bool preventClose = false;
  int closeWindowCalls = 0;
  VoidCallback? closeListener;

  @override
  Future<void> initWindow({dynamic initialGeometry}) async {}

  @override
  Future<void> setPreventClose(bool prevent) async {
    preventClose = prevent;
  }

  @override
  VoidCallback addWindowCloseListener(VoidCallback onClose) {
    closeListener = onClose;
    return () {
      if (identical(closeListener, onClose)) closeListener = null;
    };
  }

  @override
  Future<void> closeWindow() async {
    closeWindowCalls += 1;
  }

  @override
  Future<void> copyText(String text) async {}

  @override
  Future<void> copyImagePng(Uint8List pngBytes) async {}

  @override
  Future<({Uint8List bytes, String mimeType})?> pasteImage() async => null;

  @override
  Future<void> saveFile({
    required String suggestedName,
    required Uint8List bytes,
    bool atomic = false,
  }) async {}

  @override
  Future<({String name, Uint8List bytes})?> pickFile({
    List<String>? allowedExtensions,
  }) async => null;

  @override
  Future<void> openExternalUrl(String url) async {}

  @override
  Future<WindowGeometry?> getWindowGeometry() async => null;

  @override
  Future<void> applyWindowGeometry(WindowGeometry geometry) async {}

  @override
  Future<List<Rect>> getDisplayBounds() async => const <Rect>[];

  @override
  VoidCallback addWindowGeometryListener(VoidCallback onChanged) => () {};
}

void main() {
  testWidgets(
    'source defaults refresh the library and a per-card override wins',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final oldPlatform = platformService;
      platformService = _FakeClosePlatformService();
      addTearDown(() => platformService = oldPlatform);

      final adapter = _CoverBlurFlowAdapter();
      final dio = Dio()..httpClientAdapter = adapter;
      await tester.pumpWidget(
        TsundokuApp(
          providerOverrides: [
            apiClientProvider.overrideWithValue(TsundokuApi(dio)),
            jobsClientProvider.overrideWith(_NoopJobs.new),
          ],
        ),
      );
      await tester.pumpAndSettle();
      final poster = find.byType(MediaPoster);
      expect(tester.widget<MediaPoster>(poster).blurred, isFalse);

      await tester.tap(find.text('Настройки'));
      await tester.pumpAndSettle();
      final choose = find.text('Выбрать источники');
      await tester.ensureVisible(choose);
      await tester.tap(choose);
      await tester.pumpAndSettle();
      await tester.tap(find.text('HentaiLib'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Сохранить'),
        ),
      );
      await tester.pumpAndSettle();
      expect(adapter.sources, ['hentailib']);

      await tester.tap(find.text('Главная'));
      await tester.pumpAndSettle();
      expect(tester.widget<MediaPoster>(poster).blurred, isTrue);

      await tester.tap(poster, buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Показать обложку'));
      await tester.pumpAndSettle();
      expect(adapter.coverOverride, isFalse);
      expect(tester.widget<MediaPoster>(poster).blurred, isFalse);
    },
  );

  testWidgets(
    'group and child routes honor mouse and keyboard history and count members',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final oldPlatform = platformService;
      platformService = _FakeClosePlatformService();
      addTearDown(() => platformService = oldPlatform);

      final dio = Dio()..httpClientAdapter = _FranchiseFlowAdapter();
      await tester.pumpWidget(
        TsundokuApp(
          providerOverrides: [
            apiClientProvider.overrideWithValue(TsundokuApi(dio)),
            jobsClientProvider.overrideWith(_NoopJobs.new),
          ],
        ),
      );
      await tester.pumpAndSettle();
      final filters = find.byType(FilterBar);
      expect(tester.widget<FilterBar>(filters).totalCount, 1);
      final container = ProviderScope.containerOf(tester.element(filters));
      final saving = container
          .read(franchiseCountingProvider.notifier)
          .save(FranchiseCountingMode.countMembers);
      await tester.pumpAndSettle();
      await saving;
      final bar = tester.widget<FilterBar>(filters);
      expect(bar.totalCount, 2);
      expect(bar.counts[StatusFilter.of(MediaStatus.completed)], 1);
      expect(bar.counts[StatusFilter.of(MediaStatus.planned)], 1);

      void expectDesktopDetailPanes(Finder sidebar, Finder content) {
        final sidebarRect = tester.getRect(sidebar);
        final contentRect = tester.getRect(content);
        expect(sidebarRect.width, 288);
        expect(contentRect.top, sidebarRect.top);
        expect(contentRect.left, greaterThan(sidebarRect.right));
        final sidebarScroll = Scrollable.of(
          tester.element(sidebar),
          axis: Axis.vertical,
        );
        final contentScroll = Scrollable.of(
          tester.element(content),
          axis: Axis.vertical,
        );
        expect(sidebarScroll, isNot(same(contentScroll)));
      }

      Future<void> settleGroup(String tab) async {
        final page = find.byType(FranchiseGroupDetailView);
        expect(page, findsOneWidget);
        expect(tester.widget<FranchiseGroupDetailView>(page).initialTab, tab);
        // The loading placeholder itself does not schedule animation frames.
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpAndSettle();
        expect(find.text('Cradle cycle'), findsOneWidget);
      }

      await tester.tap(find.text('Cradle cycle').first);
      await tester.pumpAndSettle();
      await settleGroup('overview');
      expectDesktopDetailPanes(
        find.byKey(const ValueKey('franchise-detail-sidebar')),
        find.byKey(const ValueKey('franchise-detail-content')),
      );

      Future<void> mouse(int button) async {
        await tester.sendEventToBinding(
          PointerDownEvent(position: const Offset(400, 300), buttons: button),
        );
        await tester.sendEventToBinding(
          const PointerUpEvent(position: Offset(400, 300)),
        );
        await tester.pumpAndSettle();
      }

      await mouse(kBackMouseButton);
      expect(find.byType(FranchiseGroupDetailView), findsNothing);
      await mouse(kForwardMouseButton);
      await settleGroup('overview');
      await tester.tap(find.byTooltip('Назад — Alt+←'));
      await tester.pumpAndSettle();
      expect(find.byType(FranchiseGroupDetailView), findsNothing);
      await tester.tap(find.byTooltip('Вперёд — Alt+→'));
      await tester.pumpAndSettle();
      await settleGroup('overview');
      await tester.tap(find.text('Связанное'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cradle One'));
      await tester.pumpAndSettle();
      expect(find.byType(MediaDetailView), findsOneWidget);
      expect(find.text('Часть группы «Cradle cycle»'), findsOneWidget);
      expectDesktopDetailPanes(
        find.byType(DetailSidebar),
        find.byType(DetailHeader),
      );

      Future<void> altArrow(LogicalKeyboardKey arrow) async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
        await tester.sendKeyDownEvent(arrow);
        await tester.sendKeyUpEvent(arrow);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
        await tester.pumpAndSettle();
      }

      void expectMedia(String id, SubTab tab) {
        expect(
          tester.widget<MediaDetailView>(find.byType(MediaDetailView)).mediaId,
          id,
        );
        expect(tester.widget<DetailTabs>(find.byType(DetailTabs)).active, tab);
      }

      await tester.tap(find.text('Связанное'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Cradle Two'));
      await tester.tap(find.text('Cradle Two'));
      await tester.pumpAndSettle();
      expectMedia(_FranchiseFlowAdapter.siblingId, SubTab.overview);
      await mouse(kBackMouseButton);
      expectMedia(_FranchiseFlowAdapter.childId, SubTab.related);

      // Changing the active tab replaces this entry without losing Forward.
      await tester.tap(find.text('Обзор'));
      await tester.pumpAndSettle();
      await altArrow(LogicalKeyboardKey.arrowRight);
      expectMedia(_FranchiseFlowAdapter.siblingId, SubTab.overview);
      await altArrow(LogicalKeyboardKey.arrowLeft);
      expectMedia(_FranchiseFlowAdapter.childId, SubTab.overview);
      await altArrow(LogicalKeyboardKey.arrowLeft);
      await settleGroup('related');
      expect(find.text('Cradle One'), findsOneWidget);
      await altArrow(LogicalKeyboardKey.arrowRight);
      expect(find.byType(MediaDetailView), findsOneWidget);
      await tester.tap(find.text('Часть группы «Cradle cycle»'));
      await tester.pumpAndSettle();
      await settleGroup('overview');
    },
  );

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  TsundokuApi buildStubApi() {
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    dio.httpClientAdapter = _StubAdapter();
    return TsundokuApi(dio);
  }

  testWidgets('App renders HomeView by default and can navigate to all views', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = buildStubApi();

    await tester.pumpWidget(
      TsundokuApp(
        providerOverrides: [
          apiClientProvider.overrideWithValue(api),
          jobsClientProvider.overrideWith(_NoopJobs.new),
        ],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // The global menu sits above toasts and the lightbox across all routes.
    expect(find.byType(ContextMenu), findsOneWidget);
    expect(find.byType(ToastContainer), findsOneWidget);
    expect(find.byType(ImageLightbox), findsOneWidget);
    final overlays = tester.widget<Stack>(
      find
          .ancestor(of: find.byType(ContextMenu), matching: find.byType(Stack))
          .first,
    );
    expect(overlays.children.skip(1), [
      isA<ImageLightbox>(),
      isA<ToastContainer>(),
      isA<ContextMenu>(),
    ]);

    // Home view by default
    expect(find.byType(HomeView), findsOneWidget);
    final library = tester.element(find.byType(HomeView));
    final toolbar = tester.element(find.byType(FilterBar));
    final libraryPadding = tester.widget<SliverPadding>(
      find.ancestor(
        of: find.byType(HomeView),
        matching: find.byType(SliverPadding),
      ),
    );
    final thickness = ScrollbarTheme.of(library).thickness!.resolve({})!;
    expect(
      libraryPadding.padding.resolve(TextDirection.ltr).right - thickness,
      20,
    );
    for (final (label, category) in [
      ('Аниме', 'anime'),
      ('Игры', 'game'),
      ('Главная', null),
    ]) {
      await tester.tap(
        find.descendant(of: find.byType(Sidebar), matching: find.text(label)),
      );
      await tester.pumpAndSettle();
      expect(tester.element(find.byType(HomeView)), same(library));
      expect(tester.element(find.byType(FilterBar)), same(toolbar));
      expect(
        tester.widget<HomeView>(find.byType(HomeView)).selectedCategory,
        category,
      );
    }

    // Navigate to Stats via Sidebar
    await tester.tap(find.text('Статистика'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(StatsView), findsOneWidget);

    // Navigate to Lists via Sidebar
    await tester.tap(find.text('Списки'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(ListsView), findsOneWidget);

    // Navigate to History via Sidebar
    await tester.tap(find.text('История'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(HistoryView), findsOneWidget);

    // Navigate to Calendar via Sidebar
    await tester.tap(find.text('Календарь'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(CalendarView), findsOneWidget);
    final calendar = find.byType(CalendarView);
    await tester.tap(
      find.descendant(
        of: calendar,
        matching: find.byIcon(LucideIcons.layoutGrid),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('calendar-month-grid')), findsOneWidget);
    expect(
      find.ancestor(of: calendar, matching: find.byType(Scrollable)),
      findsNothing,
    );

    // Navigate to Goals via Sidebar
    await tester.tap(find.text('Цели'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(GoalsView), findsOneWidget);

    // Navigate to Settings via Sidebar
    await tester.tap(find.text('Настройки'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(SettingsView), findsOneWidget);
  });

  testWidgets('Back preserves appearance until discard and retains history', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      TsundokuApp(
        providerOverrides: [
          apiClientProvider.overrideWithValue(buildStubApi()),
          jobsClientProvider.overrideWith(_NoopJobs.new),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Настройки'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Светлая'));
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Отменить изменения оформления?'), findsOneWidget);
    // The topmost dialog consumes Back and keeps the original history cursor.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Отменить изменения оформления?'), findsNothing);
    expect(find.byType(SettingsView), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Отменить изменения'));
    await tester.pumpAndSettle();
    expect(find.byType(HomeView), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.browserForward);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsView), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(HomeView), findsOneWidget);
  });

  testWidgets('Header search opens SearchModal and can be closed', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = buildStubApi();

    await tester.pumpWidget(
      TsundokuApp(
        providerOverrides: [
          apiClientProvider.overrideWithValue(api),
          jobsClientProvider.overrideWith(_NoopJobs.new),
        ],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Initially modal is not open
    expect(find.byType(SearchModal), findsNothing);
    expect(find.byType(SelectionArea), findsNothing);

    final searchLabel = find.text('Поиск тайтлов');
    final labelRect = tester.getRect(searchLabel);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    final labelPoint = Offset(labelRect.left + 12, labelRect.center.dy);
    await mouse.addPointer(location: labelPoint);
    addTearDown(mouse.removePointer);
    await tester.pump();
    final tracker = RendererBinding.instance.mouseTracker;
    expect(tracker.debugDeviceActiveCursor(1), SystemMouseCursors.click);

    final title = tester.getRect(
      find.descendant(
        of: find.byType(Header),
        matching: find.text('Моя медиатека'),
      ),
    );
    await mouse.moveTo(Offset(title.left + 12, title.center.dy));
    await tester.pump();
    expect(tracker.debugDeviceActiveCursor(1), SystemMouseCursors.basic);

    await tester.tap(searchLabel);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(SearchModal), findsOneWidget);
    expect(find.byKey(const ValueKey('omni-search-modal')), findsOneWidget);
    final input = find.descendant(
      of: find.byType(SearchModal),
      matching: find.byType(EditableText),
    );
    await mouse.moveTo(tester.getCenter(input));
    await tester.pump();
    expect(tracker.debugDeviceActiveCursor(1), SystemMouseCursors.text);

    // Tap close button in SearchModal
    final closeFinder = find.byTooltip('Закрыть (Esc)');
    if (closeFinder.evaluate().isNotEmpty) {
      await tester.tap(closeFinder.first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(SearchModal), findsNothing);
    }
  });

  testWidgets('Sidebar Add Media opens external mode in the same modal', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = buildStubApi();

    await tester.pumpWidget(
      TsundokuApp(
        providerOverrides: [
          apiClientProvider.overrideWithValue(api),
          jobsClientProvider.overrideWith(_NoopJobs.new),
        ],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(CreateModal), findsNothing);

    // Tap "Добавить медиа" in Sidebar
    await tester.tap(find.text('Добавить медиа'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byKey(const ValueKey('omni-search-modal')), findsOneWidget);
    expect(find.text('Внешние источники'), findsOneWidget);
    expect(find.byType(CreateModal), findsNothing);
    await tester.tap(find.byTooltip('Добавить вручную'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(SearchModal), findsNothing);
    expect(find.byType(CreateModal), findsOneWidget);
  });

  testWidgets('F14b back actions leave a submitted draft open until settled', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = _PendingCreateApi();
    await tester.pumpWidget(
      TsundokuApp(
        providerOverrides: [
          apiClientProvider.overrideWithValue(api),
          jobsClientProvider.overrideWith(_NoopJobs.new),
        ],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.text('Добавить медиа'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tap(find.byTooltip('Добавить вручную'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    final titleField = find.descendant(
      of: find.widgetWithText(TsundokuTextField, 'Например, The Witcher 3'),
      matching: find.byType(TextField),
    );
    await tester.enterText(titleField, 'Pending draft');
    await tester.pump();
    await tester.tap(find.text('Добавить'));
    await tester.pump();
    expect(api.submissions, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byType(CreateModal), findsOneWidget);
    await tester.sendEventToBinding(
      const PointerDownEvent(
        position: Offset(400, 300),
        buttons: kBackMouseButton,
      ),
    );
    await tester.sendEventToBinding(
      const PointerUpEvent(position: Offset(400, 300)),
    );
    await tester.pump();
    expect(find.byType(CreateModal), findsOneWidget);
    await tester.sendKeyEvent(
      LogicalKeyboardKey.browserBack,
      platform: 'windows',
      physicalKey: PhysicalKeyboardKey.browserBack,
    );
    await tester.pump();
    expect(find.byType(CreateModal), findsOneWidget);

    api.save.completeError(StateError('rejected'));
    await tester.pump();
    expect(find.text('Pending draft'), findsOneWidget);
    await tester.sendKeyEvent(
      LogicalKeyboardKey.browserBack,
      platform: 'windows',
      physicalKey: PhysicalKeyboardKey.browserBack,
    );
    await tester.pump();
    expect(find.byType(CreateModal), findsNothing);
  });

  testWidgets(
    'Header power button always opens CloseAppModal with forcePrompt=true, while native close honors saved preference',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues(<String, Object>{
        'tsundoku_on_close_action': 'tray',
      });
      final fakePlatform = _FakeClosePlatformService();
      final prevPlatform = platformService;
      platformService = fakePlatform;
      addTearDown(() => platformService = prevPlatform);

      final api = buildStubApi();

      await tester.pumpWidget(
        TsundokuApp(
          providerOverrides: [
            apiClientProvider.overrideWithValue(api),
            jobsClientProvider.overrideWith(_NoopJobs.new),
            serverConnectionsProvider.overrideWith(_LocalConnection.new),
          ],
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(fakePlatform.preventClose, isTrue);
      expect(fakePlatform.closeListener, isNotNull);

      // 1. Native close button `[✕]` with saved 'tray' executes immediately without modal.
      fakePlatform.closeListener!.call();
      await tester.pump(const Duration(milliseconds: 500));
      expect(fakePlatform.closeWindowCalls, 1);
      expect(find.byType(CloseAppModal), findsNothing);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();

      // 2. Header `[⏻]` always opens CloseAppModal(forcePrompt: true) without checkbox.
      await tester.tap(find.byIcon(LucideIcons.power));
      await tester.pump();
      expect(find.byType(CloseAppModal), findsOneWidget);
      final modal = tester.widget<CloseAppModal>(find.byType(CloseAppModal));
      expect(modal.forcePrompt, isTrue);
      expect(find.text('Запомнить мой выбор'), findsNothing);
      expect(
        find.textContaining('Окно открыто по нажатию кнопки завершения'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Native close button [✕] opens CloseAppModal by default (ask) with Remember checkbox',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues(<String, Object>{});
      final fakePlatform = _FakeClosePlatformService();
      final prevPlatform = platformService;
      platformService = fakePlatform;
      addTearDown(() => platformService = prevPlatform);

      final api = buildStubApi();

      await tester.pumpWidget(
        TsundokuApp(
          providerOverrides: [
            apiClientProvider.overrideWithValue(api),
            jobsClientProvider.overrideWith(_NoopJobs.new),
            serverConnectionsProvider.overrideWith(_LocalConnection.new),
          ],
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      fakePlatform.closeListener!.call();
      await tester.pump();

      expect(find.byType(CloseAppModal), findsOneWidget);
      final modal = tester.widget<CloseAppModal>(find.byType(CloseAppModal));
      expect(modal.forcePrompt, isFalse);
      expect(find.text('Запомнить мой выбор'), findsOneWidget);
      expect(fakePlatform.closeWindowCalls, 0);
    },
  );

  testWidgets(
    'Ctrl+K (EN и RU раскладка) открывает SearchModal с автофокусом, повторный Ctrl+K и Esc закрывают',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues(<String, Object>{});
      final fakePlatform = _FakeClosePlatformService();
      final prevPlatform = platformService;
      platformService = fakePlatform;
      addTearDown(() => platformService = prevPlatform);

      final adapter = _SearchFlowAdapter();
      final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
      dio.httpClientAdapter = adapter;
      final api = TsundokuApi(dio);

      await tester.pumpWidget(
        TsundokuApp(
          providerOverrides: [
            apiClientProvider.overrideWithValue(api),
            jobsClientProvider.overrideWith(_NoopJobs.new),
          ],
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(SearchModal), findsNothing);

      // 1. Ctrl + K (EN) открывает SearchModal и ставит фокус в поле ввода.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(find.byType(SearchModal), findsOneWidget);
      final quickSearchField = find.descendant(
        of: find.byType(SearchModal),
        matching: find.byType(EditableText),
      );
      final editable = tester.widget<EditableText>(quickSearchField);
      expect(editable.focusNode.hasFocus, isTrue);

      await tester.enterText(quickSearchField, r'\GM-STEAM Hollow');
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(quickSearchField).controller.text,
        'Hollow',
      );
      String? selectedFilter(String filter) => tester
          .widgetList<TsundokuSelect<String>>(
            find.byType(TsundokuSelect<String>),
          )
          .singleWhere((select) => select.id == 'search-modal-$filter')
          .value;
      expect(selectedFilter('category'), 'game');
      expect(selectedFilter('source'), 'steam');
      expect(
        find.byKey(const ValueKey('search-category-filter')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('search-source-filter')), findsNothing);
      expect(find.byKey(const ValueKey('omni-search-modal')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('library-search-hollow-library')),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 1));
      expect(adapter.searchRequests, isEmpty);

      final searchState = tester.state<SearchModalState>(
        find.byType(SearchModal),
      );
      await tester.tap(
        find.byKey(const ValueKey('omni-search-external-action')),
      );
      await tester.pumpAndSettle();
      expect(
        tester.state<SearchModalState>(find.byType(SearchModal)),
        same(searchState),
      );
      expect(selectedFilter('category'), 'game');
      expect(selectedFilter('source'), 'steam');
      final external = adapter.searchRequests.singleWhere(
        (request) => request.path == '/api/external/search',
      );
      expect(external.queryParameters, {
        'query': 'Hollow',
        'type': 'game',
        'source': 'steam',
      });

      // 2. Повторный Ctrl + K закрывает SearchModal.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.byType(SearchModal), findsNothing);

      // 3. Русская раскладка (PhysicalKeyboardKey.keyK + кириллическая 'л') открывает SearchModal.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      HardwareKeyboard.instance.handleKeyEvent(
        const KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.keyK,
          logicalKey: LogicalKeyboardKey(0x0000043b),
          timeStamp: Duration(milliseconds: 10),
        ),
      );
      HardwareKeyboard.instance.handleKeyEvent(
        const KeyUpEvent(
          physicalKey: PhysicalKeyboardKey.keyK,
          logicalKey: LogicalKeyboardKey(0x0000043b),
          timeStamp: Duration(milliseconds: 20),
        ),
      );
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(find.byType(SearchModal), findsOneWidget);

      // 4. Escape закрывает SearchModal.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(SearchModal), findsNothing);

      await tester.tap(find.text('Настройки'));
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('omni-search-modal')), findsOneWidget);
      expect(find.byType(SearchModal), findsOneWidget);
    },
  );

  testWidgets(
    'Боковые кнопки мыши и клавиатура Back/Forward работают между разделами и карточкой медиа',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      SharedPreferences.setMockInitialValues(<String, Object>{});
      final fakePlatform = _FakeClosePlatformService();
      final prevPlatform = platformService;
      platformService = fakePlatform;
      addTearDown(() => platformService = prevPlatform);

      final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
      dio.httpClientAdapter = _DetailFlowAdapter();
      final api = TsundokuApi(dio);

      await tester.pumpWidget(
        TsundokuApp(
          providerOverrides: [
            apiClientProvider.overrideWithValue(api),
            jobsClientProvider.overrideWith(_NoopJobs.new),
          ],
        ),
      );
      await tester.pumpAndSettle();

      // 1. Библиотека -> карточка медиа -> Mouse Back -> возврат -> Mouse Forward -> снова карточка.
      expect(find.byType(HomeView), findsOneWidget);
      await tester.tap(find.text('Frieren Test').first);
      await tester.pumpAndSettle();
      expect(find.byType(MediaDetailView), findsOneWidget);

      await tester.sendEventToBinding(
        const PointerDownEvent(
          position: Offset(400, 300),
          buttons: kBackMouseButton,
        ),
      );
      await tester.sendEventToBinding(
        const PointerUpEvent(position: Offset(400, 300)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MediaDetailView), findsNothing);
      expect(find.byType(HomeView), findsOneWidget);

      await tester.sendEventToBinding(
        const PointerDownEvent(
          position: Offset(400, 300),
          buttons: kForwardMouseButton,
        ),
      );
      await tester.sendEventToBinding(
        const PointerUpEvent(position: Offset(400, 300)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MediaDetailView), findsOneWidget);

      // 2. Переходы: Назад (Библиотека) -> Статистика -> Настройки -> Back (Статистика) -> Back (Библиотека) -> Forward (Статистика).
      HardwareKeyboard.instance.handleKeyEvent(
        const KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.browserBack,
          logicalKey: LogicalKeyboardKey.browserBack,
          timeStamp: Duration(milliseconds: 30),
        ),
      );
      HardwareKeyboard.instance.handleKeyEvent(
        const KeyUpEvent(
          physicalKey: PhysicalKeyboardKey.browserBack,
          logicalKey: LogicalKeyboardKey.browserBack,
          timeStamp: Duration(milliseconds: 40),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(HomeView), findsOneWidget);

      await tester.tap(find.text('Статистика'));
      await tester.pumpAndSettle();
      expect(find.byType(StatsView), findsOneWidget);

      await tester.tap(find.text('Настройки'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsView), findsOneWidget);

      // Alt + ArrowLeft -> Статистика
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      expect(find.byType(StatsView), findsOneWidget);

      // Mouse Back -> Библиотека
      await tester.sendEventToBinding(
        const PointerDownEvent(
          position: Offset(400, 300),
          buttons: kBackMouseButton,
        ),
      );
      await tester.sendEventToBinding(
        const PointerUpEvent(position: Offset(400, 300)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(HomeView), findsOneWidget);

      // Alt + ArrowRight -> Статистика
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      expect(find.byType(StatsView), findsOneWidget);

      // browserForward -> Настройки
      HardwareKeyboard.instance.handleKeyEvent(
        const KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.browserForward,
          logicalKey: LogicalKeyboardKey.browserForward,
          timeStamp: Duration(milliseconds: 50),
        ),
      );
      HardwareKeyboard.instance.handleKeyEvent(
        const KeyUpEvent(
          physicalKey: PhysicalKeyboardKey.browserForward,
          logicalKey: LogicalKeyboardKey.browserForward,
          timeStamp: Duration(milliseconds: 60),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SettingsView), findsOneWidget);

      // При фокусе внутри SearchModal Alt + ArrowLeft не сбрасывает экран,
      // а Mouse Back закрывает модалку.
      await tester.tap(find.text('Поиск тайтлов'));
      await tester.pumpAndSettle();
      expect(find.byType(SearchModal), findsOneWidget);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      expect(find.byType(SearchModal), findsOneWidget);

      await tester.sendEventToBinding(
        const PointerDownEvent(
          position: Offset(400, 300),
          buttons: kBackMouseButton,
        ),
      );
      await tester.sendEventToBinding(
        const PointerUpEvent(position: Offset(400, 300)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SearchModal), findsNothing);
      expect(find.byType(SettingsView), findsOneWidget);
    },
  );
}

class _SearchFlowAdapter extends _StubAdapter {
  final searchRequests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path == '/api/media' &&
        options.queryParameters['includeSearchFields'] == true) {
      return ResponseBody.fromString(
        jsonEncode([
          {
            'id': 'hollow-library',
            'title': 'Hollow Knight',
            'type': 'game',
            'status': 2,
            'externalSource': 'Steam',
            'createdAt': '2026-01-01T00:00:00Z',
          },
        ]),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (options.path == '/api/external/search' ||
        options.path == '/api/media' &&
            options.queryParameters.containsKey('search')) {
      searchRequests.add(options);
      return ResponseBody.fromString(
        '[]',
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    return super.fetch(options, requestStream, cancelFuture);
  }
}

class _CoverBlurFlowAdapter extends _StubAdapter {
  static const id = 'ef9cb632-4415-465f-8407-927ecbe4032f';
  List<String> sources = [];
  bool? coverOverride;

  bool get blurred => coverOverride ?? sources.contains('hentailib');

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    ResponseBody ok(Object data) => ResponseBody.fromString(
      jsonEncode(data),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );

    switch (options.path) {
      case '/api/settings':
        if (options.method == 'PUT') {
          sources = List<String>.from(
            (options.data as Map)['blurredCoverSources'] as List,
          );
        }
        return ok({
          'franchiseCountingMode': 'GroupAsOne',
          'blurredCoverSources': sources,
        });
      case '/api/settings/sources':
        return ok([]);
      case '/api/media/$id/cover-blur':
        coverOverride = (options.data as Map)['isCoverBlurred'] as bool?;
        return ok({
          'isCoverBlurred': blurred,
          'coverBlurOverride': coverOverride,
        });
      case '/api/media':
        return ok([
          {
            'id': id,
            'type': 'manga',
            'title': 'Cover blur fixture',
            'externalSource': 'hentailib',
            'status': 1,
            'createdAt': '2026-01-01T00:00:00Z',
            'isCoverBlurred': blurred,
          },
        ]);
    }
    return super.fetch(options, requestStream, cancelFuture);
  }
}

class _DetailFlowAdapter extends _StubAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.path;
    if (path == '/api/media' || path.startsWith('/api/media?')) {
      return ResponseBody.fromString(
        jsonEncode([
          {
            'id': 'media-nav-1',
            'type': 'tvshow',
            'isAnime': true,
            'title': 'Frieren Test',
            'status': 1,
            'currentEpisode': 3,
            'totalEpisodes': 28,
            'createdAt': '2025-01-01T00:00:00Z',
            'updatedAt': '2025-01-01T00:00:00Z',
            'lastActivityAt': '2025-01-02T00:00:00Z',
          },
        ]),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
          'x-total-count': ['1'],
        },
      );
    }
    return super.fetch(options, requestStream, cancelFuture);
  }
}

class _FranchiseFlowAdapter extends _StubAdapter {
  static const groupId = 'c222168e-4615-4e31-b805-b2a7f00a9a87';
  static const childId = '0e926cb5-7df0-44aa-a885-a6eae9c8b32e';
  static const child = {
    'id': childId,
    'type': 'book',
    'title': 'Cradle One',
    'status': 2,
    'createdAt': '2026-01-01T00:00:00Z',
    'franchiseId': groupId,
    'franchiseTitle': 'Cradle cycle',
  };
  static const siblingId = '447abe46-ad85-40ad-995d-30834ed56190';
  static final sibling = {
    ...child,
    'id': siblingId,
    'title': 'Cradle Two',
    'status': 0,
  };
  String mode = 'GroupAsOne';

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    ResponseBody json(Object data) => ResponseBody.fromString(
      jsonEncode(data),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );

    switch (options.path) {
      case '/api/settings':
        if (options.method == 'PUT') {
          mode =
              (options.data as Map<String, dynamic>)['franchiseCountingMode']
                  as String;
        }
        return json({'franchiseCountingMode': mode});
      case '/api/media':
        if (options.queryParameters['includeGroupMembers'] == true) {
          return json([child, sibling]);
        }
        return json([
          {
            ...child,
            'id': groupId,
            'title': 'Cradle cycle',
            'status': 1,
            'isGroup': true,
            'memberCount': 2,
            'memberStatusCounts': {'0': 1, '2': 1},
          },
        ]);
      case '/api/franchises/$groupId/details':
        return json({
          'summary': {
            'franchiseId': groupId,
            'title': 'Cradle cycle',
            'mediaType': 'book',
            'memberCount': 2,
            'completionStatus': 1,
          },
          'progress': {'completedMembers': 1, 'totalMembers': 2},
          'members': [child, sibling],
        });
      case '/api/media/$childId':
        return json({
          ...child,
          'relatedMediaJson': jsonEncode([
            {...sibling, 'localItem': sibling},
          ]),
        });
      case '/api/media/$siblingId':
        return json(sibling);
    }
    return super.fetch(options, requestStream, cancelFuture);
  }
}
