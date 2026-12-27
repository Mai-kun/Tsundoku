import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/features/settings/tabs/api_tokens_tab.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/server_connections.dart';
import 'package:tsundoku_flutter/shared/ui/button.dart';
import 'package:tsundoku_flutter/shared/api/server_session.dart'
    show serverSessionNavigatorKeyProvider;
import 'package:tsundoku_flutter/shared/i18n/index.dart' as app;
import 'package:tsundoku_flutter/shared/platform/platform.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/utils/window_geometry.dart';

class _FakePlatformService implements PlatformService {
  String? copiedText;
  String? openedUrl;

  @override
  Future<void> copyText(String text) async {
    copiedText = text;
  }

  @override
  Future<void> initWindow({dynamic initialGeometry}) async {}
  @override
  Future<void> setPreventClose(bool prevent) async {}
  @override
  VoidCallback addWindowCloseListener(VoidCallback onClose) => () {};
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
  Future<void> openExternalUrl(String url) async {
    openedUrl = url;
  }

  @override
  Future<void> closeWindow() async {}
  @override
  Future<WindowGeometry?> getWindowGeometry() async => null;
  @override
  Future<void> applyWindowGeometry(WindowGeometry geometry) async {}
  @override
  Future<List<Rect>> getDisplayBounds() async => const <Rect>[];
  @override
  VoidCallback addWindowGeometryListener(VoidCallback onChanged) => () {};
}

class _InMemoryConnectionsStorage implements ServerConnectionsStorage {
  ServerConnectionsData? stored;
  _InMemoryConnectionsStorage(this.stored);

  @override
  Future<List<String>> discoverLocalUrls() async => const [];

  @override
  Future<ServerConnectionsData?> load() async => stored;

  @override
  Future<void> save(ServerConnectionsData data) async {
    stored = data;
  }
}

class _TokenlessProfile extends ServerConnectionsController {
  @override
  ServerConnectionsState build() => const ServerConnectionsState(
    profiles: [
      ServerProfile(
        id: 'fixture',
        name: 'Local',
        url: 'http://127.0.0.1:5000',
        apiToken: null,
        isLocalAuto: true,
      ),
    ],
    activeProfileId: 'fixture',
    isInitialized: true,
  );
}

