import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/features/settings/tabs/sources_tab.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/server_connections.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart' as app;
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/ui/confirm_modal.dart';
import 'package:tsundoku_flutter/shared/ui/segmented_control.dart';

class _CapturingAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  final pending = <String, Completer<ResponseBody>>{};
  Completer<ResponseBody>? pendingSourceToggle;
  bool hasOfflineDatabases = true;
  bool offlineSourceEnabled = false;
  bool dumpDeleted = false;
  bool includeBrowserSession = false;
  String providerName = 'AniList';
  String? maskedKey = 'al_tok_****';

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

    if (path.contains('/api/settings/offline-databases/reindex')) {
      return ResponseBody.fromString(
        '',
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path == '/api/settings/offline-databases/dumps/anime_raw.json' &&
        options.method == 'DELETE') {
      dumpDeleted = true;
      return ResponseBody.fromString('', 204);
    }
    if (path.contains('/api/settings/offline-databases')) {
      return ResponseBody.fromString(
        jsonEncode({
          'totalIndexedTitles': 12500,
          'offlineDirectoryPath': '/data/offline',
          'pendingDumps': [if (!dumpDeleted) 'anime_raw.json'],
          'databases': [
            {
              'name': 'Manga Offline DB',
              'fileName': 'manga.db',
              'type': 'manga',
              'totalTitles': 8500,
              'fileSizeBytes': 15728640,
              'lastModified': '2026-11-20T12:00:00Z',
              'isActive': true,
              'sourceDumpFileName': null,
            },
            {
              'name': 'Anime Offline DB',
              'fileName': 'anime.db',
              'type': 'anime',
              'totalTitles': 4000,
              'fileSizeBytes': 8388608,
              'lastModified': '2026-11-20T12:00:00Z',
              'isActive': false,
              'sourceDumpFileName': dumpDeleted ? null : 'anime_raw.json',
            },
          ],
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path.contains('/api/settings/offline-mode')) {
      if (options.method == 'PUT') {
        final body = options.data is Map
            ? options.data as Map
            : jsonDecode(options.data.toString()) as Map;
        return ResponseBody.fromString(
          jsonEncode({'offlineMode': body['offlineMode'] == true}),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      }
      return ResponseBody.fromString(
        jsonEncode({'offlineMode': false, 'hasDatabases': hasOfflineDatabases}),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path.contains('/api/settings/proxy/test')) {
      return ResponseBody.fromString(
        jsonEncode({'success': true, 'latencyMs': 85, 'message': 'OK'}),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path.contains('/api/settings/proxy/sources/')) {
      final body = options.data as Map<String, dynamic>;
      return ResponseBody.fromString(
        jsonEncode({
          'success': true,
          'isProxied': body['proxied'],
          'proxiedSources': [
            'shikimori',
            if (body['proxied'] == true) 'anilist',
          ],
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path.contains('/api/settings/proxy')) {
      if (options.method == 'PUT') {
        final data = options.data as Map<String, dynamic>;
        return ResponseBody.fromString(
          jsonEncode({
            'success': true,
            'enabled': data['enabled'] ?? true,
            'hasPassword': data['password'] != null,
            'maskedPassword': data['password'] != null ? '****' : null,
            'proxiedSources': data['proxiedSources'] ?? [],
          }),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      }
      return ResponseBody.fromString(
        jsonEncode({
          'enabled': false,
          'proxyUrl': 'http://127.0.0.1:8080',
          'username': 'proxy_user',
          'hasPassword': true,
          'maskedPassword': '****',
          'proxiedSources': ['shikimori'],
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path.contains('/api/settings/sources/') && path.contains('/test')) {
      return ResponseBody.fromString(
        jsonEncode({'success': true, 'latencyMs': 45, 'message': 'Connected'}),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path.contains('/api/settings/sources/') && path.contains('/toggle')) {
      if (pendingSourceToggle case final response?) return response.future;
      final body = options.data is Map
          ? options.data as Map
          : jsonDecode(options.data.toString()) as Map;
      return ResponseBody.fromString(
        jsonEncode({'success': true, 'isEnabled': body['enabled'] ?? true}),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path.contains('/api/settings/sources/') && path.contains('/key')) {
      final body = options.data is Map
          ? options.data as Map
          : jsonDecode(options.data.toString()) as Map;
      final key = body['apiKey'] as String? ?? '';
      maskedKey = key.isNotEmpty ? 'test_****' : null;
      return ResponseBody.fromString(
        jsonEncode({
          'success': true,
          'hasKey': key.isNotEmpty,
          'maskedKey': maskedKey,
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
          if (includeBrowserSession)
            {
              'id': 'sociallib',
              'name': 'SocialLib',
              'description': 'Catalog and reader',
              'mediaTypes': ['manga'],
              'requiresApiKey': false,
              'optionalApiKey': true,
              'isConfigured': true,
              'hasKey': false,
              'isEnabled': true,
              'isScraper': false,
              'isProxied': false,
            },
          {
            'id': 'offline:manga.db',
            'name': 'Manga Offline DB',
            'description': 'Local database',
            'mediaTypes': ['manga'],
            'requiresApiKey': false,
            'optionalApiKey': false,
            'isConfigured': true,
            'hasKey': false,
            'isEnabled': offlineSourceEnabled,
            'isScraper': false,
            'isProxied': false,
          },
          {
            'id': 'offline',
            'name': 'Offline Database',
            'description': 'Local SQLite offline search',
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
            'id': 'anilist',
            'name': providerName,
            'description': 'Anime and manga database',
            'mediaTypes': ['anime', 'manga'],
            'requiresApiKey': true,
            'optionalApiKey': false,
            'isConfigured': true,
            'hasKey': true,
            'maskedKey': maskedKey,
            'isEnabled': true,
            'isScraper': false,
            'isProxied': false,
          },
          {
            'id': 'mangalib',
            'name': 'MangaLib',
            'description': 'Manga catalog and reader',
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

class _LocalConnection extends ServerConnectionsController {
  @override
  ServerConnectionsState build() => const ServerConnectionsState(
    profiles: [
      ServerProfile(
        id: 'local',
        name: 'Local',
        url: 'http://localhost:5150',
        isLocalAuto: true,
      ),
    ],
  );
}

Widget _buildSubject({
  _CapturingAdapter? adapter,
  void Function(String sourceId, String? type)? onTestSearch,
  SourcesTabSection section = SourcesTabSection.all,
  bool localServer = false,
  bool confirmations = false,
  double scale = 1,
  app.Locale? locale,
}) {
  final dio = Dio()..httpClientAdapter = adapter ?? _CapturingAdapter();
  return ProviderScope(
    overrides: [
      apiClientProvider.overrideWithValue(TsundokuApi(dio)),
      if (locale != null)
        app.tProvider.overrideWithValue(app.translationsFor(locale)),
      if (localServer)
        serverConnectionsProvider.overrideWith(_LocalConnection.new),
    ],
    child: MaterialApp(
      theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        body: confirmations
            ? Stack(
                children: [
                  SourcesTab(section: section, onTestSearch: onTestSearch),
                  const ConfirmModal(),
                ],
              )
            : SourcesTab(section: section, onTestSearch: onTestSearch),
      ),
    ),
  );
}

void main() {
  Future<void> tap(WidgetTester tester, Finder control) async {
    await tester.ensureVisible(control);
    await tester.pumpAndSettle();
    await tester.tap(control);
    await tester.pumpAndSettle();
  }

  _CapturingAdapter failingRead(String path) {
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
    return adapter;
  }

  testWidgets('retry provider list and disclose manual session entry', (
    tester,
  ) async {
    final adapter = failingRead('/api/settings/sources')
      ..includeBrowserSession = true;
    final t = app.translationsFor(app.Locale.ru);
    await tester.binding.setSurfaceSize(const Size(1440, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _buildSubject(adapter: adapter, section: SourcesTabSection.providers),
    );
    await tester.pumpAndSettle();
    expect(find.text('SocialLib'), findsNothing);
    adapter.pending.clear();
    await tap(tester, find.text(t.common.retry));
    expect(find.text('SocialLib'), findsOneWidget);
    final field = find.descendant(
      of: find.byKey(const ValueKey('sociallib')),
      matching: find.byType(TextField),
    );
    final toggle = find.text(
      t.settingsModal.sources.browserSession.manualInput,
    );
    expect(field, findsNothing);
    await tap(tester, toggle);
    expect(tester.widget<TextField>(field).obscureText, isTrue);
    await tester.enterText(field, 'fixture-only');
    await tap(tester, toggle);
    expect(field, findsNothing);
    expect(adapter.requests.where((r) => r.method != 'GET'), isEmpty);
  });

  testWidgets('retry offline inventory and confirm only raw dump deletion', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final adapter = failingRead('/api/settings/offline-databases')
      ..offlineSourceEnabled = true;
    final t = app.translationsFor(app.Locale.ru);
    final offline = t.settingsModal.sources.offline;
    final searches = <(String, String?)>[];
    await tester.binding.setSurfaceSize(const Size(1440, 2100));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _buildSubject(
        adapter: adapter,
        section: SourcesTabSection.network,
        confirmations: true,
        onTestSearch: (source, type) => searches.add((source, type)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('manga.db'), findsNothing);
    adapter.pending.clear();
    await tap(tester, find.text(t.common.retry));
    expect(find.text('manga.db'), findsOneWidget);
    await tap(tester, find.text('\u{1F50D} ${offline.testSearchBtn}'));
    expect(searches, [('offline:manga.db', 'manga')]);
    final delete = find.text(offline.deleteDumpBtn);
    await tap(tester, delete);
    await tap(tester, find.text(t.confirmDialog.cancel));
    expect(adapter.dumpDeleted, isFalse);
    expect(adapter.requests.where((r) => r.method != 'GET'), isEmpty);
    await tap(tester, delete);
    await tap(tester, find.text(offline.confirmDeleteBtn));
    final write = adapter.requests.where((r) => r.method != 'GET').single;
    expect(write.method, 'DELETE');
    expect(write.path, '/api/settings/offline-databases/dumps/anime_raw.json');
    expect(delete, findsNothing);
    expect(find.text('anime.db'), findsOneWidget);

    final mode = find.byType(Switch).at(1);
    await tap(tester, mode);
    expect(find.text(offline.offlineModeActive), findsOneWidget);
    expect(adapter.requests.last.path, '/api/settings/offline-mode');
    expect(adapter.requests.last.data, containsPair('offlineMode', true));
    await tap(tester, mode);
    expect(find.text(offline.offlineModeActive), findsNothing);
    expect(adapter.requests.last.data, containsPair('offlineMode', false));
  });

  testWidgets(
    'wide provider settings pair controls with identity and key input',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 960));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _buildSubject(section: SourcesTabSection.providers),
      );
      await tester.pumpAndSettle();

      final card = find.byKey(const ValueKey('anilist'));
      Rect bounds(Finder control) =>
          tester.getRect(find.descendant(of: card, matching: control));
      expect(find.text('Anime and manga database'), findsNothing);
      final detail = bounds(find.text('Каталог и оценки аниме и манги'));
      final test = bounds(find.text('Проверить связь'));
      final toggle = bounds(find.byType(Switch));
      expect(test.left, greaterThan(detail.right));
      expect(toggle.left, greaterThan(test.right));
      expect(toggle.top, lessThan(test.center.dy));
      expect(toggle.bottom, greaterThan(test.center.dy));
      final key = bounds(find.byType(TextField));
      final save = bounds(find.text('Сохранить ключ'));
      expect(save.left, greaterThan(key.right));
      expect(key.top, lessThan(save.center.dy));
      expect(key.bottom, greaterThan(save.center.dy));
    },
  );

  testWidgets('narrow provider settings reflow at large text scale', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final adapter = _CapturingAdapter()
      ..providerName = 'Synthetic catalog with an unusually long provider name'
      ..includeBrowserSession = true;
    await tester.pumpWidget(
      _buildSubject(
        adapter: adapter,
        section: SourcesTabSection.providers,
        scale: 2,
        locale: app.Locale.en,
      ),
    );
    await tester.pumpAndSettle();
    final description = find.text('Catalog and ratings for anime and manga');
    expect(description, findsOneWidget);
    expect(find.text(adapter.providerName), findsOneWidget);
    final card = find.byKey(const ValueKey('anilist'));
    final test = find.descendant(
      of: card,
      matching: find.text(
        app.translationsFor(app.Locale.en).settingsModal.sources.testConnection,
      ),
    );
    expect(
      tester.getTopLeft(test).dy,
      greaterThan(tester.getBottomLeft(description).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'browser session detection leaves provider cards usable while pending',
    (tester) async {
      final response = Completer<ResponseBody>();
      final adapter = _CapturingAdapter()
        ..includeBrowserSession = true
        ..pending['POST /api/settings/sources/mangalib/detect-token'] =
            response;
      await tester.binding.setSurfaceSize(const Size(1440, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _buildSubject(
          adapter: adapter,
          section: SourcesTabSection.providers,
          localServer: true,
        ),
      );
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(
        adapter.requests.map((request) => request.path),
        contains('/api/settings/sources/mangalib/detect-token'),
      );
      expect(find.text('AniList'), findsOneWidget);
      final anilist = find.byKey(const ValueKey('anilist'));
      await tester.tap(
        find.descendant(of: anilist, matching: find.text('Проверить связь')),
      );
      await tester.pump();
      response.complete(
        ResponseBody.fromString(
          '{"success":false,"message":"No session"}',
          404,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Доступен (45 мс)'), findsOneWidget);
    },
  );

  testWidgets('proxy retry preserves drafts and separates stored credentials', (
    tester,
  ) async {
    final t = app.translationsFor(app.Locale.en);
    final proxy = t.settingsModal.sources.proxy;
    final adapter = _CapturingAdapter();
    void refuse(String method) {
      adapter.pending['$method /api/settings/proxy'] = Completer<ResponseBody>()
        ..complete(
          ResponseBody.fromString(
            '{"detail":"fixture unavailable"}',
            503,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          ),
        );
    }

    refuse('GET');
    await tester.binding.setSurfaceSize(const Size(1440, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _buildSubject(
        adapter: adapter,
        section: SourcesTabSection.network,
        locale: app.Locale.en,
      ),
    );
    await tester.pumpAndSettle();
    final toggle = find.byType(Switch).first;
    expect(tester.widget<Switch>(toggle).onChanged, isNull);
    expect(find.text(proxy.saveButton), findsNothing);
    adapter.pending.clear();
    await tester.tap(find.text(t.common.retry));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(toggle).value, isFalse);
    expect(find.text(proxy.passwordStoredHint), findsOneWidget);
    final fields = find.byType(TextField);
    final test = find.text(proxy.testButton);
    final save = find.text(proxy.saveButton);
    final button = find.ancestor(
      of: save,
      matching: find.bySubtype<ElevatedButton>(),
    );
    expect(tester.widget<ElevatedButton>(button).onPressed, isNull);
    await tester.tap(test);
    await tester.pumpAndSettle();
    expect(adapter.requests.last.data, containsPair('useStoredPassword', true));
    expect(adapter.requests.last.data, containsPair('password', null));
    expect(find.textContaining('OK'), findsOneWidget);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(toggle).value, isTrue);
    await tester.enterText(fields.at(1), 'fixture-user');
    await tester.enterText(fields.at(2), 'fixture-password');
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(fields.at(2)).obscureText, isTrue);
    expect(find.text(proxy.passwordStoredHint), findsNothing);
    await tester.tap(test);
    await tester.pumpAndSettle();
    expect(
      adapter.requests.last.data,
      containsPair('useStoredPassword', false),
    );
    expect(
      adapter.requests.last.data,
      containsPair('password', 'fixture-password'),
    );

    refuse('PUT');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(fields.at(2)).controller!.text,
      'fixture-password',
    );
    expect(tester.widget<ElevatedButton>(button).onPressed, isNotNull);
    adapter.pending.clear();
    await tester.tap(save);
    await tester.pumpAndSettle();
    final writes = adapter.requests.where((r) => r.method == 'PUT');
    expect(writes, hasLength(2));
    expect(writes.last.data, {
      'proxyUrl': 'http://127.0.0.1:8080',
      'enabled': true,
      'username': 'fixture-user',
      'password': 'fixture-password',
      'proxiedSources': ['shikimori'],
    });
    expect(writes.first.data, writes.last.data);
    expect(tester.widget<TextField>(fields.at(2)).controller!.text, isEmpty);
    expect(find.text(proxy.passwordStoredHint), findsOneWidget);
    expect(tester.widget<ElevatedButton>(button).onPressed, isNull);
  });

  testWidgets('connection results from a previous proxy draft are ignored', (
    tester,
  ) async {
    final response = Completer<ResponseBody>();
    final adapter = _CapturingAdapter()
      ..pending['POST /api/settings/proxy/test'] = response;
    await tester.binding.setSurfaceSize(const Size(1440, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      _buildSubject(adapter: adapter, section: SourcesTabSection.network),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Проверить прокси'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      adapter.requests.map((request) => request.path),
      contains('/api/settings/proxy/test'),
    );
    await tester.enterText(
      find.byType(TextField).first,
      'http://127.0.0.1:8081',
    );
    response.complete(
      ResponseBody.fromString(
        '{"success":true,"latencyMs":85,"message":"Old draft"}',
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Old draft'), findsNothing);
  });

  testWidgets(
    'network requests mode immediately and skips providers without databases',
    (tester) async {
      final response = Completer<ResponseBody>();
      final adapter = _CapturingAdapter()
        ..hasOfflineDatabases = false
        ..pending['GET /api/settings/offline-databases'] = response;
      await tester.binding.setSurfaceSize(const Size(1440, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _buildSubject(adapter: adapter, section: SourcesTabSection.network),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      final paths = adapter.requests.map((request) => request.path);
      expect(paths, contains('/api/settings/offline-mode'));
      response.complete(
        ResponseBody.fromString(
          '{"databases":[],"totalIndexedTitles":0,"offlineDirectoryPath":"/data/offline","pendingDumps":[]}',
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(
        adapter.requests.any((request) => request.path.endsWith('/sources')),
        isFalse,
      );
    },
  );

  testWidgets(
    'providers skip offline work and show proxied state immediately with rollback',
    (tester) async {
      final response = Completer<ResponseBody>();
      final adapter = _CapturingAdapter()
        ..pending['POST /api/settings/proxy/sources/anilist/toggle'] = response;
      await tester.binding.setSurfaceSize(const Size(1440, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _buildSubject(adapter: adapter, section: SourcesTabSection.providers),
      );
      await tester.pumpAndSettle();
      expect(
        adapter.requests.any((request) => request.path.contains('/offline-')),
        isFalse,
      );

      final label = find.text('Через прокси');
      final previousColor = tester.widget<Text>(label).style!.color;
      await tester.tap(label);
      await tester.pump();
      expect(tester.widget<Text>(label).style!.color, isNot(previousColor));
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
      expect(tester.widget<Text>(label).style!.color, previousColor);
    },
  );

  testWidgets(
    'offline switch reads persisted enablement and saves without reloading lists',
    (tester) async {
      final response = Completer<ResponseBody>();
      final adapter = _CapturingAdapter()
        ..pending['PUT /api/settings/sources/offline:manga.db/toggle'] =
            response;
      await tester.binding.setSurfaceSize(const Size(1440, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _buildSubject(adapter: adapter, section: SourcesTabSection.network),
      );
      await tester.pumpAndSettle();

      final databaseSwitch = find.descendant(
        of: find
            .ancestor(
              of: find.text('Manga Offline DB'),
              matching: find.byType(Row),
            )
            .at(1),
        matching: find.byType(Switch),
      );
      expect(tester.widget<Switch>(databaseSwitch).value, isFalse);
      await tester.tap(databaseSwitch);
      await tester.pump();
      expect(tester.widget<Switch>(databaseSwitch).value, isTrue);
      response.complete(
        ResponseBody.fromString(
          '{"success":true,"isEnabled":true}',
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(databaseSwitch).value, isTrue);
      expect(
        adapter.requests.where(
          (request) => request.path.endsWith('/offline-databases'),
        ),
        hasLength(1),
      );
      expect(
        adapter.requests.where((request) => request.path.endsWith('/sources')),
        hasLength(1),
      );
    },
  );

  testWidgets(
    'SourcesTab renders Layer 0 offline databases, proxy block and sources',
    (tester) async {
      final adapter = _CapturingAdapter();
      await tester.binding.setSurfaceSize(const Size(1440, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      // Check Layer 0 block header
      expect(find.text('Локальные офлайн-базы (Layer 0)'), findsOneWidget);
      expect(find.text('12500 тайтлов'), findsOneWidget);
      expect(find.text('Manga Offline DB'), findsOneWidget);
      expect(find.text('Anime Offline DB'), findsOneWidget);

      // Check Proxy block
      expect(find.text('Сеть и прокси'), findsOneWidget);
      expect(find.text('http://127.0.0.1:8080'), findsOneWidget);

      // Check Sources header
      expect(find.text('Поддерживаемые источники'), findsOneWidget);
      expect(find.text('Официальные API'), findsOneWidget);
      expect(find.text('Веб-парсеры сайтов'), findsOneWidget);

      // The offline database section owns offline sources.
      expect(find.text('AniList'), findsOneWidget);
      expect(find.text('Offline Database'), findsNothing);
      expect(find.text('MangaLib'), findsNothing);

      // Only the visible online source exposes connection controls.
      expect(find.text('Через прокси'), findsOneWidget);
      expect(find.text('Проверить связь'), findsOneWidget);

      // Filtered data updates immediately while the active segment travels.
      final marker = find.descendant(
        of: find.byType(TsundokuSegmentedControl<String>),
        matching: find.byType(AnimatedPositioned),
      );
      final initial = tester.getTopLeft(marker).dx;
      await tester.tap(find.text('Веб-парсеры сайтов'));
      await tester.pump();

      // Now MangaLib should be visible, AniList hidden
      expect(find.text('MangaLib'), findsOneWidget);
      expect(find.text('AniList'), findsNothing);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final moving = tester.getTopLeft(marker).dx;
      await tester.pumpAndSettle();
      expect(moving, greaterThan(initial));
      expect(moving, lessThan(tester.getTopLeft(marker).dx));

      final labels = app.translationsFor(app.Locale.ru);
      final all = labels.settingsModal.sources.filterAll;
      await tester.tap(find.text(all));
      await tester.pumpAndSettle();
      await tester.tap(find.text(labels.types.game));
      await tester.pumpAndSettle();
      expect(find.text('MangaLib'), findsNothing);
      await tester.tap(find.text(labels.types.game));
      await tester.pumpAndSettle();
      await tester.tap(find.text(all));
      await tester.pumpAndSettle();
      expect(find.text('MangaLib'), findsOneWidget);
      await tester.tap(find.text('Официальные API'));
      await tester.pumpAndSettle();
      expect(find.text('AniList'), findsOneWidget);
    },
  );

  testWidgets(
    'source switch changes immediately and rolls back on a failed save',
    (tester) async {
      final response = Completer<ResponseBody>();
      final adapter = _CapturingAdapter()..pendingSourceToggle = response;
      await tester.binding.setSurfaceSize(const Size(1440, 2400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      final sourceSwitch = find.descendant(
        of: find.byKey(const ValueKey('anilist')),
        matching: find.byType(Switch),
      );
      expect(tester.widget<Switch>(sourceSwitch).value, isTrue);
      await tester.tap(sourceSwitch);
      await tester.pump();
      expect(tester.widget<Switch>(sourceSwitch).value, isFalse);

      response.complete(
        ResponseBody.fromString(
          '{"message":"save failed"}',
          500,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(sourceSwitch).value, isTrue);
    },
  );

  testWidgets('SourcesTab tests source connection and updates key', (
    tester,
  ) async {
    final adapter = _CapturingAdapter();
    await tester.binding.setSurfaceSize(const Size(1440, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    // Find Test connection button for AniList
    final testBtn = find.text('Проверить связь');
    expect(testBtn, findsOneWidget);
    await tester.tap(testBtn);
    await tester.pumpAndSettle();

    // Verify request to test connection
    expect(
      adapter.requests.any(
        (r) => r.path.contains('/api/settings/sources/anilist/test'),
      ),
      isTrue,
    );
    expect(find.text('Доступен (45 мс)'), findsOneWidget);

    // Enter a new API key in the field
    final keyField = find.byType(TextField).last;
    await tester.enterText(keyField, 'new_secret_key');
    await tester.pumpAndSettle();

    final labels = app.translationsFor(app.Locale.ru).appearance;
    expect(tester.widget<TextField>(keyField).obscureText, isTrue);
    await tester.tap(find.byTooltip(labels.showSecret).last);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(keyField).obscureText, isFalse);
    await tester.tap(find.byTooltip(labels.hideSecret).last);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(keyField).obscureText, isTrue);

    final saveKeyBtn = find.text('Сохранить ключ');
    expect(saveKeyBtn, findsOneWidget);
    await tester.tap(saveKeyBtn);
    await tester.pumpAndSettle();

    // Verify key save request
    final keyReq = adapter.requests.firstWhere(
      (r) => r.path.contains('/api/settings/sources/anilist/key'),
    );
    expect(keyReq.data, containsPair('apiKey', 'new_secret_key'));
    expect(tester.widget<TextField>(keyField).controller!.text, isEmpty);
    expect(find.text('test_****'), findsOneWidget);
    expect(find.text('Доступен (45 мс)'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();
    expect(find.text('test_****'), findsOneWidget);
    expect(tester.widget<TextField>(keyField).obscureText, isTrue);
    expect(tester.widget<TextField>(keyField).controller!.text, isEmpty);
  });

  testWidgets('SourcesTab saves proxy settings and triggers reindex', (
    tester,
  ) async {
    final adapter = _CapturingAdapter();
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    // Tap Reindex dumps
    final reindexBtn = find.text('Пересканировать дампы');
    expect(reindexBtn, findsOneWidget);
    await tester.tap(reindexBtn);
    await tester.pumpAndSettle();

    expect(
      adapter.requests.any(
        (r) => r.path.contains('/api/settings/offline-databases/reindex'),
      ),
      isTrue,
    );

    // Tap Save proxy button
    final saveProxyBtn = find.text('Сохранить');
    expect(saveProxyBtn, findsOneWidget);
    final saveButton = find.ancestor(
      of: saveProxyBtn,
      matching: find.byType(ElevatedButton),
    );
    expect(tester.widget<ElevatedButton>(saveButton).onPressed, isNull);
    await tester.enterText(
      find.byType(TextField).first,
      'http://127.0.0.1:8081',
    );
    await tester.pump();
    await tester.tap(saveProxyBtn);
    await tester.pumpAndSettle();

    expect(
      adapter.requests.any(
        (r) => r.path.contains('/api/settings/proxy') && r.method == 'PUT',
      ),
      isTrue,
    );
    expect(
      adapter.requests.where((r) => r.path.endsWith('/sources')),
      hasLength(1),
    );
  });
}
