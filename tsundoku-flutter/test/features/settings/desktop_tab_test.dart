import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/features/settings/tabs/desktop_tab.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/server_connections.dart';
import 'package:tsundoku_flutter/shared/platform/platform.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';

class _FakePlatformService implements PlatformService {
  bool windowClosed = false;

  @override
  Future<void> closeWindow() async {
    windowClosed = true;
  }

  @override
  Future<WindowGeometry?> getWindowGeometry() async => null;

  @override
  Future<void> applyWindowGeometry(dynamic geometry) async {}

  @override
  Future<List<Rect>> getDisplayBounds() async => const <Rect>[];

  @override
  VoidCallback addWindowGeometryListener(VoidCallback onChanged) => () {};

  @override
  Future<void> initWindow({dynamic initialGeometry}) async {}
  @override
  Future<void> setPreventClose(bool prevent) async {}
  @override
  VoidCallback addWindowCloseListener(VoidCallback onClose) => () {};
  @override
  Future<void> copyText(String text) async {}
  @override
  Future<void> copyImagePng(Uint8List pngBytes) async {}
  @override
  Future<({Uint8List bytes, String mimeType})?> pasteImage() async => null;
  @override
  Future<void> saveFile({required String suggestedName, required Uint8List bytes}) async {}
  @override
  Future<({String name, Uint8List bytes})?> pickFile() async => null;
  @override
  Future<void> openExternalUrl(String url) async {}
}

class _CapturingAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  Map<String, dynamic> appSettingsResponse = {
    'launchMode': 'app_window',
    'closeAction': 'minimize_to_tray',
  };

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final path = options.path;

    if (path.contains('/api/settings/app')) {
      if (options.method == 'PUT') {
        final body = options.data is Map
            ? options.data as Map
            : jsonDecode(options.data.toString()) as Map;
        appSettingsResponse = Map<String, dynamic>.from(body);
      }
      return ResponseBody.fromString(
        jsonEncode(appSettingsResponse),
        200,
        headers: {Headers.contentTypeHeader: ['application/json']},
      );
    }

    return ResponseBody.fromString(
      '{}',
      200,
      headers: {Headers.contentTypeHeader: ['application/json']},
    );
  }

  @override
  void close({bool force = false}) {}
}

class _MemoryConnectionsStorage implements ServerConnectionsStorage {
  ServerConnectionsData? data;

  _MemoryConnectionsStorage(this.data);

  @override
  Future<ServerConnectionsData?> load() async => data;

  @override
  Future<void> save(ServerConnectionsData next) async {
    data = next;
  }

  @override
  Future<List<String>> discoverLocalUrls() async =>
      const ['http://127.0.0.1:5000'];
}

Widget _buildSubject({
  _CapturingAdapter? adapter,
  ServerConnectionsController? connectionsController,
}) {
  final dio = Dio()..httpClientAdapter = adapter ?? _CapturingAdapter();
  return ProviderScope(
    overrides: [
      apiClientProvider.overrideWithValue(TsundokuApi(dio)),
      if (connectionsController != null)
        serverConnectionsProvider.overrideWith(() => connectionsController),
    ],
    child: MaterialApp(
      theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
      home: const Scaffold(
        body: DesktopTab(),
      ),
    ),
  );
}

void main() {
  late _FakePlatformService fakePlatform;
  late PlatformService prevPlatform;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fakePlatform = _FakePlatformService();
    prevPlatform = platformService;
    platformService = fakePlatform;
  });

  tearDown(() {
    platformService = prevPlatform;
  });

  testWidgets('DesktopTab renders servers, 3 close options (ask default), and omits browser mode',
      (tester) async {
    final adapter = _CapturingAdapter();
    await tester.binding.setSurfaceSize(const Size(1440, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    expect(find.text('Режим отображения интерфейса'), findsNothing);
    expect(find.text('Окно приложения'), findsNothing);
    expect(find.text('Вкладка браузера'), findsNothing);

    expect(find.text('Серверы и подключения'), findsOneWidget);
    expect(find.text('+ Добавить сервер'), findsOneWidget);

    expect(find.text('Действие при закрытии окна'), findsOneWidget);
    expect(find.text('Спрашивать при закрытии (по умолчанию)'), findsOneWidget);
    expect(find.text('Сворачивать в трей'), findsOneWidget);
    expect(find.text('Полный выход'), findsOneWidget);

    expect(find.text('Запомненные подтверждения'), findsOneWidget);
    expect(find.text('Остановить Tsundoku (Выход)'), findsOneWidget);
  });

  testWidgets('DesktopTab changes close behavior and persists in UiSettings',
      (tester) async {
    final adapter = _CapturingAdapter();
    await tester.binding.setSurfaceSize(const Size(1440, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Полный выход'));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('tsundoku_on_close_action'), OnCloseActionPref.exit.wire);
    expect(
      adapter.requests.any((r) => r.path.contains('/api/settings/app') && r.method == 'PUT'),
      isTrue,
    );
  });

  testWidgets('DesktopTab lists profiles with active badge and switches in 1 click',
      (tester) async {
    final storage = _MemoryConnectionsStorage(
      const ServerConnectionsData(
        activeProfileId: 'local',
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
            url: 'http://192.168.1.50:5000',
            apiToken: 'tsk_live_nas',
          ),
        ],
      ),
    );
    final ctrl = ServerConnectionsController(
      storage: storage,
      pinger: (url, {apiToken}) async =>
          const ServerPingResult(ServerPingStatus.online),
    );

    final dio = Dio()..httpClientAdapter = _CapturingAdapter();
    final container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(TsundokuApi(dio)),
        serverConnectionsProvider.overrideWith(() => ctrl),
      ],
    );
    addTearDown(container.dispose);

    await container.read(serverConnectionsProvider.notifier).resolveStartup();

    await tester.binding.setSurfaceSize(const Size(1440, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
          home: const Scaffold(
            body: DesktopTab(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Локальный сервер'), findsOneWidget);
    expect(find.text('Домашний NAS'), findsOneWidget);
    expect(find.text('Активен'), findsOneWidget);
    expect(find.text('Переключиться'), findsOneWidget);

    await tester.tap(find.text('Переключиться'));
    await tester.pumpAndSettle();

    expect(container.read(serverConnectionsProvider).activeProfileId, 'nas');
    expect(container.read(apiBaseUrlProvider), 'http://192.168.1.50:5000');
    expect(container.read(apiTokenProvider), 'tsk_live_nas');
  });

  testWidgets('DesktopTab exit app calls shutdown and closeWindow',
      (tester) async {
    final adapter = _CapturingAdapter();
    await tester.binding.setSurfaceSize(const Size(1440, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Остановить Tsundoku (Выход)'));
    await tester.pumpAndSettle();

    expect(adapter.requests.any((r) => r.path.contains('/api/system/shutdown')), isTrue);
    expect(fakePlatform.windowClosed, isTrue);
  });
}