class _CapturingAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  final failOnce = <String>{};
  Future<void>? tokenListGate;
  Future<void>? revokeGate;
  Future<void>? policySaveGate;
  int get tokenListReads => requests
      .where(
        (r) => r.path.endsWith('/api/settings/api-tokens') && r.method == 'GET',
      )
      .length;
  String authRequirementMode = 'public_ip_only';
  List<Map<String, dynamic>> tokensList = [
    {
      'id': 'tok-1',
      'name': 'Home Assistant',
      'tokenPrefix': 'tsu_live_',
      'createdAt': '2026-11-20T10:00:00Z',
      'lastUsedAt': null,
      'expiresAt': null,
      'canRead': true,
      'canWrite': true,
      'canDelete': true,
      'endpointRuleMode': 'all',
      'endpointScopes': <String>[],
    },
  ];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final path = options.path;
    if (failOnce.remove('${options.method} $path')) {
      return ResponseBody.fromString(
        '{"detail":"fixture unavailable"}',
        503,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path.contains('/api/settings/auth-policy')) {
      if (options.method == 'PUT') {
        await policySaveGate;
        final body = options.data is Map
            ? options.data as Map
            : jsonDecode(options.data.toString()) as Map;
        authRequirementMode = body['authRequirementMode'] as String;
      }
      return ResponseBody.fromString(
        jsonEncode({'authRequirementMode': authRequirementMode}),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path.contains('/api/settings/api-tokens')) {
      if (options.method == 'GET') {
        await tokenListGate;
        return ResponseBody.fromString(
          jsonEncode({
            'authRequirementMode': authRequirementMode,
            'tokens': tokensList,
          }),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      }
      if (options.method == 'POST') {
        final body = options.data is Map
            ? options.data as Map
            : jsonDecode(options.data.toString()) as Map;
        final res = {
          'id': 'tok-2',
          'name': body['name'],
          'tokenPrefix': 'tsu_new_',
          'rawToken': 'tsu_new_secret1234567890abcdef',
          'canRead': body['canRead'] ?? true,
          'canWrite': body['canWrite'] ?? true,
          'canDelete': body['canDelete'] ?? true,
          'endpointRuleMode': body['endpointRuleMode'] ?? 'all',
          'endpointScopes': body['endpointScopes'] ?? <String>[],
        };
        tokensList.add({
          'id': 'tok-2',
          'name': body['name'],
          'tokenPrefix': 'tsu_new_',
          'createdAt': '2026-11-22T12:00:00Z',
          'lastUsedAt': null,
          'expiresAt': null,
          'canRead': body['canRead'] ?? true,
          'canWrite': body['canWrite'] ?? true,
          'canDelete': body['canDelete'] ?? true,
          'endpointRuleMode': body['endpointRuleMode'] ?? 'all',
          'endpointScopes': body['endpointScopes'] ?? <String>[],
        });
        return ResponseBody.fromString(
          jsonEncode(res),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      }
      if (options.method == 'PUT') {
        final body = options.data is Map
            ? options.data as Map
            : jsonDecode(options.data.toString()) as Map;
        final idx = tokensList.indexWhere((t) => path.endsWith('/${t['id']}'));
        if (idx >= 0) {
          tokensList[idx] = {
            ...tokensList[idx],
            'name': body['name'],
            'canRead': body['canRead'],
            'canWrite': body['canWrite'],
            'canDelete': body['canDelete'],
            'endpointRuleMode': body['endpointRuleMode'],
            'endpointScopes': body['endpointScopes'],
          };
          return ResponseBody.fromString(
            jsonEncode(tokensList[idx]),
            200,
            headers: {
              Headers.contentTypeHeader: ['application/json'],
            },
          );
        }
      }
      if (options.method == 'DELETE') {
        await revokeGate;
        tokensList.removeWhere((t) => path.endsWith('/${t['id']}'));
        return ResponseBody.fromString(
          '{}',
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      }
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

Widget _buildSubject({
  _CapturingAdapter? adapter,
  _InMemoryConnectionsStorage? connectionsStorage,
}) {
  final dio = Dio()..httpClientAdapter = adapter ?? _CapturingAdapter();
  return ProviderScope(
    overrides: [
      apiClientProvider.overrideWithValue(TsundokuApi(dio)),
      if (connectionsStorage != null)
        serverConnectionsProvider.overrideWith(
          () => ServerConnectionsController(storage: connectionsStorage),
        ),
    ],
    child: MaterialApp(
      theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
      home: const Scaffold(body: ApiTokensTab()),
    ),
  );
}

void main() {
  late _FakePlatformService fakePlatform;
  late PlatformService prevPlatform;

  setUp(() {
    fakePlatform = _FakePlatformService();
    prevPlatform = platformService;
    platformService = fakePlatform;
  });

  tearDown(() {
    platformService = prevPlatform;
  });

  testWidgets('retry policy and token failures independently before editing', (
    tester,
  ) async {
    final t = app.translationsFor(app.Locale.ru);
    final adapter = _CapturingAdapter()
      ..failOnce.addAll({
        'GET /api/settings/auth-policy',
        'GET /api/settings/api-tokens',
      });
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();
    final retry = find.text(t.common.retry);
    final create = find.text(t.settingsModal.apiTokens.createButton);
    expect(retry, findsNWidgets(2));
    expect(create, findsNothing);
    await tester.tap(retry.first);
    await tester.pumpAndSettle();
    expect(retry, findsOneWidget);
    expect(adapter.tokenListReads, 1);
    expect(create, findsNothing);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(adapter.tokenListReads, 2);
    expect(retry, findsNothing);
    expect(create.hitTestable(), findsOneWidget);
    expect(find.text('Home Assistant'), findsOneWidget);
    expect(adapter.requests.where((r) => r.method != 'GET'), isEmpty);
  });

  testWidgets('cancel token drafts and revocation without writing', (
    tester,
  ) async {
    final labels = app.translationsFor(app.Locale.ru).settingsModal.apiTokens;
    final adapter = _CapturingAdapter();
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    Future<void> tap(Finder control) async {
      await tester.ensureVisible(control);
      await tester.pumpAndSettle();
      await tester.tap(control);
      await tester.pumpAndSettle();
    }

    await tap(find.text(labels.createButton));
    final generate = find.ancestor(
      of: find.text(labels.generateSubmit),
      matching: find.bySubtype<ElevatedButton>(),
    );
    expect(tester.widget<ElevatedButton>(generate).onPressed, isNull);
    await tester.enterText(find.byType(TextField).first, 'Discard draft');
    await tester.pumpAndSettle();
    await tap(find.text(labels.ruleAllowList));
    await tap(generate);
    expect(find.text(labels.scopesValidationError), findsOneWidget);
    await tap(find.text(labels.cancel));
    expect(find.text(labels.modalTitle), findsNothing);
    await tap(find.byKey(const ValueKey('edit-token-tok-1')));
    await tester.enterText(find.byType(TextField).first, 'Discard rename');
    await tap(find.text(labels.cancel));
    expect(find.text('Discard rename'), findsNothing);
    await tap(find.byKey(const ValueKey('revoke-token-tok-1')));
    expect(find.text(labels.revokeConfirmTitle), findsOneWidget);
    await tap(find.text(labels.cancel));
    expect(find.text(labels.revokeConfirmTitle), findsNothing);
    expect(find.text('Home Assistant'), findsOneWidget);
    expect(adapter.requests.where((r) => r.method != 'GET'), isEmpty);
    expect(adapter.tokensList.single['name'], 'Home Assistant');
  });

  testWidgets('empty token list keeps documentation and creation accessible', (
    tester,
  ) async {
    final adapter = _CapturingAdapter()..tokensList.clear();
    await tester.binding.setSurfaceSize(const Size(1100, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(LucideIcons.externalLink));
    await tester.pumpAndSettle();
    expect(fakePlatform.openedUrl, endsWith('/api/docs'));
    expect(find.text('Home Assistant'), findsNothing);
    await tester.tap(find.text('Сгенерировать новый токен'));
    await tester.pumpAndSettle();
    expect(find.text('Новый токен доступа'), findsOneWidget);
    expect(adapter.requests.where((r) => r.method != 'GET'), isEmpty);
  });

  testWidgets('a slow token list does not block the authorization policy', (
    tester,
  ) async {
    final listGate = Completer<void>();
    final adapter = _CapturingAdapter()..tokenListGate = listGate.future;
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.byKey(const ValueKey('auth-policy-disabled')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(adapter.authRequirementMode, 'disabled');
    expect(find.text('Home Assistant'), findsNothing);

    listGate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Home Assistant'), findsOneWidget);
  });

  testWidgets('a late token response cannot replace the current server list', (
    tester,
  ) async {
    final oldList = Completer<void>();
    final oldServer = _CapturingAdapter()..tokenListGate = oldList.future;
    final newServer = _CapturingAdapter();
    newServer.tokensList.single['name'] = 'Remote integration';
    final container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWith((ref) {
          final url = ref.watch(apiBaseUrlProvider);
          final dio = Dio(BaseOptions(baseUrl: url));
          dio.httpClientAdapter = url == 'https://remote.example'
              ? newServer
              : oldServer;
          return TsundokuApi(dio);
        }),
      ],
    );
    addTearDown(container.dispose);
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
          home: const Scaffold(body: ApiTokensTab()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(oldServer.tokenListReads, 1);
    container.read(apiBaseUrlProvider.notifier).set('https://remote.example');
    await tester.pumpAndSettle();
    expect(find.text('Remote integration'), findsOneWidget);

    oldList.complete();
    await tester.pumpAndSettle();
    expect(find.text('Remote integration'), findsOneWidget);
    expect(find.text('Home Assistant'), findsNothing);
  });

  testWidgets('ApiTokensTab renders tokens list with permission badges', (
    tester,
  ) async {
    final adapter = _CapturingAdapter();
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    expect(find.text('API и доступ'), findsOneWidget);
    expect(find.text('Home Assistant'), findsOneWidget);
    expect(find.text('tsu_live_••••••••'), findsOneWidget);
    expect(find.text('Полный доступ'), findsOneWidget);
    expect(find.text('Все эндпоинты'), findsOneWidget);
    expect(find.text('Сгенерировать новый токен'), findsOneWidget);
  });

  testWidgets('ApiTokensTab switches all 4 authRequirementMode options', (
    tester,
  ) async {
    final adapter = _CapturingAdapter();
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    for (final mode in [
      'disabled',
      'external_only',
      'always',
      'public_ip_only',
    ]) {
      await tester.tap(find.byKey(ValueKey('auth-policy-$mode')));
      await tester.pumpAndSettle();
      expect(adapter.authRequirementMode, mode);
    }

    final policyPutPayloads = adapter.requests
        .where(
          (r) =>
              r.path.contains('/api/settings/auth-policy') && r.method == 'PUT',
        )
        .map((r) => (r.data as Map)['authRequirementMode'])
        .toList();
    expect(policyPutPayloads, [
      'disabled',
      'external_only',
      'always',
      'public_ip_only',
    ]);
  });

  testWidgets(
    'ApiTokensTab creates read-only token scoped to media (allow_list)',
    (tester) async {
      final adapter = _CapturingAdapter();
      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Сгенерировать новый токен'));
      await tester.pumpAndSettle();

      expect(find.text('Новый токен доступа'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'Media Widget');
      await tester.pumpAndSettle();

      // Disable write & delete -> read-only
      await tester.tap(
        find.text('Запись и редактирование (POST / PUT / PATCH)'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Удаление (DELETE)'));
      await tester.pumpAndSettle();

      // Select "Только выбранные" (allow_list)
      await tester.tap(find.text('Только выбранные'));
      await tester.pumpAndSettle();

      // Select "Медиатека (media)"
      await tester.tap(find.text('Медиатека (media)'));
      await tester.pumpAndSettle();

      // Submit
      final generateBtn = find.text('Сгенерировать');
      await tester.ensureVisible(generateBtn);
      final expiration = find.byType(TextField).at(1);
      await tester.enterText(expiration, '7 days');
      await tester.pumpAndSettle();
      await tester.ensureVisible(generateBtn);
      await tester.tap(generateBtn);
      await tester.pumpAndSettle();
      expect(adapter.requests.where((r) => r.method == 'POST'), isEmpty);
      await tester.enterText(expiration, '');
      await tester.pumpAndSettle();
      await tester.ensureVisible(generateBtn);

      final metadataGate = Completer<void>();
      adapter.tokenListGate = metadataGate.future;
      await tester.tap(generateBtn);
      await tester.pumpAndSettle();

      final postReq = adapter.requests.firstWhere(
        (r) =>
            r.path.contains('/api/settings/api-tokens') && r.method == 'POST',
      );
      expect(postReq.data, {
        'name': 'Media Widget',
        'expiresInDays': null,
        'canRead': true,
        'canWrite': false,
        'canDelete': false,
        'endpointRuleMode': 'allow_list',
        'endpointScopes': ['media'],
      });

      // Reveal dialog
      expect(find.text('tsu_new_secret1234567890abcdef'), findsOneWidget);
      await tester.tap(find.text('Скопировать'));
      await tester.pumpAndSettle();
      expect(fakePlatform.copiedText, 'tsu_new_secret1234567890abcdef');

      await tester.tap(find.text('Я сохранил токен'));
      await tester.pumpAndSettle();

      expect(find.text('Media Widget'), findsOneWidget);
      expect(find.text('Чтение'), findsOneWidget);
      expect(find.text('Только: Медиатека'), findsOneWidget);
      metadataGate.complete();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'ApiTokensTab edits existing token permissions via PUT (deny_list: settings)',
    (tester) async {
      final adapter = _CapturingAdapter();
      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('edit-token-tok-1')));
      await tester.pumpAndSettle();

      expect(find.text('Настроить права токена'), findsOneWidget);

      await tester.tap(find.text('Все, кроме выбранных'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Настройки (settings)'));
      await tester.pumpAndSettle();

      final saveBtn = find.text('Сохранить права');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      final putReq = adapter.requests.firstWhere(
        (r) =>
            r.path.contains('/api/settings/api-tokens/tok-1') &&
            r.method == 'PUT',
      );
      expect(putReq.data, {
        'name': 'Home Assistant',
        'canRead': true,
        'canWrite': true,
        'canDelete': true,
        'endpointRuleMode': 'deny_list',
        'endpointScopes': ['settings'],
      });

      expect(find.text('Кроме: Настройки'), findsOneWidget);
      expect(adapter.tokenListReads, 1);
    },
  );

  testWidgets('ApiTokensTab revokes token after confirm dialog', (
    tester,
  ) async {
    final gate = Completer<void>();
    final adapter = _CapturingAdapter()..revokeGate = gate.future;
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('revoke-token-tok-1')));
    await tester.pumpAndSettle();

    expect(find.text('Отозвать токен?'), findsOneWidget);

    final revokeBtn = find.widgetWithText(TsundokuButton, 'Отозвать');
    await tester.tap(revokeBtn);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final revoke = find.byKey(const ValueKey('revoke-token-tok-1'));
    expect(tester.widget<IconButton>(revoke).onPressed, isNull);
    expect(find.text('Home Assistant'), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();

    expect(
      adapter.requests.any(
        (r) =>
            r.path.contains('/api/settings/api-tokens/tok-1') &&
            r.method == 'DELETE',
      ),
      isTrue,
    );
    expect(adapter.tokenListReads, 1);
    expect(find.text('Home Assistant'), findsNothing);
  });

  testWidgets('explicit policy confirmation does not generate a token', (
    tester,
  ) async {
    final adapter = _CapturingAdapter();
    final container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(
          TsundokuApi(Dio()..httpClientAdapter = adapter),
        ),
        serverConnectionsProvider.overrideWith(_TokenlessProfile.new),
      ],
    );
    addTearDown(container.dispose);
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: const Scaffold(body: ApiTokensTab()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final labels = container.read(app.tProvider).settingsModal.apiTokens;
    await tester.tap(find.byKey(const ValueKey('auth-policy-always')));
    await tester.pumpAndSettle();
    expect(find.text(labels.selfLockoutTitle), findsOneWidget);
    final writes = adapter.requests.where((r) => r.method != 'GET');
    expect(writes, isEmpty);
    await tester.tap(find.text(labels.selfLockoutConfirmOnlyButton));
    await tester.pumpAndSettle();
    expect(find.text(labels.selfLockoutTitle), findsNothing);
    expect(writes.single.path, '/api/settings/auth-policy');
    expect(writes.single.method, 'PUT');
    expect(adapter.authRequirementMode, 'always');
    expect(container.read(apiTokenProvider), isNull);
    expect(
      container.read(serverConnectionsProvider).activeProfile?.apiToken,
      isNull,
    );
    expect(adapter.tokensList, hasLength(1));
  });

  testWidgets(
    'ApiTokensTab prevents self-lockout when enabling always without active profile token',
    (tester) async {
      final policyWrite = Completer<void>();
      final adapter = _CapturingAdapter()..policySaveGate = policyWrite.future;
      final storage = _InMemoryConnectionsStorage(
        const ServerConnectionsData(
          activeProfileId: 'local-auto',
          profiles: [
            ServerProfile(
              id: 'local-auto',
              name: 'Локальный сервер',
              url: 'http://127.0.0.1:5000',
              apiToken: null,
              isLocalAuto: true,
            ),
          ],
        ),
      );
      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final container = ProviderContainer(
        overrides: [
          apiClientProvider.overrideWith(
            (ref) => TsundokuApi(
              Dio(BaseOptions(baseUrl: ref.watch(apiBaseUrlProvider)))
                ..httpClientAdapter = adapter,
              apiToken: ref.watch(apiTokenProvider),
            ),
          ),
          serverConnectionsProvider.overrideWith(
            () => ServerConnectionsController(
              storage: storage,
              pinger: (_, {apiToken}) async =>
                  const ServerPingResult(ServerPingStatus.online),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container
          .read(serverConnectionsProvider.notifier)
          .resolveStartup(cliUrl: 'http://127.0.0.1:5000');

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: Consumer(
            builder: (_, ref, _) => MaterialApp(
              key: ValueKey(ref.watch(serverSessionEpochProvider)),
              navigatorKey: ref.watch(serverSessionNavigatorKeyProvider),
              theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
              home: const Scaffold(body: ApiTokensTab()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('auth-policy-always')));
      await tester.pumpAndSettle();

      expect(find.text('В профиле нет API-токена'), findsOneWidget);
      final labels = app.translationsFor(app.Locale.ru).settingsModal.apiTokens;
      await tester.tap(find.text(labels.cancel));
      await tester.pumpAndSettle();
      expect(find.text(labels.selfLockoutTitle), findsNothing);
      expect(adapter.requests.where((r) => r.method != 'GET'), isEmpty);
      expect(adapter.authRequirementMode, 'public_ip_only');
      expect(container.read(apiTokenProvider), isNull);
      await tester.tap(find.byKey(const ValueKey('auth-policy-always')));
      await tester.pumpAndSettle();
      final oldNavigator = container.read(serverSessionNavigatorKeyProvider);
      await tester.tap(find.text('Создать токен и привязать к профилю'));
      await tester.pumpAndSettle();

      expect(oldNavigator.currentState, isNull);
      expect(adapter.authRequirementMode, 'public_ip_only');
      expect(find.text('tsu_new_secret1234567890abcdef'), findsNothing);
      expect(
        adapter.requests
            .lastWhere((r) => r.method == 'PUT')
            .headers['Authorization'],
        'Bearer tsu_new_secret1234567890abcdef',
      );
      policyWrite.complete();
      await tester.pumpAndSettle();

      expect(adapter.authRequirementMode, 'always');
      expect(
        storage.stored?.profiles.first.apiToken,
        'tsu_new_secret1234567890abcdef',
      );
      expect(
        container.read(apiTokenProvider),
        'tsu_new_secret1234567890abcdef',
      );
      expect(find.text('tsu_new_secret1234567890abcdef'), findsOneWidget);
    },
  );
}
