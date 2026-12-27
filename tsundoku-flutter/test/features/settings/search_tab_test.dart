import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/features/settings/tabs/search_tab.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart' as app;
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/ui/popover_menu.dart';

class _CapturingAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  final pending = <String, Completer<ResponseBody>>{};
  final bool firstEnabled;
  final String firstName;
  final bool includeOfflineInPriority;
  final List<Map<String, dynamic>> offlineDatabases;

  List<dynamic> categoryOrder = [
    'anime',
    'manga',
    'movie',
    'tvshow',
    'game',
    'book',
  ];
  final savedPriorities = <String, dynamic>{};

  _CapturingAdapter({
    this.firstEnabled = true,
    this.firstName = 'Shikimori',
    this.includeOfflineInPriority = false,
    this.offlineDatabases = const [],
  });

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final path = options.path;
    if (pending['${options.method} $path'] case final response?) {
      return response.future;
    }

    if (path.contains('/api/settings/category-order')) {
      if (options.method == 'PUT') {
        final body = options.data is List
            ? options.data as List
            : jsonDecode(options.data.toString()) as List;
        categoryOrder = List.of(body);
        return ResponseBody.fromString(
          jsonEncode(body),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      }
      return ResponseBody.fromString(
        jsonEncode(categoryOrder),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path.contains('/api/settings/navigation-categories')) {
      if (options.method == 'PUT') {
        final body = options.data is Map
            ? options.data as Map
            : jsonDecode(options.data.toString()) as Map;
        final list = body['categories'] as List? ?? [];
        return ResponseBody.fromString(
          jsonEncode(list),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      }
      return ResponseBody.fromString(
        jsonEncode([
          {
            'id': 'light-novels',
            'label': 'Ранобэ',
            'icon': 'sparkle',
            'parentType': 'Book',
            'matchKind': 'format',
            'matchValue': 'light_novel',
          },
        ]),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path == '/api/settings/unified' && options.method == 'PATCH') {
      final priorities =
          (options.data as Map)['sourcesAndSearch']?['sourcePriorities'];
      if (priorities is Map) savedPriorities.addAll(priorities.cast());
      return ResponseBody.fromString(
        jsonEncode(options.data),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path.contains('/api/settings/source-priority')) {
      return ResponseBody.fromString(
        jsonEncode({
          'anime': includeOfflineInPriority
              ? ['shikimori', 'offline', 'anilist', 'mal']
              : ['shikimori', 'anilist', 'mal'],
          'manga': ['mangalib', 'anilist'],
          ...savedPriorities,
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path.contains('/api/settings/offline-databases')) {
      return ResponseBody.fromString(
        jsonEncode({
          'databases': offlineDatabases,
          'totalIndexedTitles': offlineDatabases.isEmpty ? 0 : 1200,
          'offlineDirectoryPath': '/data/offline',
          'pendingDumps': <String>[],
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path.contains('/api/settings/offline-mode')) {
      return ResponseBody.fromString(
        jsonEncode({
          'offlineMode': false,
          'hasDatabases': offlineDatabases.isNotEmpty,
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path.contains('/api/settings/sources')) {
      return ResponseBody.fromString(
        jsonEncode([
          {
            'id': 'shikimori',
            'name': firstName,
            'description': '',
            'mediaTypes': ['anime'],
            'requiresApiKey': false,
            'optionalApiKey': false,
            'isConfigured': true,
            'hasKey': false,
            'maskedKey': null,
            'isEnabled': firstEnabled,
            'isScraper': false,
            'isProxied': false,
          },
          {
            'id': 'anilist',
            'name': 'AniList',
            'description': '',
            'mediaTypes': ['anime', 'manga'],
            'requiresApiKey': false,
            'optionalApiKey': false,
            'isConfigured': true,
            'hasKey': false,
            'maskedKey': null,
            'isEnabled': true,
            'isScraper': false,
            'isProxied': false,
          },
          {
            'id': 'mal',
            'name': 'MyAnimeList',
            'description': '',
            'mediaTypes': ['anime'],
            'requiresApiKey': false,
            'optionalApiKey': false,
            'isConfigured': true,
            'hasKey': false,
            'maskedKey': null,
            'isEnabled': true,
            'isScraper': false,
            'isProxied': false,
          },
          {
            'id': 'mangalib',
            'name': 'MangaLib',
            'description': '',
            'mediaTypes': ['manga'],
            'requiresApiKey': false,
            'optionalApiKey': false,
            'isConfigured': true,
            'hasKey': false,
            'maskedKey': null,
            'isEnabled': true,
            'isScraper': true,
            'isProxied': false,
          },
        ]),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    return ResponseBody.fromString(
      '{}',
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Widget _buildSubject({_CapturingAdapter? adapter}) {
  final dio = Dio()..httpClientAdapter = adapter ?? _CapturingAdapter();
  return ProviderScope(
    overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
    child: MaterialApp(
      theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
      home: const Scaffold(body: SearchTab()),
    ),
  );
}

void main() {
  for (final section in ['source-priority', 'navigation-categories']) {
    testWidgets('retry $section without changing saved settings', (
      tester,
    ) async {
      final t = app.translationsFor(app.Locale.ru);
      final path = '/api/settings/$section';
      final adapter = _CapturingAdapter();
      adapter.pending['GET $path'] = Completer<ResponseBody>()
        ..complete(
          ResponseBody.fromString(
            '{"detail":"fixture unavailable"}',
            503,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          ),
        );
      await tester.binding.setSurfaceSize(const Size(1440, 3200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();
      final restored = section == 'source-priority'
          ? find.byKey(const ValueKey('prio-anime-shikimori'))
          : find.text(t.settingsModal.search.navCategories.customOpen);
      expect(restored, findsNothing);
      adapter.pending.clear();
      final retry = find.text(t.common.retry);
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(retry, findsNothing);
      expect(restored, findsOneWidget);
      expect(adapter.requests.where((r) => r.path == path), hasLength(2));
      expect(adapter.requests.where((r) => r.method != 'GET'), isEmpty);
    });
  }

  testWidgets(
    'custom navigation category cancels then saves selected options',
    (tester) async {
      final t = app.translationsFor(app.Locale.ru);
      final labels = t.settingsModal.search.navCategories;
      final adapter = _CapturingAdapter();
      await tester.binding.setSurfaceSize(const Size(1440, 3200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();
      Future<void> tap(Finder control) async {
        await tester.ensureVisible(control);
        await tester.pumpAndSettle();
        await tester.tap(control);
        await tester.pumpAndSettle();
      }

      Finder select(String id) => find.byWidgetPredicate(
        (w) => w is TsundokuSelect<String> && w.id == id,
      );
      final open = find.text(labels.customOpen);
      final fields = find.byType(TextField);
      final writes = adapter.requests.where((r) => r.method != 'GET');
      await tap(open);
      expect(fields, findsNWidgets(2));
      await tester.enterText(fields.first, 'Discard');
      await tap(find.text(labels.cancel));
      expect(fields, findsNothing);
      expect(writes, isEmpty);

      await tap(open);
      await tester.enterText(fields.first, 'Local Co-op');
      await tester.enterText(fields.last, 'local');
      await tap(select('promoted-icon'));
      await tap(find.text('gamepad'));
      await tap(select('promoted-parent'));
      await tap(find.text(t.types.game).last);
      expect(find.text(labels.kindGenre), findsOneWidget);
      await tap(select('promoted-kind'));
      await tap(find.text(labels.kindTag));
      await tap(find.text(labels.addBtn));
      expect(fields, findsNothing);
      expect(find.text('Local Co-op'), findsOneWidget);
      expect(find.text('tag: local'), findsOneWidget);
      expect(writes.single.method, 'PUT');
      expect(writes.single.path, '/api/settings/navigation-categories');
      final categories = (writes.single.data as Map)['categories'] as List;
      expect(categories.first['id'], 'light-novels');
      expect(categories.last, {
        'id': 'local-co-op',
        'label': 'Local Co-op',
        'icon': 'gamepad',
        'parentType': 'Game',
        'matchKind': 'tag',
        'matchValue': 'local',
      });
    },
  );

  testWidgets(
    'a failed category order read can be retried before making changes',
    (tester) async {
      final response = Completer<ResponseBody>()
        ..complete(
          ResponseBody.fromString(
            '{"detail":"temporarily unavailable"}',
            500,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          ),
        );
      final adapter = _CapturingAdapter()
        ..pending['GET /api/settings/category-order'] = response;
      await tester.binding.setSurfaceSize(const Size(1440, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      final anime = find.byKey(const ValueKey('cat-anime'));
      expect(anime, findsNothing);
      adapter.pending.remove('GET /api/settings/category-order');
      await tester.tap(find.text('Повторить'));
      await tester.pumpAndSettle();
      expect(anime, findsOneWidget);
    },
  );

  testWidgets(
    'a pending preset is an active sidebar row until its save fails',
    (tester) async {
      final response = Completer<ResponseBody>();
      final adapter = _CapturingAdapter()
        ..pending['PUT /api/settings/navigation-categories'] = response;
      await tester.binding.setSurfaceSize(const Size(1440, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      final comics = find.text('Комиксы');
      final presetButton = find.ancestor(
        of: comics,
        matching: find.byType(OutlinedButton),
      );
      expect(presetButton, findsOneWidget);
      await tester.tap(comics);
      await tester.pump();
      expect(comics, findsOneWidget);
      expect(presetButton, findsNothing);

      response.complete(
        ResponseBody.fromString(
          '{"detail":"denied"}',
          500,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(presetButton, findsOneWidget);
    },
  );

  testWidgets('category order visibly rolls back after a rejected save', (
    tester,
  ) async {
    final response = Completer<ResponseBody>();
    final adapter = _CapturingAdapter()
      ..pending['PUT /api/settings/category-order'] = response;
    await tester.binding.setSurfaceSize(const Size(1440, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    final anime = find.byKey(const ValueKey('cat-anime'));
    final manga = find.byKey(const ValueKey('cat-manga'));
    Future<void> moveAnimeDown() => tester.tap(
      find.descendant(
        of: anime,
        matching: find.byIcon(LucideIcons.chevronDown),
      ),
    );
    await moveAnimeDown();
    await tester.pump();
    expect(tester.getTopLeft(manga).dy, lessThan(tester.getTopLeft(anime).dy));

    response.complete(
      ResponseBody.fromString(
        '{"detail":"denied"}',
        500,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(anime).dy, lessThan(tester.getTopLeft(manga).dy));
  });

  testWidgets('source priority rolls back with offline providers present', (
    tester,
  ) async {
    final response = Completer<ResponseBody>();
    final adapter = _CapturingAdapter(
      includeOfflineInPriority: true,
      offlineDatabases: const [
        {
          'name': 'Anime Offline',
          'fileName': 'anime.db',
          'type': 'anime',
          'totalTitles': 1200,
          'fileSizeBytes': 1024,
          'lastModified': '2026-01-01T00:00:00Z',
          'isActive': true,
        },
      ],
    )..pending['PATCH /api/settings/unified'] = response;
    await tester.binding.setSurfaceSize(const Size(1440, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    final shikimori = find.byKey(const ValueKey('prio-anime-shikimori'));
    final offline = find.byKey(const ValueKey('prio-anime-offline'));
    await tester.tap(
      find.descendant(
        of: shikimori,
        matching: find.byIcon(LucideIcons.chevronDown),
      ),
    );
    await tester.pump();
    expect(
      tester.getTopLeft(offline).dy,
      lessThan(tester.getTopLeft(shikimori).dy),
    );

    response.complete(
      ResponseBody.fromString(
        '{"detail":"denied"}',
        500,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(shikimori).dy,
      lessThan(tester.getTopLeft(offline).dy),
    );
  });

  testWidgets(
    'moving visible providers preserves the position of hidden offline entries',
    (tester) async {
      final adapter = _CapturingAdapter(includeOfflineInPriority: true);
      await tester.binding.setSurfaceSize(const Size(1440, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('prio-anime-shikimori')),
          matching: find.byIcon(LucideIcons.chevronDown),
        ),
      );
      await tester.pumpAndSettle();
      final saved = adapter.requests.singleWhere(
        (request) =>
            request.method == 'PATCH' &&
            request.path.endsWith('/settings/unified'),
      );
      expect(saved.data, {
        'sourcesAndSearch': {
          'sourcePriorities': {
            'anime': ['anilist', 'offline', 'shikimori', 'mal'],
          },
        },
      });
      expect(find.byKey(const ValueKey('prio-manga-mangalib')), findsOneWidget);
    },
  );

  testWidgets(
    'SearchTab renders category order, promoted categories and source priority',
    (tester) async {
      final adapter = _CapturingAdapter();
      await tester.binding.setSurfaceSize(const Size(1440, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      // 1. Category Order
      expect(find.text('Порядок категорий в поиске «Все»'), findsOneWidget);
      expect(find.text('Аниме'), findsWidgets);
      expect(find.text('Манга'), findsWidgets);

      // 2. Promoted Categories
      expect(find.text('Вынесенные категории сайдбара'), findsOneWidget);
      expect(find.text('Комиксы'), findsOneWidget); // Preset button
      expect(find.text('Ранобэ'), findsWidgets); // Active item

      // 3. Source Priority
      expect(find.text('Приоритет источников по типам'), findsOneWidget);
      expect(find.text('Shikimori'), findsOneWidget);
      expect(find.text('AniList'), findsWidgets);
      expect(find.text('Основной'), findsWidgets);
      expect(
        adapter.requests.any((request) => request.path.contains('/offline-')),
        isFalse,
      );
    },
  );

  testWidgets('disabled primary keeps its rank and keyboard reordering', (
    tester,
  ) async {
    final adapter = _CapturingAdapter(firstEnabled: false);
    await tester.binding.setSurfaceSize(const Size(1440, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    final first = find.byKey(const ValueKey('prio-anime-shikimori'));
    final next = find.byKey(const ValueKey('prio-anime-anilist'));
    Finder inRow(Finder row, String value) =>
        find.descendant(of: row, matching: find.text(value));
    expect(inRow(first, 'Основной'), findsOneWidget);
    expect(inRow(first, 'Отключен'), findsOneWidget);
    expect(inRow(first, 'Включен'), findsNothing);
    expect(inRow(next, 'Включен'), findsOneWidget);
    final down = find.descendant(
      of: first,
      matching: find.byIcon(LucideIcons.chevronDown),
    );
    Focus.of(tester.element(down)).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(inRow(first, 'Отключен'), findsOneWidget);
    expect(inRow(first, 'Основной'), findsNothing);
    expect(inRow(next, 'Основной'), findsOneWidget);
    expect(
      tester.getTopLeft(first).dy,
      greaterThan(tester.getTopLeft(next).dy),
    );
    final request = adapter.requests.singleWhere((r) => r.method == 'PATCH');
    expect((request.data as Map)['sourcesAndSearch']['sourcePriorities'], {
      'anime': ['anilist', 'shikimori', 'mal'],
    });
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();
    expect(inRow(first, 'Отключен'), findsOneWidget);
    expect(inRow(next, 'Основной'), findsOneWidget);
    expect(
      tester.getTopLeft(first).dy,
      greaterThan(tester.getTopLeft(next).dy),
    );
  });

  testWidgets('narrow priority groups reflow without hiding availability', (
    tester,
  ) async {
    const name =
        'International Film and Animation Catalogue With Regional Editions';
    final adapter = _CapturingAdapter(firstEnabled: false, firstName: name);
    tester.view.physicalSize = const Size(320, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dio = Dio()..httpClientAdapter = adapter;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
        child: MaterialApp(
          theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: child!,
          ),
          home: const Scaffold(
            body: SearchTab(section: SearchTabSection.order),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final row = find.byKey(const ValueKey('prio-anime-shikimori'));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    final title = find.descendant(of: row, matching: find.text(name));
    expect(title, findsOneWidget);
    final hint = find.ancestor(of: title, matching: find.byType(Tooltip));
    expect(tester.widget<Tooltip>(hint).message, name);
    expect(tester.widget<Text>(title).maxLines, 1);
    final next = find.byKey(const ValueKey('priority-heading-manga'));
    expect(
      tester.getTopLeft(next).dy,
      greaterThan(tester.getBottomLeft(row).dy),
    );
    expect(
      find.descendant(of: row, matching: find.text('Отключен')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: row, matching: find.byType(IconButton)),
      findsNWidgets(2),
    );
  });

  testWidgets('SearchTab moves category down and sends save request', (
    tester,
  ) async {
    final adapter = _CapturingAdapter();
    await tester.binding.setSurfaceSize(const Size(1440, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    // Click move down for the first category (Anime)
    final downButtons = find.byIcon(LucideIcons.chevronDown);
    expect(downButtons, findsWidgets);
    await tester.tap(downButtons.first);
    await tester.pumpAndSettle();

    // Verify PUT request
    final req = adapter.requests.firstWhere(
      (r) =>
          r.path.contains('/api/settings/category-order') && r.method == 'PUT',
    );
    final data = req.data as List;
    expect(data.first, 'manga');
    expect(data[1], 'anime');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();
    final anime = find.byKey(const ValueKey('cat-anime'));
    final manga = find.byKey(const ValueKey('cat-manga'));
    expect(tester.getTopLeft(manga).dy, lessThan(tester.getTopLeft(anime).dy));
  });

  testWidgets('SearchTab adds preset promoted subcategory and deletes it', (
    tester,
  ) async {
    final adapter = _CapturingAdapter();
    await tester.binding.setSurfaceSize(const Size(1440, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    // Tap preset "Комиксы"
    final comicsPreset = find.text('Комиксы');
    expect(comicsPreset, findsOneWidget);
    await tester.tap(comicsPreset);
    await tester.pumpAndSettle();

    // Verify PUT navigation-categories request with comics added
    final putReq = adapter.requests.firstWhere(
      (r) =>
          r.path.contains('/api/settings/navigation-categories') &&
          r.method == 'PUT',
    );
    final data = (putReq.data as Map)['categories'] as List;
    expect(data.any((c) => (c as Map)['id'] == 'comics'), isTrue);

    // Delete "Ранобэ"
    final trashIcons = find.byIcon(LucideIcons.trash2);
    expect(trashIcons, findsWidgets);
    await tester.tap(trashIcons.first);
    await tester.pumpAndSettle();

    // Verify deletion request
    final deletePutReq = adapter.requests.lastWhere(
      (r) =>
          r.path.contains('/api/settings/navigation-categories') &&
          r.method == 'PUT',
    );
    final deleteData = (deletePutReq.data as Map)['categories'] as List;
    expect(deleteData.any((c) => (c as Map)['id'] == 'light-novels'), isFalse);
  });

  testWidgets(
    'SearchTab supports drag-and-drop on category order and source priority with 2-column layout',
    (tester) async {
      final adapter = _CapturingAdapter();
      tester.view.physicalSize = const Size(1440, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      final animeHeader = find.byKey(const ValueKey('priority-heading-anime'));
      final mangaHeader = find.byKey(const ValueKey('priority-heading-manga'));
      expect(tester.widget<Text>(animeHeader).data, 'Аниме');
      expect(tester.widget<Text>(mangaHeader).data, 'Манга');
      expect(animeHeader, findsOneWidget);
      expect(mangaHeader, findsOneWidget);
      expect(
        tester.getTopLeft(animeHeader).dy,
        closeTo(tester.getTopLeft(mangaHeader).dy, 2.0),
      );
      expect(
        tester.getTopLeft(mangaHeader).dx,
        greaterThan(tester.getTopLeft(animeHeader).dx),
      );

      // Drag first category ("Аниме") down below second ("Манга") using grip handle
      final firstGrip = find.byIcon(LucideIcons.gripVertical).first;
      final secondGrip = find.byIcon(LucideIcons.gripVertical).at(1);
      final distance =
          tester.getCenter(secondGrip).dy - tester.getCenter(firstGrip).dy;
      await tester.timedDrag(
        firstGrip,
        Offset(0, distance + 12),
        const Duration(milliseconds: 500),
      );
      await tester.pumpAndSettle();

      final catPut = adapter.requests.lastWhere(
        (r) =>
            r.path.contains('/api/settings/category-order') &&
            r.method == 'PUT',
      );
      final catOrder = catPut.data as List;
      expect(catOrder[0], 'manga');
      expect(catOrder[1], 'anime');

      // Drag first source priority item ("Shikimori") down onto "AniList"
      final shikiCenter = tester.getCenter(find.text('Shikimori'));
      final anilistCenter = tester.getCenter(find.text('AniList').first);
      final touch =
          Theme.of(tester.element(firstGrip)).platform ==
          TargetPlatform.android;
      await tester.timedDrag(
        touch
            ? find.descendant(
                of: find.byKey(const ValueKey('prio-anime-shikimori')),
                matching: find.byIcon(LucideIcons.gripVertical),
              )
            : find.text('Shikimori'),
        Offset(0, (anilistCenter.dy - shikiCenter.dy) + 12),
        const Duration(milliseconds: 300),
      );
      await tester.pumpAndSettle();

      final prioPatch = adapter.requests.lastWhere(
        (r) => r.path.contains('/api/settings/unified') && r.method == 'PATCH',
      );
      final prioMap =
          (prioPatch.data as Map)['sourcesAndSearch']['sourcePriorities']
              as Map;
      expect(prioMap.keys, ['anime']);
      expect((prioMap['anime'] as List)[0], 'anilist');
      expect((prioMap['anime'] as List)[1], 'shikimori');
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.windows,
      TargetPlatform.android,
    }),
  );

  testWidgets(
    'SearchTab hides Offline Database from source priority when no offline databases exist',
    (tester) async {
      final adapter = _CapturingAdapter(
        includeOfflineInPriority: true,
        offlineDatabases: const [],
      );
      await tester.binding.setSurfaceSize(const Size(1440, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      expect(find.text('Shikimori'), findsOneWidget);
      expect(find.text('Offline Database'), findsNothing);
      expect(find.text('offline'), findsNothing);
    },
  );

  testWidgets('SearchTab localizes the offline source when databases exist', (
    tester,
  ) async {
    final adapter = _CapturingAdapter(
      includeOfflineInPriority: true,
      offlineDatabases: const [
        {
          'name': 'Anime Offline',
          'fileName': 'anime.db',
          'type': 'anime',
          'totalTitles': 1200,
          'fileSizeBytes': 1024,
          'lastModified': '2026-01-01T00:00:00Z',
          'isActive': true,
        },
      ],
    );
    await tester.binding.setSurfaceSize(const Size(1440, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    expect(find.text('Офлайн-база'), findsOneWidget);
  });

  testWidgets(
    'SearchTab uses correct Russian pluralization for provider counts (1, 2-4, 5-20)',
    (tester) async {
      final adapter = _CapturingAdapter(
        offlineDatabases: const [
          {
            'name': 'Anime Offline',
            'fileName': 'anime.db',
            'type': 'anime',
            'totalTitles': 1200,
            'fileSizeBytes': 1024,
            'lastModified': '2026-01-01T00:00:00Z',
            'isActive': true,
          },
        ],
      );
      // Override source priority to have 5 and 6 items
      final dio = Dio();
      dio.httpClientAdapter = _FiveSixPriorityAdapter(adapter);

      await tester.binding.setSurfaceSize(const Size(1440, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
          child: MaterialApp(
            theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
            home: const Scaffold(body: SearchTab()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('· 5 источников'), findsOneWidget);
      expect(find.text('· 6 источников'), findsOneWidget);
      expect(find.text('· 5 источника'), findsNothing);
      expect(find.text('· 6 источника'), findsNothing);
    },
  );
}

class _FiveSixPriorityAdapter implements HttpClientAdapter {
  final _CapturingAdapter _inner;
  _FiveSixPriorityAdapter(this._inner);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.path.contains('/api/settings/source-priority') &&
        options.method == 'GET') {
      return ResponseBody.fromString(
        jsonEncode({
          'anime': ['shikimori', 'anilist', 'mal', 'simkl', 'offline'],
          'manga': [
            'mangalib',
            'anilist',
            'mal',
            'shikimori',
            'sociallib',
            'offline',
          ],
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    return _inner.fetch(options, requestStream, cancelFuture);
  }

  @override
  void close({bool force = false}) => _inner.close(force: force);
}
