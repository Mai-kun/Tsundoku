import 'dart:async';
import 'dart:convert';
import 'dart:ui';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:tsundoku_flutter/features/search-external/search_modal.dart';
import 'package:tsundoku_flutter/features/search-external/search_result_presentation.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/search/search_command_field.dart';
import 'package:tsundoku_flutter/shared/search/omni_library.dart';
import 'package:tsundoku_flutter/shared/ui/popover_menu.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_image.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';
import 'package:tsundoku_flutter/widgets/media-detail/external_detail_modal.dart';

class _FakeSearchAdapter implements HttpClientAdapter {
  final List<Map<String, dynamic>> searchResults;
  final Map<String, List<Map<String, dynamic>>>? resultsByType;
  final List<Map<String, dynamic>> librarySearchResults;
  final List<Map<String, dynamic>> groups;
  final List<Map<String, dynamic>> recent;
  final List<RequestOptions> requests = [];
  final failedTypes = <String>{};
  final partialTypes = <String, String>{};
  final cancelledTypes = <String>{};
  final pendingTypes = <String, Completer<void>>{};
  final pendingDetails = <String, Completer<Map<String, dynamic>>>{};
  bool enableAniList = true;

  _FakeSearchAdapter({
    this.searchResults = const [],
    this.resultsByType,
    this.librarySearchResults = const [],
    this.groups = const [],
    this.recent = const [],
  });

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final path = options.path;

    if (path.contains('/api/settings/sources')) {
      const sourceDefaults = {
        'description': '',
        'requiresApiKey': false,
        'optionalApiKey': false,
        'isConfigured': true,
        'hasKey': false,
        'isScraper': false,
      };
      return _jsonResponse([
        {
          ...sourceDefaults,
          'id': 'anilist',
          'name': 'AniList',
          'isEnabled': enableAniList,
          'mediaTypes': ['anime', 'manga'],
        },
        {
          ...sourceDefaults,
          'id': 'rawg',
          'name': 'RAWG',
          'isEnabled': true,
          'mediaTypes': ['game'],
        },
      ]);
    }

    if (path.contains('/api/settings/category-order')) {
      return _jsonResponse([
        'anime',
        'manga',
        'movie',
        'tvshow',
        'game',
        'book',
      ]);
    }

    if (path.endsWith('/api/media') && options.method == 'GET') {
      final query = options.queryParameters;
      if (query['limit'] == 5 && query['sortBy'] == 'sortActivityDate') {
        return _jsonResponse(recent);
      }
      if (!query.containsKey('search')) return _jsonResponse([]);
      return _jsonResponse(
        query['includeGroupMembers'] == true ? librarySearchResults : groups,
      );
    }

    if (path.endsWith('/api/media') && options.method == 'POST') {
      final body = options.data is Map<String, dynamic>
          ? options.data as Map<String, dynamic>
          : <String, dynamic>{};
      return _jsonResponse({
        'id': 'created-id-123',
        'type': body['type'] ?? 'game',
        'title': body['title'] ?? 'Created Title',
        'status': body['status'] ?? 0,
        'altTitles': body['altTitles'],
        'score': null,
        'coverUrl': body['coverUrl'],
        'createdAt': '2026-01-01T00:00:00Z',
        'updatedAt': '2026-01-01T00:00:00Z',
        'isAnime': body['isAnime'] ?? false,
      });
    }

