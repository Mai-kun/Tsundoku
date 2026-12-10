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
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/search/search_command_field.dart';
import 'package:tsundoku_flutter/shared/search/search_commands.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_image.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';

class _FakeSearchAdapter implements HttpClientAdapter {
  final List<Map<String, dynamic>> searchResults;
  final List<Map<String, dynamic>> librarySearchResults;
  final List<Map<String, dynamic>> groups;
  final List<Map<String, dynamic>> recent;
  final List<RequestOptions> requests = [];

  _FakeSearchAdapter({
    this.searchResults = const [],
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
      return _jsonResponse([
        {
          'id': 'anilist',
          'name': 'AniList',
          'isEnabled': true,
          'mediaTypes': ['anime', 'manga'],
        },
        {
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
      return _jsonResponse(searchResults);
    }

    if (path.contains('/api/external/details')) {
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
  bool isOpen = true,
  bool quickSearch = false,
  String initialType = 'all',
  String initialQuery = '',
  _FakeSearchAdapter? adapter,
  void Function(MediaItem)? onMediaAdded,
  void Function(String)? onMediaRemoved,
  void Function(String)? onNavigateToMedia,
  ValueChanged<MediaItem>? onOpenLibraryItem,
  ValueChanged<SearchCommand>? onOpenExternalSearch,
  VoidCallback? onClose,
  VoidCallback? onSearchCommandSettings,
  Map<String, String>? aliases,
  int debounceMs = 50,
}) {
  final dio = Dio();
  dio.httpClientAdapter = adapter ?? _FakeSearchAdapter();
  final api = TsundokuApi(dio);

  return ProviderScope(
    overrides: [
      apiClientProvider.overrideWithValue(api),
      if (aliases != null) searchAliasesProvider.overrideWithValue(aliases),
    ],
    child: MaterialApp(
      theme: buildTsundokuTheme(),
      home: Scaffold(
        body: SearchModal(
          isOpen: isOpen,
          quickSearch: quickSearch,
          initialType: initialType,
          initialQuery: initialQuery,
          onClose: onClose ?? () {},
          onMediaAdded: onMediaAdded ?? (_) {},
          onMediaRemoved: onMediaRemoved,
          onNavigateToMedia: onNavigateToMedia,
          onOpenLibraryItem: onOpenLibraryItem,
          onOpenExternalSearch: onOpenExternalSearch,
          onSearchCommandSettings: onSearchCommandSettings,
          debounceMs: debounceMs,
        ),
      ),
    ),
  );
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
  if (!isGroup) 'matchedAlternativeTitle': 'Cradle One',
};

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('hides when isOpen is false', (tester) async {
    await tester.pumpWidget(_buildSubject(isOpen: false));
    await tester.pumpAndSettle();

    expect(find.text('Поиск тайтлов'), findsNothing);
  });

  testWidgets('Add Media labels a group member and opens the child ID', (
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
        initialType: 'book',
        initialQuery: 'Cradle',
        onNavigateToMedia: (id) => opened = id,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('В группе «Cradle»'), findsOneWidget);
    await tester.tap(find.text('Cradle, volume 1'));
    expect(opened, '0e926cb5-7df0-44aa-a885-a6eae9c8b32e');
    final request = adapter.requests.singleWhere(
      (call) =>
          call.path == '/api/media' &&
          call.queryParameters['search'] == 'Cradle',
    );
    expect(request.queryParameters['includeGroupMembers'], isTrue);
  });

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
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('search-category-filter')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('search-source-filter')),
        findsOneWidget,
      );
      final requests = adapter.requests.where(
        (request) => request.path == '/api/external/search',
      );
      expect(requests.single.queryParameters, {
        'type': 'manga',
        'source': 'anilist',
        'query': 'villain',
      });

