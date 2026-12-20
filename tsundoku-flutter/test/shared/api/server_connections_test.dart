import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_agentation/flutter_agentation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/features/prefetch-details/media_detail_prefetch.dart';
import 'package:tsundoku_flutter/main.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/jobs_client.dart';
import 'package:tsundoku_flutter/shared/api/server_connections.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart' show t;
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_image.dart';
import 'package:tsundoku_flutter/views/home_view.dart'
    show homeCacheProvider, homeKey;
import 'package:tsundoku_flutter/views/server_connect_view.dart';

class _RecordingAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = <RequestOptions>[];

  final int status;
  final String body;

  _RecordingAdapter({this.status = 200, this.body = '[]'});

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (options.responseType == ResponseType.stream) {
      return ResponseBody.fromString(
        '',
        200,
        headers: {
          Headers.contentTypeHeader: ['text/event-stream'],
        },
      );
    }
    return ResponseBody.fromString(
      body,
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _FakeConnectionsStorage implements ServerConnectionsStorage {
  ServerConnectionsData? stored;
  List<String> discovered;

  _FakeConnectionsStorage({
    this.stored,
    this.discovered = const <String>[kDefaultLocalServerUrl],
  });

  @override
  Future<ServerConnectionsData?> load() async => stored;

  @override
  Future<void> save(ServerConnectionsData data) async {
    stored = data;
  }

  @override
  Future<List<String>> discoverLocalUrls() async => discovered;
}

MediaItem _sampleItem(String id) => MediaItem.fromJson(<String, dynamic>{
  'id': id,
  'type': 'book',
  'title': 'Sample $id',
  'status': 1,
  'createdAt': '2026-11-01T00:00:00Z',
});

MediaDetail _sampleDetail(String id) => MediaDetail.fromJson(<String, dynamic>{
  'id': id,
  'type': 'book',
  'title': 'Detail $id',
  'status': 1,
  'createdAt': '2026-11-01T00:00:00Z',
});

void main() {
  setUp(() {
    FlutterSecureStorage.setMockInitialValues(<String, String>{});
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('DefaultServerConnectionsStorage (connections.json + SharedPreferences fallback)', () {
    test('saves and loads multiple ServerProfile entries from connections.json file', () async {
      final tempDir = await Directory.systemTemp.createTemp('tsundoku_conn_');
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });
      final filePath =
          '${tempDir.path}${Platform.pathSeparator}connections.json';
      final storage = DefaultServerConnectionsStorage(customFilePath: filePath);

      const data = ServerConnectionsData(
        activeProfileId: 'nas',
        profiles: [
          ServerProfile(
            id: 'local',
            name: 'Локальный сервер',
            url: 'http://127.0.0.1:5000',
            isLocalAuto: true,
          ),
          ServerProfile(
            id: 'nas',
            name: 'Домашний NAS',
            url: 'http://192.168.1.50:5002',
            apiToken: 'tsk_live_secret',
          ),
        ],
      );

      // Older versions wrote at least one plaintext copy.
      await File(filePath).writeAsString(jsonEncode(data.toJson()));
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(kConnectionsPrefsKey, jsonEncode(data.toJson()));
      expect(await File(filePath).exists(), isTrue);

      final loaded = await storage.load();
      expect(loaded, isNotNull);
      expect(loaded!.activeProfileId, 'nas');
      expect(loaded.profiles.length, 2);
      expect(loaded.profiles[0].isLocalAuto, isTrue);
      expect(loaded.profiles[1].name, 'Домашний NAS');
      expect(loaded.profiles[1].url, 'http://192.168.1.50:5002');
      expect(loaded.profiles[1].apiToken, 'tsk_live_secret');
      expect(
        await File(filePath).readAsString(),
        isNot(contains('tsk_live_secret')),
      );
      expect(
        prefs.getString(kConnectionsPrefsKey),
        isNot(contains('tsk_live_secret')),
      );
      expect(
        (await const FlutterSecureStorage().readAll()).values,
        contains('tsk_live_secret'),
      );
    });

    test('falls back to SharedPreferences when connections.json path is unreadable', () async {
      final temp = await Directory.systemTemp.createTemp('tsundoku-fallback-');
      addTearDown(() => temp.delete(recursive: true));
      final blocked = await File('${temp.path}/blocked').create();
      final storage = DefaultServerConnectionsStorage(
        customFilePath: '${blocked.path}/connections.json',
      );
      const data = ServerConnectionsData(
        activeProfileId: 'p1',
        profiles: [
          ServerProfile(
            id: 'p1',
            name: 'Порт 5002',
            url: 'http://127.0.0.1:5002',
          ),
        ],
      );
      await storage.save(data);

      final loaded = await storage.load();
      expect(loaded, isNotNull);
      expect(loaded!.activeProfileId, 'p1');
      expect(loaded.profiles.single.url, 'http://127.0.0.1:5002');
    });
  });

  group(
    'ServerConnectionsController startup, switching, caches and auth token',
    () {
      test(
        'CLI --url saves/updates local profile and skips connect screen',
        () async {
          final storage = _FakeConnectionsStorage();
          final container = ProviderContainer(
            overrides: [
              serverConnectionsProvider.overrideWith(
                () => ServerConnectionsController(
                  storage: storage,
                  pinger: (_, {apiToken}) async =>
                      const ServerPingResult(ServerPingStatus.offline),
                ),
              ),
            ],
          );
          addTearDown(container.dispose);

          await container
              .read(serverConnectionsProvider.notifier)
              .resolveStartup(cliUrl: 'http://127.0.0.1:5123/');

          final state = container.read(serverConnectionsProvider);
          expect(state.isInitialized, isTrue);
          expect(state.needsServerSelection, isFalse);
          expect(state.activeProfile?.url, 'http://127.0.0.1:5123');
          expect(state.activeProfile?.isLocalAuto, isTrue);
          expect(container.read(apiBaseUrlProvider), 'http://127.0.0.1:5123');
          expect(storage.stored?.profiles.single.name, 'Локальный сервер');
        },
      );

      test(
        'auto-discovers local server on first run when no profiles exist',
        () async {
          final storage = _FakeConnectionsStorage(
            discovered: const [
              'http://127.0.0.1:5055',
              'http://127.0.0.1:5000',
            ],
          );
          final container = ProviderContainer(
            overrides: [
              serverConnectionsProvider.overrideWith(
                () => ServerConnectionsController(
                  storage: storage,
                  pinger: (url, {apiToken}) async =>
                      url == 'http://127.0.0.1:5055'
                      ? const ServerPingResult(ServerPingStatus.online)
                      : const ServerPingResult(ServerPingStatus.offline),
                ),
              ),
            ],
          );
          addTearDown(container.dispose);

          await container
              .read(serverConnectionsProvider.notifier)
              .resolveStartup();

          final state = container.read(serverConnectionsProvider);
          expect(state.needsServerSelection, isFalse);
          expect(state.activeProfile?.url, 'http://127.0.0.1:5055');
          expect(container.read(apiBaseUrlProvider), 'http://127.0.0.1:5055');
        },
      );

      test(
        'shows ServerConnectView when no saved or local server responds',
        () async {
          final storage = _FakeConnectionsStorage();
          final container = ProviderContainer(
            overrides: [
              serverConnectionsProvider.overrideWith(
                () => ServerConnectionsController(
                  storage: storage,
                  pinger: (_, {apiToken}) async =>
                      const ServerPingResult(ServerPingStatus.offline),
                ),
              ),
            ],
          );
          addTearDown(container.dispose);

          await container
              .read(serverConnectionsProvider.notifier)
              .resolveStartup();

          final state = container.read(serverConnectionsProvider);
          expect(state.isInitialized, isTrue);
          expect(state.needsServerSelection, isTrue);
        },
      );

      test('switchToProfile updates URL/token, clears all in-memory caches and bumps epoch', () async {
        final storage = _FakeConnectionsStorage(
          stored: const ServerConnectionsData(
            activeProfileId: 'srv1',
            profiles: [
              ServerProfile(
                id: 'srv1',
                name: 'Локальный сервер',
                url: 'http://127.0.0.1:5000',
                isLocalAuto: true,
              ),
              ServerProfile(
                id: 'srv2',
                name: 'Домашний NAS',
                url: 'https://192.168.1.50:5002',
                apiToken: 'tsk_live_abc',
              ),
            ],
          ),
        );
        final container = ProviderContainer(
          overrides: [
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
            .resolveStartup();

        // Seed in-memory caches before switching
        container.read(homeCacheProvider).set(homeKey, [_sampleItem('1')]);
        container.read(mediaDetailCacheProvider).set('1', _sampleDetail('1'));
        final prevEpoch = container.read(serverSessionEpochProvider);

        await container
            .read(serverConnectionsProvider.notifier)
            .switchToProfile('srv2');

        expect(
          container.read(serverConnectionsProvider).activeProfileId,
          'srv2',
        );
        expect(container.read(apiBaseUrlProvider), 'https://192.168.1.50:5002');
        expect(container.read(apiTokenProvider), 'tsk_live_abc');
        expect(container.read(homeCacheProvider).peek(homeKey), isNull);
        expect(container.read(mediaDetailCacheProvider).peek('1'), isNull);
        expect(container.read(serverSessionEpochProvider), prevEpoch + 1);
        await container
            .read(serverConnectionsProvider.notifier)
            .deleteProfile('srv2');
        final detached = container.read(serverConnectionsProvider);
        expect(detached.activeProfile, isNull);
        expect(detached.needsServerSelection, isTrue);
        expect(storage.stored?.activeProfileId, isNull);
        expect(storage.stored?.profiles.single.id, 'srv1');
        await container
            .read(serverConnectionsProvider.notifier)
            .resolveStartup();
        expect(
          container.read(serverConnectionsProvider).needsServerSelection,
          isTrue,
        );
        expect(container.read(apiBaseUrlProvider), kDefaultLocalServerUrl);
        expect(container.read(apiTokenProvider), isNull);
      });

      test(
        'only changes to the effective identity advance the epoch',
        () async {
          const url = 'https://fixture.invalid';
          final storage = _FakeConnectionsStorage(
            stored: const ServerConnectionsData(
              activeProfileId: 'a',
              profiles: [
                ServerProfile(
                  id: 'a',
                  name: 'A',
                  url: url,
                  apiToken: 'fixture-a',
                ),
                ServerProfile(
                  id: 'b',
                  name: 'B',
                  url: url,
                  apiToken: 'fixture-a',
                ),
              ],
            ),
          );
          var pingStatus = ServerPingStatus.online;
          final container = ProviderContainer.test(
            overrides: [
              serverConnectionsProvider.overrideWith(
                () => ServerConnectionsController(
                  storage: storage,
                  pinger: (_, {apiToken}) async => ServerPingResult(pingStatus),
                ),
              ),
            ],
          );
          final connections = container.read(
            serverConnectionsProvider.notifier,
          );
          await connections.resolveStartup();
          final epoch = container.read(serverSessionEpochProvider);
          final initialClient = container.read(apiClientProvider);
          final initialCache = container.read(mediaDetailCacheProvider);
          initialCache.set('same', _sampleDetail('same'));

          await connections.connectAndSaveProfile(
            url: 'https://FIXTURE.invalid:443/',
            name: 'Renamed',
            editingProfileId: 'a',
            apiToken: ' fixture-a ',
          );
          await connections.switchToProfile('a');
          pingStatus = ServerPingStatus.offline;
          await connections.resolveStartup();
          expect(
            container.read(serverConnectionsProvider).needsServerSelection,
            isFalse,
          );
          expect(container.read(serverSessionEpochProvider), epoch);
          expect(container.read(apiClientProvider), same(initialClient));
          expect(
            container.read(mediaDetailCacheProvider).peek('same'),
            isNotNull,
          );

          final failed = await connections.switchToProfile('b');
          expect(failed?.status, ServerPingStatus.offline);
          expect(storage.stored?.activeProfileId, 'a');
          expect(container.read(serverSessionEpochProvider), epoch);
          expect(container.read(apiClientProvider), same(initialClient));
          expect(
            container.read(mediaDetailCacheProvider).peek('same'),
            isNotNull,
          );
          pingStatus = ServerPingStatus.online;
          await connections.switchToProfile('b');
          expect(container.read(serverSessionEpochProvider), epoch + 1);
          expect(container.read(apiClientProvider), isNot(same(initialClient)));
          expect(container.read(mediaDetailCacheProvider).peek('same'), isNull);

          await connections.setActiveProfileApiToken('fixture-b');
          expect(container.read(serverSessionEpochProvider), epoch + 2);
          expect(
            container.read(apiClientProvider).authHeaders['Authorization'],
            'Bearer fixture-b',
          );
          await connections.setActiveProfileApiToken(null);
          expect(container.read(serverSessionEpochProvider), epoch + 3);
          expect(container.read(apiClientProvider).authHeaders, isEmpty);

          await connections.deleteProfile('b');
          expect(container.read(serverSessionEpochProvider), epoch + 4);
          await connections.deleteProfile('a');
          expect(container.read(serverSessionEpochProvider), epoch + 4);
          expect(container.read(apiTokenProvider), isNull);
          expect(
            container.read(serverConnectionsProvider).needsServerSelection,
            isTrue,
          );
        },
      );

      test('publishes the new epoch and credentials together', () async {
        final container = ProviderContainer.test(
          overrides: [
            serverConnectionsProvider.overrideWith(
              () => ServerConnectionsController(
                storage: _FakeConnectionsStorage(),
                pinger: (_, {apiToken}) async =>
                    const ServerPingResult(ServerPingStatus.online),
              ),
            ),
          ],
        );
        final connections = container.read(serverConnectionsProvider.notifier);
        await connections.connectAndSaveProfile(
          url: 'https://fixture-a.invalid',
          apiToken: 'fixture-a',
        );
        final observed = <(String, String?, int)>[];
        container.listen(apiClientProvider, (_, api) {
          observed.add((
            api.dio.options.baseUrl,
            api.apiToken,
            container.read(serverSessionEpochProvider),
          ));
        });
        await connections.connectAndSaveProfile(
          url: 'https://fixture-b.invalid',
          apiToken: 'fixture-b',
        );
        await container.pump();
        expect(observed, [('https://fixture-b.invalid', 'fixture-b', 2)]);
      });

      test(
        'canonical API base paths participate in the profile identity',
        () async {
          final container = ProviderContainer.test(
            overrides: [
              serverConnectionsProvider.overrideWith(
                () => ServerConnectionsController(
                  storage: _FakeConnectionsStorage(),
                  pinger: (_, {apiToken}) async =>
                      const ServerPingResult(ServerPingStatus.online),
                ),
              ),
            ],
          );
          final connections = container.read(
            serverConnectionsProvider.notifier,
          );
          await connections.connectAndSaveProfile(
            url: 'https://fixture.invalid/one',
          );
          final id = container.read(serverConnectionsProvider).activeProfileId;
          final epoch = container.read(serverSessionEpochProvider);
          await connections.connectAndSaveProfile(
            url: 'https://FIXTURE.invalid:443/one/',
            editingProfileId: id,
          );
          expect(container.read(serverSessionEpochProvider), epoch);
          await connections.connectAndSaveProfile(
            url: 'https://fixture.invalid/two',
            editingProfileId: id,
          );
          expect(container.read(serverSessionEpochProvider), epoch + 1);
          expect(
            container.read(apiClientProvider).absoluteUrl('/api/media'),
            'https://fixture.invalid/two/api/media',
          );
        },
      );

      test(
        'a failed web reprobe keeps the session until explicit detach',
        () async {
          const origin = 'https://fixture.invalid';
          var pingStatus = ServerPingStatus.online;
          final container = ProviderContainer.test(
            overrides: [
              serverConnectionsProvider.overrideWith(
                () => ServerConnectionsController(
                  storage: _FakeConnectionsStorage(),
                  pinger: (_, {apiToken}) async => ServerPingResult(pingStatus),
                ),
              ),
            ],
          );
          final connections = container.read(
            serverConnectionsProvider.notifier,
          );
          await connections.resolveStartup(webOrigin: origin);
          final epoch = container.read(serverSessionEpochProvider);
          final client = container.read(apiClientProvider);

          pingStatus = ServerPingStatus.unauthorized;
          await connections.resolveStartup(webOrigin: origin);
          expect(container.read(serverSessionEpochProvider), epoch);
          expect(container.read(apiClientProvider), same(client));
          expect(
            container.read(serverConnectionsProvider).needsServerSelection,
            isFalse,
          );

          await connections.openServerSelector();
          expect(container.read(serverSessionEpochProvider), epoch + 1);
          expect(
            container.read(serverConnectionsProvider).needsServerSelection,
            isTrue,
          );
          await connections.closeServerSelector();
          expect(container.read(serverSessionEpochProvider), epoch + 2);
          expect(container.read(apiBaseUrlProvider), origin);
          expect(
            container.read(serverConnectionsProvider).needsServerSelection,
            isFalse,
          );
        },
      );

      test('apiToken propagates to TsundokuApi Dio requests and JobsClient SSE stream', () async {
        final adapter = _RecordingAdapter();
        final dio = Dio(
          BaseOptions(
            baseUrl: 'https://192.168.1.50:5000',
            headers: TsundokuApi.authHeadersForToken('tsk_live_xyz'),
          ),
        )..httpClientAdapter = adapter;
        final api = TsundokuApi(dio, apiToken: 'tsk_live_xyz');

        await api.getSources();
        expect(
          adapter.requests.single.headers['Authorization'],
          'Bearer tsk_live_xyz',
        );
        expect(adapter.requests.single.headers['X-Api-Key'], 'tsk_live_xyz');

        final container = ProviderContainer(
          overrides: [apiClientProvider.overrideWithValue(api)],
        );
        addTearDown(container.dispose);

        final jobsCtrl = container.read(jobsClientProvider.notifier)
          ..attachApi(api);
        jobsCtrl.connect();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        jobsCtrl.disconnect();

        final sseReq = adapter.requests.firstWhere(
          (r) => r.path == '/api/jobs/stream',
        );
        expect(sseReq.headers['Authorization'], 'Bearer tsk_live_xyz');
        expect(sseReq.headers['X-Api-Key'], 'tsk_live_xyz');
      });

      testWidgets(
        'TsundokuImage passes Authorization and X-Api-Key headers from apiTokenProvider',
        (tester) async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                apiBaseUrlProvider.overrideWith(
                  () => ApiBaseUrlController('https://192.168.1.50:5000'),
                ),
                apiTokenProvider.overrideWith(
                  () => ApiTokenController('tsk_live_img'),
                ),
              ],
              child: const MaterialApp(
                home: TsundokuImage(src: '/media-assets/1/cover/thumb.webp'),
              ),
            ),
          );

          final image = tester.widget<Image>(find.byType(Image));
          final provider = image.image;
          expect(
            provider is ResizeImage ? provider.imageProvider : provider,
            AuthenticatedCoverImage(
              'https://192.168.1.50:5000/media-assets/1/cover/thumb.webp',
              {
                'Authorization': 'Bearer tsk_live_img',
                'X-Api-Key': 'tsk_live_img',
              },
            ),
          );
        },
      );

      testWidgets('TsundokuImage omits credentials over remote HTTP', (
        tester,
      ) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              apiBaseUrlProvider.overrideWith(
                () => ApiBaseUrlController('http://192.168.1.50:5000'),
              ),
              apiTokenProvider.overrideWith(
                () => ApiTokenController('fixture-image-token'),
              ),
            ],
            child: const MaterialApp(
              home: TsundokuImage(src: '/media-assets/1/cover/thumb.webp'),
            ),
          ),
        );
        final provider = tester.widget<Image>(find.byType(Image)).image;
        final net =
            (provider is ResizeImage ? provider.imageProvider : provider)
                as NetworkImage;
        expect(net.headers, isNull);
      });
    },
  );

  group('TsundokuRoot & ServerConnectView widget flow', () {
    testWidgets(
      'narrow cards keep actions below the address and show denied access',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        const profile = ServerProfile(
          id: 'remote',
          name: 'My remote library',
          url: 'https://a-long-name.example.invalid/server',
        );
        final storage = _FakeConnectionsStorage(
          stored: const ServerConnectionsData(
            activeProfileId: 'remote',
            profiles: [profile],
          ),
        );
        final denied = ServerPingResult(
          ServerPingStatus.forbidden,
          '${t.profileFlow.sourcesDenied} Missing scope.',
        );
        final container = ProviderContainer.test(
          overrides: [
            serverConnectionsProvider.overrideWith(
              () => ServerConnectionsController(
                storage: storage,
                pinger: (_, {apiToken}) async => denied,
              ),
            ),
          ],
        );
        await container
            .read(serverConnectionsProvider.notifier)
            .resolveStartup();
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              home: Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(1.5)),
                  child: const ServerConnectView(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text(t.profileFlow.forbidden), findsOneWidget);
        expect(find.text(t.serverConnect.needsToken), findsNothing);
        expect(find.text(denied.errorMessage!), findsNWidgets(2));
        final address = tester.getRect(
          find.byWidgetPredicate((w) => w is Text && w.data == profile.url),
        );
        expect(address.width, greaterThan(180));
        final connect = find.text(t.serverConnect.connect);
        expect(tester.getTopLeft(connect).dy, greaterThan(address.bottom));
        await tester.tap(connect);
        await tester.pumpAndSettle();
        expect(
          container.read(serverConnectionsProvider).needsServerSelection,
          isTrue,
        );
        expect(find.text(denied.errorMessage!), findsNWidgets(2));
      },
    );

    testWidgets(
      'renders ServerConnectView inside the debug overlay when offline',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final storage = _FakeConnectionsStorage();
        final ctrl = ServerConnectionsController(
          storage: storage,
          pinger: (_, {apiToken}) async => const ServerPingResult(
            ServerPingStatus.offline,
            'Сервер недоступен',
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [serverConnectionsProvider.overrideWith(() => ctrl)],
            child: TsundokuRoot(
              debugOverlayBuilder: buildDebugAgentationOverlay(
                mcpEnabled: false,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(ServerConnectView), findsOneWidget);
        expect(
          find.ancestor(
            of: find.byType(ServerConnectView),
            matching: find.byType(FlutterAgentation),
          ),
          findsOneWidget,
        );
        expect(find.text('Подключение к серверу Tsundoku'), findsOneWidget);
        expect(find.text('Подключиться и сохранить'), findsOneWidget);
        expect(find.text('Искать локальный сервер'), findsOneWidget);
      },
    );
  });

  group('defaultServerPinger', () {
    test(
      'distinguishes bad credentials from denial of the sources request',
      () async {
        Future<ServerPingResult> probe(int code, String body) =>
            defaultServerPinger(
              'https://fixture.invalid',
              apiToken: 'synthetic-token',
              adapter: _RecordingAdapter(status: code, body: body),
            );
        expect((await probe(200, '[]')).isOnline, isTrue);
        for (final body in ['<html>Login</html>', '{', '{}', '[1]']) {
          expect((await probe(200, body)).isOnline, isFalse);
        }
        final unauthorized = await probe(401, '{}');
        expect(unauthorized.isUnauthorized, isTrue);
        expect(unauthorized.errorMessage, t.serverConnect.tokenRequired);
        final denied = await probe(403, '{"detail":"Missing scope."}');
        expect(denied.status, ServerPingStatus.forbidden);
        expect(denied.isUnauthorized, isFalse);
        expect(denied.isOnline, isFalse);
        expect(
          denied.errorMessage,
          '${t.profileFlow.sourcesDenied} Missing scope.',
        );
        for (final body in ['invalid', '{"detail":"Bearer synthetic-token"}']) {
          expect(
            (await probe(403, body)).errorMessage,
            t.profileFlow.sourcesDenied,
          );
        }
      },
    );

    test('remote HTTP does not transmit a saved token', () async {
      final adapter = _RecordingAdapter();
      final result = await defaultServerPinger(
        'http://nas.example:5000',
        apiToken: 'test-token',
        adapter: adapter,
      );
      expect(result.isUnauthorized, isTrue);
      expect(adapter.requests, isEmpty);
      expect(
        normalizeServerUrl('nas.example:5000'),
        'https://nas.example:5000',
      );
    });

    test(
      'checks /api/settings/sources first without hitting /api/system/sources',
      () async {
        final adapter = _RecordingAdapter();
        final res = await defaultServerPinger(
          'http://127.0.0.1:5000',
          adapter: adapter,
        );
        expect(res.isOnline, isTrue);
        expect(adapter.requests.length, 1);
        expect(adapter.requests.single.path, '/api/settings/sources');
      },
    );
  });
}