    if (path.contains('/api/external/search')) {
      final type = options.queryParameters['type'] as String;
      if (pendingTypes[type] case final pending?) await pending.future;
      if (cancelledTypes.contains(type)) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.cancel,
        );
      }
      if (failedTypes.contains(type)) return _jsonResponse({}, statusCode: 503);
      final response = _jsonResponse(
        resultsByType == null ? searchResults : resultsByType![type] ?? [],
      );
      if (partialTypes[type] case final failures?) {
        response.headers['x-tsundoku-search-failures'] = [failures];
      }
      return response;
    }

    if (path.contains('/api/external/details')) {
      if (pendingDetails[options.queryParameters['id']] case final pending?) {
        return _jsonResponse(await pending.future);
      }
      return _jsonResponse(searchResults.isNotEmpty ? searchResults.first : {});
    }

    if (options.method == 'DELETE') {
      return _jsonResponse({'success': true});
    }

    return _jsonResponse({});
  }

  ResponseBody _jsonResponse(dynamic data, {int statusCode = 200}) {
    return ResponseBody.fromString(
      jsonEncode(data),
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Widget _buildSubject({
  double textScale = 1,
  bool isOpen = true,
  bool initialExternal = true,
  bool autoExternal = true,
  bool libraryReady = true,
  String initialType = 'all',
  String initialQuery = '',
  _FakeSearchAdapter? adapter,
  void Function(MediaItem)? onMediaAdded,
  void Function(String)? onNavigateToMedia,
  ValueChanged<MediaItem>? onOpenLibraryItem,
  ValueChanged<String>? onOpenSettings,
  Map<String, String> appSections = const {},
  VoidCallback? onClose,
  VoidCallback? onSearchCommandSettings,
  Map<String, String>? aliases,
  int debounceMs = 50,
}) {
  final fixture = adapter ?? _FakeSearchAdapter();
  final dio = Dio()..httpClientAdapter = fixture;
  final index = OmniLibraryIndex(
    [
      ...fixture.recent,
      ...fixture.librarySearchResults,
    ].map(MediaItem.fromJson),
    groups: fixture.groups.map(MediaItem.fromJson),
  );
  final api = TsundokuApi(dio);

  return ProviderScope(
    overrides: [
      apiClientProvider.overrideWithValue(api),
      omniLibraryProvider.overrideWith(
        () => _SearchLibraryFixture(index, libraryReady),
      ),
      uiSettingsProvider.overrideWith(
        () => _SearchSettingsFixture(autoExternal),
      ),
      if (aliases != null) searchAliasesProvider.overrideWithValue(aliases),
    ],
    child: MaterialApp(
      theme: buildTsundokuTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: SearchModal(
          isOpen: isOpen,
          initialExternal: initialExternal,
          initialType: initialType,
          initialQuery: initialQuery,
          onClose: onClose ?? () {},
          onMediaAdded: onMediaAdded ?? (_) {},
          onNavigateToMedia: onNavigateToMedia,
          onOpenLibraryItem: onOpenLibraryItem,
          onOpenSettings: onOpenSettings,
          appSections: appSections,
          onSearchCommandSettings: onSearchCommandSettings,
          debounceMs: debounceMs,
        ),
      ),
    ),
  );
}

class _SearchLibraryFixture extends OmniLibrary {
  _SearchLibraryFixture(this.index, this.ready);
  final OmniLibraryIndex index;
  final bool ready;
  @override
  OmniLibraryState build() =>
      (snapshot: index, isCurrent: ready, preview: null);

  void replace(List<Map<String, dynamic>> rows) {
    state = (
      snapshot: OmniLibraryIndex(rows.map(MediaItem.fromJson)),
      isCurrent: true,
      preview: null,
    );
  }
}

_SearchLibraryFixture _library(WidgetTester tester) =>
    ProviderScope.containerOf(
      tester.element(find.byType(SearchModal)),
      listen: false,
    ).read(omniLibraryProvider.notifier) as _SearchLibraryFixture;

Finder _searchSelectFinder(String filter) => find.byWidgetPredicate(
  (widget) =>
      widget is TsundokuSelect<String> && widget.id == 'search-modal-$filter',
);

TsundokuSelect<String> _searchSelect(WidgetTester tester, String filter) =>
    tester.widget<TsundokuSelect<String>>(_searchSelectFinder(filter));

class _SearchSettingsFixture extends UiSettingsController {
  _SearchSettingsFixture(this.autoExternal);
  final bool autoExternal;
  @override
  UiSettingsState build() =>
      UiSettingsState(isLoaded: true, autoExternalSearch: autoExternal);
}

Map<String, dynamic> _libraryItem(
  String id,
  String title, {
  bool isGroup = false,
}) => {
  'id': id,
  'title': title,
  'isGroup': isGroup,
  'type': 'manga',
  'status': 2,
  'createdAt': '2026-01-01T00:00:00Z',
  'franchiseId': 'saga',
  'franchiseTitle': 'Cradle',
  'memberCount': isGroup ? 2 : 0,
  'coverUrl': 'https://example.test/cover.jpg',
  'isCoverBlurred': !isGroup,
  'score': 9,
  'releaseYear': 2025,
  'mangaFormat': 'manhwa',
  'currentChapter': 169,
  'totalChapters': 169,
  if (!isGroup) 'genres': ['fantasy', 'action', 'drama'],
  if (!isGroup) 'searchTitles': ['Cradle One'],
  if (id.startsWith('recent-')) 'updatedAt': '2026-03-01T00:00:00Z',
};

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'partial search keeps hits and retries only affected categories',
    (tester) async {
      final adapter =
          _FakeSearchAdapter(
              resultsByType: {
                'anime': [
                  {
                    'externalId': 'one',
                    'externalSource': 'kitsu',
                    'title': 'Kept result',
                    'type': 'anime',
                  },
                ],
              },
            )
            ..failedTypes.add('game')
            ..partialTypes['anime'] = 'anime:anilist,book:livelib';
      await tester.pumpWidget(
        _buildSubject(adapter: adapter, initialQuery: 'Kept'),
      );
      await tester.pumpAndSettle();
      final warning = find.textContaining('Неполные результаты');
      final retry = find.byKey(const ValueKey('search-retry-failed'));
      expect(tester.widget<Text>(warning).data, contains('AniList'));
      expect(tester.widget<Text>(warning).data, contains('Игра'));
      expect(tester.widget<Text>(warning).data, isNot(contains('LiveLib')));
      final hit = find.descendant(
        of: find.byKey(const ValueKey('search-grouped')),
        matching: find.text('Kept result'),
      );
      expect(hit, findsOneWidget);

      adapter.requests.clear();
      adapter.partialTypes.clear();
      await tester.tap(retry);
      await tester.pumpAndSettle();
      Iterable<dynamic> searched() => adapter.requests
          .where((r) => r.path.endsWith('/api/external/search'))
          .map((r) => r.queryParameters['type']);
      expect(searched(), unorderedEquals(['anime', 'game']));
      expect(tester.widget<Text>(warning).data, isNot(contains('AniList')));
      expect(hit, findsOneWidget);

      adapter.requests.clear();
      adapter.failedTypes.clear();
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(searched(), ['game']);
      expect(warning, findsNothing);
      expect(retry, findsNothing);
      expect(hit, findsOneWidget);
    },
  );

  testWidgets(
    'incomplete empty search excludes disabled and cancelled sources',
    (tester) async {
      final adapter = _FakeSearchAdapter()
        ..enableAniList = false
        ..cancelledTypes.add('game')
        ..partialTypes['anime'] = 'anime:anilist'
        ..partialTypes['book'] = 'book:livelib';
      await tester.pumpWidget(
        _buildSubject(adapter: adapter, initialQuery: 'Unknown'),
      );
      await tester.pumpAndSettle();
      final warning = find.textContaining('Неполные результаты');
      expect(tester.widget<Text>(warning).data, contains('Книга (LiveLib)'));
      expect(tester.widget<Text>(warning).data, isNot(contains('Игра')));
      expect(tester.widget<Text>(warning).data, isNot(contains('AniList')));
      expect(find.text('Ничего не найдено'), findsNothing);

      adapter.partialTypes.clear();
      adapter.requests.clear();
      await tester.tap(find.byKey(const ValueKey('search-retry-failed')));
      await tester.pumpAndSettle();
      expect(adapter.requests.single.queryParameters['type'], 'book');
      expect(warning, findsNothing);
      expect(find.text('Ничего не найдено'), findsOneWidget);
    },
  );

  testWidgets('hides when isOpen is false', (tester) async {
    await tester.pumpWidget(_buildSubject(isOpen: false));
    await tester.pumpAndSettle();

    expect(find.text('Поиск тайтлов'), findsNothing);
  });

  testWidgets('Omni Search opens a group member without a library request', (
    tester,
  ) async {
    String? opened;
    final adapter = _FakeSearchAdapter(
      librarySearchResults: [
        {
          'id': '0e926cb5-7df0-44aa-a885-a6eae9c8b32e',
          'status': 1,
          'type': 'book',
          'title': 'Cradle, volume 1',
          'createdAt': '2026-01-01T00:00:00Z',
          'franchiseId': 'c222168e-4615-4e31-b805-b2a7f00a9a87',
          'franchiseTitle': 'Cradle',
        },
      ],
    );
    await tester.pumpWidget(
      _buildSubject(
        adapter: adapter,
        initialExternal: false,
        initialType: 'book',
        initialQuery: 'Cradle',
        onNavigateToMedia: (id) => opened = id,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('В группе «Cradle»'), findsOneWidget);
    await tester.tap(find.text('Cradle, volume 1'));
    expect(opened, '0e926cb5-7df0-44aa-a885-a6eae9c8b32e');
    expect(adapter.requests, isEmpty);
  });

  testWidgets(
    'narrow scaled results keep the provider and touch action reachable',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final adapter = _FakeSearchAdapter(
        searchResults: [
          {
            'externalId': 'sample',
            'externalSource': 'rawg',
            'type': 'game',
            'title': 'Example game',
            'originalTitle': 'Sample',
            'rating': 8.5,
          },
        ],
      );
      await tester.pumpWidget(
        _buildSubject(
          adapter: adapter,
          textScale: 2,
          initialQuery: 'Example',
          initialType: 'game',
        ),
      );
      await tester.pumpAndSettle();
      final list = find.byKey(const ValueKey('search-cat-game'));
      expect(
        find.descendant(of: list, matching: find.text('rawg')),
        findsOneWidget,
      );
      final button = find.ancestor(
        of: find.byIcon(LucideIcons.plus),
        matching: find.byType(IconButton),
      );
      expect(
        tester.getSize(button).shortestSide,
        greaterThanOrEqualTo(Workspace.touch),
      );
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      expect(button.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('renders header, inputs and empty query placeholder', (
    tester,
  ) async {
    await tester.pumpWidget(_buildSubject(isOpen: true));
    await tester.pumpAndSettle();

    expect(find.text('Внешние базы'), findsNothing);
    expect(find.text('Поиск тайтлов'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Введите название для поиска…'), findsOneWidget);
  });

  testWidgets(
    'Add Media uses custom aliases and removes filters individually',
    (tester) async {
      final adapter = _FakeSearchAdapter();
      var openedSettings = false;
      await tester.pumpWidget(
        _buildSubject(
          adapter: adapter,
          aliases: {'comic': 'manga', 'al': 'anilist'},
          onSearchCommandSettings: () => openedSettings = true,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Команды поиска'));
      await tester.pumpAndSettle();
      expect(find.text('/comic'), findsOneWidget);
      expect(find.text('/gm'), findsNothing);
      await tester.tap(find.text('Настроить алиасы поиска'));
      expect(openedSettings, isTrue);

      await tester.enterText(find.byType(TextField), '/COMIC-AL villain');
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(_searchSelect(tester, 'category').value, 'manga');
      expect(_searchSelect(tester, 'source').value, 'anilist');
      final requests = adapter.requests.where(
        (request) => request.path == '/api/external/search',
      );
      expect(requests.single.queryParameters, {
        'type': 'manga',
        'source': 'anilist',
        'query': 'villain',
      });

      await tester.tap(_searchSelectFinder('source'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Все / По приоритету'));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(_searchSelect(tester, 'category').value, 'manga');
      expect(_searchSelect(tester, 'source').value, isEmpty);
      expect(requests.last.queryParameters, {
        'type': 'manga',
        'query': 'villain',
      });
    },
  );

  testWidgets(
    'Omni Search aligns command targets and synchronizes its filters',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final adapter = _FakeSearchAdapter();
      var openedSettings = false;
      await tester.pumpWidget(
        _buildSubject(
          initialExternal: false,
          adapter: adapter,
          autoExternal: false,
          onSearchCommandSettings: () => openedSettings = true,
        ),
      );
      await tester.pumpAndSettle();

      final palette = find.byKey(const ValueKey('omni-search-modal'));
      final empty = tester.getSize(palette);
      expect(empty.width, 1040);
      expect(empty.height, inInclusiveRange(240, 460));
      final field = find.byType(SearchCommandField);
      final hint = find.descendant(
        of: field,
        matching: find.byTooltip('Команды поиска'),
      );
      expect(
        find.descendant(of: hint, matching: find.text('/')),
        findsOneWidget,
      );
      await tester.tap(hint);
      await tester.pumpAndSettle();
      final commands = find.byKey(const ValueKey('omni-search-commands'));
      final footer = find.textContaining('Shift+Enter');
      expect(tester.getSize(palette).height, greaterThan(empty.height));
      expect(tester.getSize(commands).width, tester.getSize(palette).width);
      expect(
        tester.getTopLeft(commands).dy,
        greaterThan(tester.getBottomLeft(field).dy),
      );
      expect(
        tester.getBottomLeft(commands).dy,
        lessThan(tester.getTopLeft(footer).dy),
      );
      expect(find.text('Введите название для поиска…'), findsNothing);

      await tester.enterText(find.byType(TextField), '/an-');
      await tester.pumpAndSettle();
      expect(find.text('/an-anilist'), findsOneWidget);
      expect(find.text('/an-animelib'), findsOneWidget);
      expect(find.text('/an-steam'), findsNothing);
      final aligned = [
        for (final source in ['anilist', 'animelib', 'kitsu'])
          tester
              .getTopRight(
                find.byKey(ValueKey('omni-command-target-/an-$source')),
              )
              .dx,
      ];
      expect(aligned.toSet(), hasLength(1));
      final settings = find.text('Настроить алиасы поиска');
      expect(
        tester.getTopLeft(settings).dy,
        greaterThan(tester.getBottomLeft(find.text('/an-animelib')).dy),
      );
      await tester.tap(settings);
      expect(openedSettings, isTrue);

      await tester.tap(find.byType(TextField));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(commands, findsNothing);
      expect(
        find.byKey(const ValueKey('search-category-filter')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('search-source-filter')), findsNothing);
      expect(_searchSelect(tester, 'category').value, 'anime');
      expect(_searchSelect(tester, 'source').value, 'animelib');
      _searchSelect(tester, 'category').onChange('game');
      await tester.pumpAndSettle();
      expect(_searchSelect(tester, 'source').value, isEmpty);
      expect(
        _searchSelect(tester, 'source').options.map((option) => option.value),
        contains('steam'),
      );
      _searchSelect(tester, 'source').onChange('steam');
      await tester.pumpAndSettle();
      expect(_searchSelect(tester, 'source').value, 'steam');
      _searchSelect(tester, 'category').onChange('all');
      _searchSelect(tester, 'source').onChange('');
      await tester.pumpAndSettle();
      expect(_searchSelect(tester, 'category').value, 'all');
      expect(_searchSelect(tester, 'source').value, isEmpty);
      expect(adapter.requests, isEmpty);

      tester.view.physicalSize = const Size(760, 620);
      await tester.pumpAndSettle();
      expect(tester.getSize(palette).width, 608);
      expect(tester.getSize(palette).height, inInclusiveRange(240, 460));
    },
  );

  testWidgets(
    'Quick Search shows rich group and child rows and activates with Enter',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 920);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      MediaItem? opened;
      final adapter = _FakeSearchAdapter(
        groups: [_libraryItem('saga', 'Cradle', isGroup: true)],
        librarySearchResults: [_libraryItem('first', 'Unsouled')],
      );
      await tester.pumpWidget(
        _buildSubject(
          initialExternal: false,
          initialQuery: 'Cradle',
          adapter: adapter,
          onOpenLibraryItem: (item) => opened = item,
        ),
      );
      await tester.pumpAndSettle();

      final group = find.byKey(const ValueKey('library-search-saga'));
      final child = find.byKey(const ValueKey('library-search-first'));
      Finder inRow(Finder row, Finder match) =>
          find.descendant(of: row, matching: match);
      expect(tester.getSize(child).height, 90);
      expect(
        tester.getTopLeft(group).dy,
        lessThan(tester.getTopLeft(child).dy),
      );
      expect(inRow(group, find.byIcon(LucideIcons.layers)), findsOneWidget);
      expect(inRow(group, find.text('2 части')), findsOneWidget);
      expect(inRow(child, find.text('В группе «Cradle»')), findsOneWidget);
      expect(
        inRow(child, find.text('Также известно как Cradle One')),
        findsOneWidget,
      );
      expect(inRow(child, find.text('2025')), findsOneWidget);
      expect(inRow(child, find.text('Манхва · 169 / 169 гл.')), findsOneWidget);
      final year = tester.getRect(inRow(child, find.text('2025')));
      final meta = tester.getRect(
        inRow(child, find.text('Манхва · 169 / 169 гл.')),
      );
      expect(year.center.dy, meta.center.dy);
      expect(meta.left - year.right, Workspace.tight);
      expect(inRow(child, find.text('Фэнтези')), findsOneWidget);
      expect(inRow(child, find.text('Боевик')), findsOneWidget);
      expect(inRow(child, find.text('Драма')), findsNothing);
      expect(inRow(child, find.text('Завершено')), findsOneWidget);
      expect(inRow(child, find.text('9')), findsOneWidget);
      expect(inRow(child, find.byIcon(LucideIcons.star)), findsOneWidget);
      final cover = inRow(child, find.byType(TsundokuImage));
      expect(tester.getSize(cover), const Size(54, 76));
      expect(tester.widget<TsundokuImage>(cover).blurred, isTrue);
      expect(
        inRow(group, find.byIcon(LucideIcons.cornerDownLeft)),
        findsOneWidget,
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(
        inRow(child, find.byIcon(LucideIcons.cornerDownLeft)),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(opened?.id, 'first');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(opened?.id, 'saga');
      expect(opened?.isGroup, isTrue);
    },
  );

  testWidgets(
    'Quick Search shows five recent items and scrolls the active result into view',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 920);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      MediaItem? opened;
      final adapter = _FakeSearchAdapter(
        recent: [
          for (var i = 0; i < 6; i++)
            {
              ..._libraryItem('recent-$i', 'Recent $i'),
              if (i == 4) 'author': 'Lila Chen',
            },
        ],
        librarySearchResults: [
          for (var i = 0; i < 15; i++) _libraryItem('$i', 'Result $i'),
        ],
      );
      await tester.pumpWidget(
        _buildSubject(
          initialExternal: false,
          adapter: adapter,
          onOpenLibraryItem: (item) => opened = item,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Недавняя активность'), findsOneWidget);
      expect(find.text('Recent 4'), findsOneWidget);
      expect(find.text('Lila Chen'), findsOneWidget);
      expect(find.text('Recent 5'), findsNothing);
      await tester.enterText(find.byType(TextField), 'Result');
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      final last = find.byKey(const ValueKey('library-search-14'));
      expect(last.hitTestable(), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(opened?.id, '14');
    },
  );

  testWidgets('shows three flat external result rows in the desktop modal', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final adapter = _FakeSearchAdapter(
      searchResults: [
        {
          'id': 'hit-1',
          'externalId': '123',
          'title': 'Elden Ring',
          'originalTitle': 'ELDEN RING',
          'type': 'game',
          'externalSource': 'rawg',
          'rating': 9.5,
          'platform': 'PC',
          'description': 'A fantasy action-RPG.',
          'coverUrl': 'https://example.test/elden.jpg',
        },
        for (final (id, name) in [
          ('124', 'Shadow of the Erdtree'),
          ('125', 'Nightreign'),
        ])
          {
            'externalId': id,
            'title': name,
            'type': 'game',
            'externalSource': 'rawg',
          },
      ],
    );

    await tester.pumpWidget(
      _buildSubject(
        adapter: adapter,
        initialQuery: 'Elden',
        initialType: 'game',
        debounceMs: 10,
      ),
    );
    await tester.pumpAndSettle();

    final list = find.byKey(const ValueKey('search-cat-game'));
    Finder inList(Finder child) => find.descendant(of: list, matching: child);
    expect(inList(find.text('Elden Ring')), findsOneWidget);
    expect(inList(find.text('A fantasy action-RPG.')), findsOneWidget);
    expect(find.text('rawg'), findsNWidgets(3));
    expect(inList(find.text('9.5')), findsOneWidget);
    expect(
      tester.getSize(inList(find.byType(TsundokuImage))),
      const Size(54, 76),
    );
    for (final title in ['Elden Ring', 'Shadow of the Erdtree', 'Nightreign']) {
      final row = find.ancestor(
        of: inList(find.text(title)),
        matching: find.byType(InkWell),
      );
      expect(row.hitTestable(), findsOneWidget);
      expect(tester.getSize(row).height, 105);
      expect(tester.widget<InkWell>(row).child, isA<Padding>());
    }
    expect(find.byType(Divider), findsAtLeastNWidgets(2));
  });

  testWidgets('a slower category cannot replace the chosen preview', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final anime = Completer<void>();
    final adapter = _FakeSearchAdapter(
      resultsByType: {
        'anime': [
          {
            'externalId': 'a1',
            'title': 'Late arrival',
            'type': 'anime',
            'externalSource': 'anilist',
          },
        ],
        'game': [
          for (final id in ['g1', 'g2'])
            {
              'externalId': id,
              'title': 'Playable $id',
              'type': 'game',
              'externalSource': 'steam',
            },
        ],
      },
    )..pendingTypes['anime'] = anime;
    await tester.pumpWidget(
      _buildSubject(
        initialExternal: false,
        initialQuery: 'Playable',
        autoExternal: false,
        adapter: adapter,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('omni-external-trigger')));
    await tester.pump();
    await tester.pump(Workspace.settle);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.pump(Workspace.settle);
    final inspector = find.byKey(const ValueKey('omni-search-inspector'));
    final chosen = find.descendant(
      of: inspector,
      matching: find.text('Playable g2'),
    );
    expect(chosen, findsOneWidget);
    anime.complete();
    await tester.pumpAndSettle();
    expect(find.text('Late arrival'), findsOneWidget);
    expect(chosen, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: inspector, matching: find.text('Playable g1')),
      findsOneWidget,
    );
  });

  testWidgets('grouped keyboard navigation survives refresh and dropdowns', (
    tester,
  ) async {
    Map<String, dynamic> hit(String id, String type, String source) => {
      'externalId': id,
      'title': 'Result $id',
      'type': type,
      'externalSource': source,
    };
    final adapter = _FakeSearchAdapter(
      resultsByType: {
        'anime': [
          for (var index = 1; index <= 6; index++)
            hit('a$index', 'anime', 'anilist'),
        ],
        'game': [hit('g1', 'game', 'steam'), hit('g2', 'game', 'steam')],
      },
      librarySearchResults: [
        {
          ..._libraryItem('owned', 'Result g2'),
          'type': 'game',
          'externalId': 'g2',
          'externalSource': 'steam',
        },
      ],
    );
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    String? opened;
    await tester.pumpWidget(
      _buildSubject(
        adapter: adapter,
        initialExternal: false,
        initialQuery: 'Result',
        autoExternal: false,
        onNavigateToMedia: (id) => opened = id,
      ),
    );
    await tester.pumpAndSettle();
    final inspector = find.byKey(const ValueKey('omni-search-inspector'));
    final refresh = find.byKey(const ValueKey('omni-external-trigger'));
    Future<void> press(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    void shows(String title) => expect(
      find.descendant(of: inspector, matching: find.text(title)),
      findsOneWidget,
    );

    Future<void> select(String filter, String label) async {
      await tester.tap(_searchSelectFinder(filter));
      await tester.pumpAndSettle();
      await tester.tap(
        find.ancestor(of: find.text(label), matching: find.byType(InkWell)),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
        isTrue,
      );
    }

    await tester.tap(refresh);
    await tester.pumpAndSettle();
    shows('Result a1');
    await press(LogicalKeyboardKey.arrowDown);
    shows('Result a2');
    for (var index = 0; index < 4; index++) {
      await press(LogicalKeyboardKey.arrowDown);
    }
    expect(
      tester
          .widget<SearchResultSurface>(
            find.byKey(const ValueKey('search-more-anime')),
          )
          .selected,
      isTrue,
    );
    await press(LogicalKeyboardKey.arrowDown);
    shows('Result g1');
    expect(
      find
          .descendant(
            of: find.byKey(const ValueKey('search-grouped')),
            matching: find.text('Result g1'),
          )
          .hitTestable(),
      findsOneWidget,
    );
    await press(LogicalKeyboardKey.arrowUp);
    expect(
      tester
          .widget<SearchResultSurface>(
            find.byKey(const ValueKey('search-more-anime')),
          )
          .selected,
      isTrue,
    );

    await select('category', 'Игра');
    await select('source', 'Steam');
    shows('Result g1');
    await press(LogicalKeyboardKey.arrowDown);
    shows('Result g2');
    await tester.tap(refresh);
    await tester.pumpAndSettle();
    shows('Result g1');
    await press(LogicalKeyboardKey.arrowUp);
    shows('Result g2');
    await press(LogicalKeyboardKey.enter);
    expect(opened, 'owned');
    await press(LogicalKeyboardKey.arrowDown);
    await press(LogicalKeyboardKey.enter);
    expect(find.byType(ExternalDetailModal), findsOneWidget);
  });

  testWidgets(
    'inspector retains the pointer target on exit and follows arrow keys',
    (tester) async {
      MediaItem? opened;
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        _buildSubject(
          initialExternal: false,
          initialQuery: 'Shortlist',
          onOpenLibraryItem: (item) => opened = item,
          adapter: _FakeSearchAdapter(
            groups: [
              _libraryItem('group', 'Shortlist Collection', isGroup: true),
            ],
            librarySearchResults: [
              {
                ..._libraryItem('entry', 'Shortlist Entry'),
                'searchSynopsis': 'The preview synopsis.',
              },
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final inspector = find.byKey(const ValueKey('omni-search-inspector'));
      final entry = find.byKey(const ValueKey('library-search-entry'));
      final group = find.byKey(const ValueKey('library-search-group'));
      Finder inPreview(Finder child) =>
          find.descendant(of: inspector, matching: child);
      expect(inPreview(find.text('Shortlist Collection')), findsOneWidget);
      expect(inPreview(find.byIcon(LucideIcons.layers)), findsOneWidget);

      final before = tester.getRect(entry);
      Finder inEntry(Finder child) =>
          find.descendant(of: entry, matching: child).first;
      final surface = inEntry(find.byType(Material));
      final ink = inEntry(find.byType(InkWell));
      final hover = tester.widget<InkWell>(ink).hoverColor!;
      expect(hover.a, lessThan(1));
      expect(tester.widget<Material>(surface).color!.a, 0);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(entry));
      await tester.pump();
      await tester.pump(Workspace.quick ~/ 2);
      final mid = tester.widget<Material>(surface).color!;
      expect(mid.a, greaterThan(0));
      expect(mid.a, lessThan(1));
      expect(tester.widget<InkWell>(ink).hoverColor, hover);
      expect(tester.getRect(entry), before);
      await tester.pumpAndSettle();
      expect(inPreview(find.text('Shortlist Entry')), findsOneWidget);
      expect(inPreview(find.text('The preview synopsis.')), findsOneWidget);
      final poster = inPreview(find.byType(TsundokuImage));
      expect(tester.getSize(poster), const Size(180, 260));
      expect(tester.widget<TsundokuImage>(poster).blurred, isTrue);

      await mouse.moveTo(tester.getCenter(inspector));
      await tester.pumpAndSettle();
      expect(inPreview(find.text('Shortlist Entry')), findsOneWidget);
      final scroll = tester.state<ScrollableState>(
        inPreview(find.byType(Scrollable)),
      );
      expect(scroll.position.pixels, 0);
      await tester.drag(inspector, const Offset(0, -120));
      await tester.pumpAndSettle();
      expect(scroll.position.pixels, greaterThan(0));
      expect(tester.getRect(entry), before);
      expect(inPreview(find.text('Shortlist Entry')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(inPreview(find.text('Shortlist Collection')), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      final material = tester.widget<Material>(surface);
      final border = material.shape! as RoundedRectangleBorder;
      final theme = TsundokuTheme.of(tester.element(entry));
      expect(material.color, theme.roles.selected);
      expect(border.side, BorderSide.none);
      expect(
        find.descendant(
          of: entry,
          matching: find.byIcon(LucideIcons.cornerDownLeft),
        ),
        findsOneWidget,
      );
      await mouse.moveTo(tester.getCenter(group));
      await tester.pumpAndSettle();
      expect(inPreview(find.text('Shortlist Collection')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(inPreview(find.text('Shortlist Entry')), findsOneWidget);

      tester.view.physicalSize = const Size(1000, 900);
      await tester.pumpAndSettle();
      expect(inspector, findsNothing);
      await mouse.moveTo(tester.getCenter(group));
      await tester.pumpAndSettle();
      await mouse.moveTo(Offset.zero);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(opened?.id, 'group');
      await mouse.removePointer();
    },
  );

  testWidgets('refresh bypasses the cache on the first external search', (
    tester,
  ) async {
    final adapter = _FakeSearchAdapter(
      librarySearchResults: [
        {..._libraryItem('match', 'Unsouled'), 'externalSource': 'anilist'},
      ],
    );
    await tester.pumpWidget(
      _buildSubject(initialExternal: false, adapter: adapter),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '/mg-anilist Unsouled');
    await tester.pumpAndSettle();
    expect(adapter.requests, isEmpty);

    final refresh = find.byTooltip('Принудительно обновить (без кэша)');
    expect(
      find.descendant(
        of: refresh,
        matching: find.byIcon(LucideIcons.refreshCw),
      ),
      findsOneWidget,
    );
    for (var attempt = 0; attempt < 2; attempt++) {
      await tester.tap(refresh);
      await tester.pumpAndSettle();
    }

    final requests = adapter.requests.where(
      (r) => r.path == '/api/external/search',
    );
    expect(requests, hasLength(2));
    for (final request in requests) {
      expect(request.queryParameters, {
        'type': 'manga',
        'source': 'anilist',
        'query': 'Unsouled',
        'refresh': 'true',
      });
    }
  });

  testWidgets(
    'a local match holds external requests until the action is pressed',
    (tester) async {
      final adapter = _FakeSearchAdapter(
        librarySearchResults: [_libraryItem('match', 'Unsouled')],
      );
      await tester.pumpWidget(
        _buildSubject(
          initialExternal: false,
          initialType: 'manga',
          adapter: adapter,
          debounceMs: 500,
        ),
      );
      await tester.pumpAndSettle();
      final modal = tester.state<SearchModalState>(find.byType(SearchModal));
      await tester.enterText(find.byType(TextField), 'Unsouled');
      await tester.pump();
      expect(
        find.byKey(const ValueKey('library-search-match')),
        findsOneWidget,
      );
      final action = find.text('Искать «Unsouled» во внешних источниках');
      expect(action, findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(adapter.requests, isEmpty);
      await tester.tap(action);
      await tester.pumpAndSettle();
      final external = adapter.requests
          .where((r) => r.path == '/api/external/search')
          .single;
      expect(external.queryParameters, {'type': 'manga', 'query': 'Unsouled'});
      expect(adapter.requests.where((r) => r.path == '/api/media'), isEmpty);
      expect(
        tester.state<SearchModalState>(find.byType(SearchModal)),
        same(modal),
      );
      await tester.tap(find.text('Вернуться к поиску в медиатеке'));
      await tester.pumpAndSettle();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(
        adapter.requests.where((r) => r.path == '/api/external/search'),
        hasLength(2),
      );
    },
  );

  for (final (input, source) in [
    (r'\gm-steam Hollow', 'steam'),
    ('Hollow /game', null),
    (r'Hollow \gm-steam', 'steam'),
  ]) {
    testWidgets('a confirmed miss searches with the command in $input', (
      tester,
    ) async {
      final adapter = _FakeSearchAdapter();
      await tester.pumpWidget(
        _buildSubject(
          initialExternal: false,
          adapter: adapter,
          debounceMs: 500,
        ),
      );
      await tester.pumpAndSettle();
      final field = find.byType(TextField);
      await tester.enterText(field, input);
      await tester.pump(const Duration(milliseconds: 499));
      expect(adapter.requests, isEmpty);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pumpAndSettle();
      final external = adapter.requests
          .where((r) => r.path == '/api/external/search')
          .single;
      expect(external.queryParameters, {
        'type': 'game',
        'source': ?source,
        'query': 'Hollow',
      });
      expect(_searchSelect(tester, 'category').value, 'game');
      expect(_searchSelect(tester, 'source').value, source ?? '');
      expect(tester.widget<TextField>(field).controller!.text, 'Hollow');
    });
  }

  testWidgets('autocomplete replaces only the command at the caret', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildSubject(initialExternal: false, autoExternal: false),
    );
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    await tester.enterText(field, 'Hollow /gm- Knight');
    final controller = tester.widget<TextField>(field).controller!;
    controller.selection = const TextSelection.collapsed(offset: 11);
    await tester.pumpAndSettle();

    await tester.tap(find.text('/gm-steam'));
    await tester.pumpAndSettle();
    expect(controller.text, 'Hollow Knight');
    expect(_searchSelect(tester, 'category').value, 'game');
    expect(_searchSelect(tester, 'source').value, 'steam');
  });

  testWidgets('repeated searches forward escaped text literally', (
    tester,
  ) async {
    final adapter = _FakeSearchAdapter();
    await tester.pumpWidget(
      _buildSubject(
        initialExternal: false,
        autoExternal: false,
        adapter: adapter,
      ),
    );
    await tester.pumpAndSettle();
    final field = find.byType(TextField);
    await tester.enterText(field, '//game Fate/stay night /an');
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(field).controller!.text,
      '//game Fate/stay night',
    );
    expect(find.byKey(const ValueKey('omni-search-commands')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('omni-search-external-action')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('omni-external-trigger')));
    await tester.pumpAndSettle();
    final requests = adapter.requests.where(
      (r) => r.path == '/api/external/search',
    );
    expect(requests, hasLength(2));
    for (final request in requests) {
      expect(request.queryParameters['type'], 'anime');
      expect(request.queryParameters['query'], '/game Fate/stay night');
    }
  });

  testWidgets(
    'an unconfirmed miss or disabled automatic search makes no requests',
    (tester) async {
      for (final (ready, auto) in [(false, true), (true, false)]) {
        final adapter = _FakeSearchAdapter();
        await tester.pumpWidget(
          _buildSubject(
            initialExternal: false,
            adapter: adapter,
            libraryReady: ready,
            autoExternal: auto,
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '/game Hollow');
        await tester.pump(const Duration(seconds: 1));
        expect(adapter.requests, isEmpty);
        expect(
          find.byKey(const ValueKey('omni-search-external-action')),
          findsOneWidget,
        );
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );

  testWidgets(
    'Omni Search reuses Settings matches and isolates the /set scope',
    (tester) async {
      final adapter = _FakeSearchAdapter();
      String? opened;
      await tester.pumpWidget(
        _buildSubject(
          initialExternal: false,
          adapter: adapter,
          onOpenSettings: (tab) => opened = tab,
          appSections: {'history': 'История'},
        ),
      );
      await tester.pumpAndSettle();
      final field = find.byType(TextField);
      await tester.enterText(field, 'История');
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.byKey(const ValueKey('omni-section-history')),
        findsOneWidget,
      );
      expect(adapter.requests, isEmpty);
      await tester.enterText(field, '/set темп чтения');
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Только настройки'), findsOneWidget);
      final reading = find.text('Темп чтения · Общие');
      expect(reading, findsOneWidget);
      expect(
        find.byKey(const ValueKey('omni-search-external-action')),
        findsNothing,
      );
      expect(adapter.requests, isEmpty);
      await tester.tap(reading);
      expect(opened, 'reading');
    },
  );

  group('external result identity', () {
    const hit = {
      'externalId': '123',
      'externalSource': 'rawg',
      'type': 'game',
      'title': 'Elden Ring',
      'releaseYear': 2022,
    };
    final owned = {
      ..._libraryItem('owned', 'Other name'),
      'type': 'game',
      'externalSource': 'RAWG',
      'externalId': '123',
      'releaseYear': 2022,
      'searchTitles': ['Elden Ring'],
    };

    for (final (label, items) in [
      ('same title across categories', [_libraryItem('other', 'Elden Ring')]),
      (
        'remake',
        [
          {
            ...owned,
            'externalId': '888',
            'title': 'Elden Ring',
            'releaseYear': 2025,
          },
        ],
      ),
      (
        'conflicting years',
        [
          {...owned, 'releaseYear': 2025},
        ],
      ),
      (
        'reused title with a different id',
        [
          {...owned, 'externalId': '888', 'title': 'Elden Ring'},
        ],
      ),
      (
        'same id from another source',
        [
          {...owned, 'externalSource': 'steam'},
        ],
      ),
      (
        'unknown source',
        [
          {...owned, 'externalSource': null},
        ],
      ),
      (
        'missing identifier',
        [
          {...owned, 'externalId': null, 'title': 'Elden Ring'},
        ],
      ),
      (
        'ambiguous identity',
        [
          owned,
          {...owned, 'id': 'second'},
        ],
      ),
    ]) {
      testWidgets('$label is not proof of ownership', (tester) async {
        final adapter = _FakeSearchAdapter(
          searchResults: [hit],
          librarySearchResults: items,
        );
        await tester.pumpWidget(
          _buildSubject(
            adapter: adapter,
            initialQuery: 'Elden',
            initialType: 'game',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byIcon(LucideIcons.check), findsNothing);
        expect(find.byIcon(LucideIcons.plus), findsOneWidget);
      });
    }

    for (final (label, item) in [
      ('primary source with alternative title', owned),
      (
        'linked source',
        {
          ...owned,
          'externalId': '567',
          'externalSource': 'steam',
          'searchLinks': [
            {'source': 'steam', 'externalId': '567'},
            {'source': 'rawg', 'externalId': '123'},
          ],
        },
      ),
    ]) {
      testWidgets('Added opens $label without a mutation', (tester) async {
        String? opened;
        final adapter = _FakeSearchAdapter(
          searchResults: [hit],
          librarySearchResults: [item],
        );
        await tester.pumpWidget(
          _buildSubject(
            adapter: adapter,
            initialQuery: 'Elden',
            initialType: 'game',
            onNavigateToMedia: (id) => opened = id,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(LucideIcons.check));
        await tester.pumpAndSettle();
        expect(adapter.requests.map((r) => r.method), everyElement('GET'));
        expect(opened, 'owned');
      });
    }

    testWidgets('rechecks identity after edits, rebinds and deletion', (
      tester,
    ) async {
      String? opened;
      final adapter = _FakeSearchAdapter(
        searchResults: [hit],
        librarySearchResults: [owned],
      );
      await tester.pumpWidget(
        _buildSubject(
          adapter: adapter,
          initialQuery: 'Elden',
          initialType: 'game',
          onNavigateToMedia: (id) => opened = id,
        ),
      );
      await tester.pumpAndSettle();
      final library = _library(tester);
      final check = find.byIcon(LucideIcons.check);
      library.replace([
        {...owned, 'title': 'Edited'},
      ]);
      await tester.pumpAndSettle();
      expect(check, findsOneWidget);
      final previous = tester.widget<IconButton>(
        find.ancestor(of: check, matching: find.byType(IconButton)),
      );
      library.replace([
        {...owned, 'externalId': '456'},
      ]);
      await tester.pumpAndSettle();
      expect(check, findsNothing);
      library.replace([
        {...owned, 'id': 'new'},
      ]);
      await tester.pumpAndSettle();
      expect(check, findsOneWidget);
      library.replace([]);
      await tester.pumpAndSettle();
      expect(check, findsNothing);
      previous.onPressed!();
      await tester.pumpAndSettle();
      expect(opened, isNull);
      expect(adapter.requests.map((r) => r.method), everyElement('GET'));
    });

    testWidgets('temporary Added state is scoped to the provider', (
      tester,
    ) async {
      final adapter = _FakeSearchAdapter(
        searchResults: [
          hit,
          {...hit, 'externalSource': 'steam'},
        ],
      );
      await tester.pumpWidget(
        _buildSubject(
          adapter: adapter,
          initialQuery: 'Elden',
          initialType: 'game',
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(LucideIcons.plus).first);
      await tester.pumpAndSettle();
      expect(find.byIcon(LucideIcons.check), findsOneWidget);
      expect(find.byIcon(LucideIcons.plus), findsOneWidget);
      _library(tester).replace([]);
      await tester.pumpAndSettle();
      expect(find.byIcon(LucideIcons.check), findsNothing);
      expect(find.byIcon(LucideIcons.plus), findsNWidgets(2));
    });
  });

  testWidgets('clicking Add creates media and shows Added button', (
    tester,
  ) async {
    MediaItem? addedMedia;

    final adapter = _FakeSearchAdapter(
      searchResults: [
        {
          'id': 'hit-1',
          'externalId': '123',
          'title': 'Elden Ring',
          'type': 'game',
          'externalSource': 'rawg',
          'rating': 9.5,
        },
      ],
    );

    await tester.pumpWidget(
      _buildSubject(
        adapter: adapter,
        initialQuery: 'Elden',
        initialType: 'game',
        onMediaAdded: (m) => addedMedia = m,
        debounceMs: 10,
      ),
    );
    await tester.pumpAndSettle();

    final addButton = find.byIcon(LucideIcons.plus);
    expect(addButton, findsOneWidget);

    await tester.tap(addButton);
    await tester.pumpAndSettle();

    expect(addedMedia, isNotNull);
    expect(addedMedia!.title, 'Elden Ring');
    expect(find.byIcon(LucideIcons.check), findsOneWidget);
    expect(find.byIcon(LucideIcons.arrowRight), findsOneWidget);
  });

  testWidgets('detects URL and displays link badge', (tester) async {
    await tester.pumpWidget(
      _buildSubject(
        initialQuery: 'https://myanimelist.net/anime/1/Cowboy_Bebop',
        debounceMs: 10,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ссылка'), findsOneWidget);
  });

  testWidgets('source-less manga retains its target after hydration', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final details = Completer<Map<String, dynamic>>();
    final adapter = _FakeSearchAdapter(
      searchResults: [
        {
          'externalId': 'shared',
          'type': 'manga',
          'title': 'Story A',
          'author': 'Writer A',
          'chapters': 10,
          'volumes': 1,
        },
        {'externalId': 'shared', 'type': 'manga', 'title': 'Story B'},
      ],
    )..pendingDetails['shared'] = details;
    await tester.pumpWidget(
      _buildSubject(
        adapter: adapter,
        initialQuery: 'Story',
        initialType: 'manga',
        debounceMs: 10,
      ),
    );
    await tester.pumpAndSettle();
    final list = find.byKey(const ValueKey('search-cat-manga'));
    final inspector = find.byKey(const ValueKey('omni-search-inspector'));
    final second = find.descendant(of: list, matching: find.text('Story B'));
    final preview = find.descendant(
      of: inspector,
      matching: find.text('Story B'),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(second));
    await tester.pump();
    await mouse.moveTo(tester.getCenter(inspector));
    await tester.pumpAndSettle();
    expect(preview, findsOneWidget);
    details.complete({
      'externalId': 'shared',
      'type': 'manga',
      'title': 'Story B',
      'author': 'Writer B',
      'chapters': 20,
      'volumes': 2,
    });
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: list, matching: find.text('Writer B')),
      findsOneWidget,
    );
    expect(preview, findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: inspector, matching: find.text('Story A')),
      findsOneWidget,
    );
    await mouse.removePointer();
  });

  testWidgets('search hydrates incomplete manga results without a hover', (
    tester,
  ) async {
    final adapter = _FakeSearchAdapter(
      searchResults: [
        {
          'id': 'hit-manga-1',
          'externalId': '3829',
          'title': 'Noragami: Stray God',
          'type': 'manga',
          'externalSource': 'anilist',
          'chapters': null,
          'volumes': null,
          'author': null,
        },
        {
          'id': 'hit-manga-2',
          'externalId': '1111',
          'title': 'Noragami: Stray Stories',
          'type': 'manga',
          'externalSource': 'anilist',
          'chapters': null,
          'volumes': null,
          'author': null,
        },
      ],
    );

    await tester.pumpWidget(
      _buildSubject(
        adapter: adapter,
        initialQuery: 'Noragami',
        initialType: 'manga',
        debounceMs: 10,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Noragami: Stray God'), findsOneWidget);
    expect(find.text('Noragami: Stray Stories'), findsOneWidget);

    final detailRequests = adapter.requests
        .where((r) => r.path.contains('/api/external/details'))
        .toList();
    expect(
      detailRequests.map((r) => r.queryParameters['id']),
      unorderedEquals(['3829', '1111']),
    );
  });

  testWidgets(
    'hovering over result card triggers prefetch after 250ms delay, cancelling on exit',
    (tester) async {
      final adapter = _FakeSearchAdapter(
        searchResults: [
          {
            'id': 'hit-manga-1',
            'externalId': '3829',
            'title': 'Noragami Stray God',
            'type': 'manga',
            'externalSource': 'anilist',
            'chapters': 109,
            'volumes': 27,
            'author': 'Adachitoka',
          },
        ],
      );

      await tester.pumpWidget(
        _buildSubject(
          adapter: adapter,
          initialQuery: 'Noragami',
          initialType: 'manga',
          debounceMs: 10,
        ),
      );
      await tester.pumpAndSettle();

      final cardFinder = find.text('Noragami Stray God');
      expect(cardFinder, findsOneWidget);

      // Initial state: 0 details requests
      expect(
        adapter.requests.where((r) => r.path.contains('/api/external/details')),
        isEmpty,
      );

      // Hover over the card
      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await gesture.addPointer(location: Offset.zero);
      addTearDown(gesture.removePointer);

      await gesture.moveTo(tester.getCenter(cardFinder));
      await tester.pump();

      // After 100ms (less than 250ms hover intent), still 0 requests
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        adapter.requests.where((r) => r.path.contains('/api/external/details')),
        isEmpty,
      );

      // Move away before 250ms completes -> cancelled
      await gesture.moveTo(const Offset(0, 0));
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        adapter.requests.where((r) => r.path.contains('/api/external/details')),
        isEmpty,
      );

      // Now hover and wait full 250ms -> triggers prefetch
      await gesture.moveTo(tester.getCenter(cardFinder));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      final detailRequests = adapter.requests
          .where((r) => r.path.contains('/api/external/details'))
          .toList();
      expect(detailRequests, hasLength(1));
      expect(detailRequests.first.queryParameters['id'], '3829');
    },
  );
}