      await tester.tap(find.byTooltip('Убрать фильтр «AniList»'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('search-category-filter')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('search-source-filter')), findsNothing);
      expect(requests.last.queryParameters, {
        'type': 'manga',
        'query': 'villain',
      });
    },
  );

  testWidgets('Quick Search fits inline slash commands above the footer', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SearchCommand? external;
    var openedSettings = false;
    await tester.pumpWidget(
      _buildSubject(
        quickSearch: true,
        onOpenExternalSearch: (command) => external = command,
        onSearchCommandSettings: () => openedSettings = true,
      ),
    );
    await tester.pumpAndSettle();

    final palette = find.byKey(const ValueKey('quick-search-palette'));
    expect(tester.getSize(palette), const Size(720, 600));
    final field = find.byType(SearchCommandField);
    final hint = find.descendant(
      of: field,
      matching: find.byTooltip('Команды поиска'),
    );
    expect(find.descendant(of: hint, matching: find.text('/')), findsOneWidget);
    await tester.tap(hint);
    await tester.pumpAndSettle();
    final commands = find.byKey(const ValueKey('quick-search-commands'));
    final footer = find.text('Поиск во внешних источниках');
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
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('search-source-filter')), findsOneWidget);
    await tester.tap(footer);
    expect(external?.mediaType, 'anime');
    expect(external?.source, 'animelib');
  });

  testWidgets(
    'Quick Search shows rich group and child rows and activates with Enter',
    (tester) async {
      MediaItem? opened;
      final adapter = _FakeSearchAdapter(
        groups: [_libraryItem('saga', 'Cradle', isGroup: true)],
        librarySearchResults: [_libraryItem('first', 'Unsouled')],
      );
      await tester.pumpWidget(
        _buildSubject(
          quickSearch: true,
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
      expect(tester.getSize(child).height, 68);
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
      expect(inRow(child, find.text('Завершено')), findsOneWidget);
      expect(inRow(child, find.text('9')), findsOneWidget);
      expect(inRow(child, find.byIcon(LucideIcons.star)), findsOneWidget);
      final cover = inRow(child, find.byType(TsundokuImage));
      expect(tester.getSize(cover), const Size(36, 50));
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
      MediaItem? opened;
      final adapter = _FakeSearchAdapter(
        recent: [
          for (var i = 0; i < 6; i++) _libraryItem('recent-$i', 'Recent $i'),
        ],
        librarySearchResults: [
          for (var i = 0; i < 15; i++) _libraryItem('$i', 'Result $i'),
        ],
      );
      await tester.pumpWidget(
        _buildSubject(
          quickSearch: true,
          adapter: adapter,
          onOpenLibraryItem: (item) => opened = item,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Недавняя активность'), findsOneWidget);
      expect(find.text('Recent 4'), findsOneWidget);
      expect(find.text('Recent 5'), findsNothing);
      await tester.enterText(find.byType(TextField), 'Result');
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      final last = find.byKey(const ValueKey('library-search-14'));
      expect(last.hitTestable(), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(opened?.id, '14');
    },
  );

  testWidgets('searches external and displays result cards', (tester) async {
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
        },
      ],
    );

    await tester.pumpWidget(_buildSubject(
      adapter: adapter,
      initialQuery: 'Elden',
      initialType: 'game',
      debounceMs: 10,
    ));
    await tester.pumpAndSettle();

    expect(find.text('Elden Ring'), findsOneWidget);
    expect(find.text('A fantasy action-RPG.'), findsOneWidget);
    expect(find.text('rawg'), findsOneWidget);
    expect(find.text('9.5'), findsOneWidget);
  });

  testWidgets('clicking Add creates media and shows Added button',
      (tester) async {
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

    await tester.pumpWidget(_buildSubject(
      adapter: adapter,
      initialQuery: 'Elden',
      initialType: 'game',
      onMediaAdded: (m) => addedMedia = m,
      debounceMs: 10,
    ));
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
    await tester.pumpWidget(_buildSubject(
      initialQuery: 'https://myanimelist.net/anime/1/Cowboy_Bebop',
      debounceMs: 10,
    ));
    await tester.pumpAndSettle();

    expect(find.text('Ссылка'), findsOneWidget);
  });

  testWidgets('search hydrates incomplete manga results without a hover',
      (tester) async {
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

    await tester.pumpWidget(_buildSubject(
      adapter: adapter,
      initialQuery: 'Noragami',
      initialType: 'manga',
      debounceMs: 10,
    ));
    await tester.pumpAndSettle();

    expect(find.text('Noragami: Stray God'), findsOneWidget);
    expect(find.text('Noragami: Stray Stories'), findsOneWidget);

    final detailRequests = adapter.requests
        .where((r) => r.path.contains('/api/external/details'))
        .toList();
    expect(detailRequests.map((r) => r.queryParameters['id']),
        unorderedEquals(['3829', '1111']));
  });

  testWidgets('hovering over result card triggers prefetch after 250ms delay, cancelling on exit',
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

    await tester.pumpWidget(_buildSubject(
      adapter: adapter,
      initialQuery: 'Noragami',
      initialType: 'manga',
      debounceMs: 10,
    ));
    await tester.pumpAndSettle();

    final cardFinder = find.text('Noragami Stray God');
    expect(cardFinder, findsOneWidget);

    // Initial state: 0 details requests
    expect(
        adapter.requests
            .where((r) => r.path.contains('/api/external/details')),
        isEmpty);

    // Hover over the card
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);

    await gesture.moveTo(tester.getCenter(cardFinder));
    await tester.pump();

    // After 100ms (less than 250ms hover intent), still 0 requests
    await tester.pump(const Duration(milliseconds: 100));
    expect(
        adapter.requests
            .where((r) => r.path.contains('/api/external/details')),
        isEmpty);

    // Move away before 250ms completes -> cancelled
    await gesture.moveTo(const Offset(0, 0));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
        adapter.requests
            .where((r) => r.path.contains('/api/external/details')),
        isEmpty);

    // Now hover and wait full 250ms -> triggers prefetch
    await gesture.moveTo(tester.getCenter(cardFinder));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    final detailRequests = adapter.requests
        .where((r) => r.path.contains('/api/external/details'))
        .toList();
    expect(detailRequests, hasLength(1));
    expect(detailRequests.first.queryParameters['id'], '3829');
  });
}
