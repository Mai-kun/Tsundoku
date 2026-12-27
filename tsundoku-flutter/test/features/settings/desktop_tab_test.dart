import 'dart:async';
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
import 'package:tsundoku_flutter/shared/i18n/index.dart' as app;
import 'package:tsundoku_flutter/shared/platform/platform.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/ui/badge.dart';
import 'package:tsundoku_flutter/shared/ui/confirm_dialog.dart';
import 'package:tsundoku_flutter/shared/ui/toast.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';

class _FakePlatformService implements PlatformService {
  bool windowClosed = false;
  Future<void>? closeGate;
  int closeCalls = 0;

  @override
  Future<void> closeWindow() async {
    closeCalls++;
    await closeGate;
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
}

class _CapturingAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  Completer<bool>? closeSave;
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

    if (path == '/api/settings/unified' && options.method == 'PATCH') {
      final accepted = await closeSave?.future ?? true;
      return ResponseBody.fromString(
        jsonEncode(options.data),
        accepted ? 200 : 400,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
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

class _MemoryConnectionsStorage implements ServerConnectionsStorage {
  ServerConnectionsData? data;
  Future<void>? saveGate;
  int saves = 0;

  _MemoryConnectionsStorage(this.data);

  @override
  Future<ServerConnectionsData?> load() async => data;

  @override
  Future<void> save(ServerConnectionsData next) async {
    saves++;
    await saveGate;
    data = next;
  }

  @override
  Future<List<String>> discoverLocalUrls() async => const [
    'http://127.0.0.1:5000',
  ];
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
      home: const Scaffold(body: DesktopTab()),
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

  testWidgets(
    'DesktopTab renders servers, client exit and remembered choices without a local server',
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
      expect(find.text('Добавить сервер'), findsOneWidget);

      expect(find.text('Действие при закрытии окна'), findsOneWidget);
      expect(find.text('Сворачивать в трей'), findsNothing);
      expect(find.text('Полный выход'), findsNothing);

      expect(find.text('Запомненные подтверждения'), findsOneWidget);
      expect(find.text('Закрыть Tsundoku'), findsOneWidget);
    },
  );

  testWidgets(
    'remote window settings explain exit without altering local preferences',
    (tester) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'tsundoku_on_close_action',
        OnCloseActionPref.tray.wire,
      );
      final storage = _MemoryConnectionsStorage(null);
      final container = ProviderContainer.test(
        overrides: [
          serverConnectionsProvider.overrideWith(
            () => ServerConnectionsController(storage: storage),
          ),
        ],
      );
      await container
          .read(serverConnectionsProvider.notifier)
          .resolveStartup(cliUrl: 'https://remote.invalid');
      await tester.binding.setSurfaceSize(const Size(1440, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
            home: const Scaffold(
              body: DesktopTab(section: DesktopTabSection.window),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Закрывается только клиент. Сервер продолжает работать.'),
        findsOneWidget,
      );
      expect(find.text('Спрашивать при закрытии (по умолчанию)'), findsNothing);
      expect(find.text('Сворачивать в трей'), findsNothing);
      expect(find.text('Полный выход'), findsNothing);
      expect(find.text('Запомненные подтверждения'), findsOneWidget);
      expect(
        prefs.getString('tsundoku_on_close_action'),
        OnCloseActionPref.tray.wire,
      );
    },
  );

  testWidgets(
    'local close changes wait for one narrow patch and roll back on rejection',
    (tester) async {
      final adapter = _CapturingAdapter()..closeSave = Completer<bool>();
      final ctrl = ServerConnectionsController(
        storage: _MemoryConnectionsStorage(null),
        pinger: (_, {apiToken}) async =>
            const ServerPingResult(ServerPingStatus.online),
      );
      final container = ProviderContainer.test(
        overrides: [
          apiClientProvider.overrideWithValue(
            TsundokuApi(
              Dio(BaseOptions(baseUrl: 'http://127.0.0.1:5000'))
                ..httpClientAdapter = adapter,
            ),
          ),
          serverConnectionsProvider.overrideWith(() => ctrl),
        ],
      );
      await container
          .read(serverConnectionsProvider.notifier)
          .resolveStartup(cliUrl: 'http://127.0.0.1:5000');
      await tester.binding.setSurfaceSize(const Size(1440, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
            home: const Scaffold(body: DesktopTab()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Сворачивать в трей'), findsOneWidget);
      await tester.tap(find.text('Спрашивать при закрытии (по умолчанию)'));
      await tester.pumpAndSettle();
      expect(adapter.requests, isEmpty);
      await tester.tap(find.text('Полный выход'));
      await tester.pumpAndSettle();
      expect(container.read(serverConnectionsProvider).isLocalServer, isTrue);
      expect(container.read(toastStoreProvider), isEmpty);
      expect(adapter.requests.single.method, 'PATCH');
      expect(adapter.requests.single.data, {
        'window': {'closeBehavior': 'exit'},
      });
      adapter.closeSave!.complete(false);
      await tester.pumpAndSettle();
      expect(
        container.read(uiSettingsProvider).onCloseAction,
        OnCloseActionPref.ask,
      );
      expect(container.read(toastStoreProvider).single.type, ToastType.error);
      expect(adapter.requests, hasLength(1));
      expect(
        (await SharedPreferences.getInstance()).containsKey(
          'tsundoku_on_close_action',
        ),
        isFalse,
      );
      adapter.closeSave = null;
      await tester.tap(find.text('Полный выход'));
      await tester.pumpAndSettle();
      expect(
        container.read(uiSettingsProvider).onCloseAction,
        OnCloseActionPref.exit,
      );
      expect(container.read(toastStoreProvider).last.type, ToastType.success);
      expect(adapter.requests.map((req) => req.method), ['PATCH', 'PATCH']);
    },
  );

  testWidgets(
    'DesktopTab lists profiles with active badge and switches in 1 click',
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
              url: 'https://nas.example',
              apiToken: 'tsk_live_nas',
            ),
          ],
        ),
      );
      var pings = 0;
      var denied = false;
      final ctrl = ServerConnectionsController(
        storage: storage,
        pinger: (url, {apiToken}) async {
          pings++;
          if (denied) {
            return const ServerPingResult(
              ServerPingStatus.forbidden,
              'Missing permission',
            );
          }
          return const ServerPingResult(ServerPingStatus.online);
        },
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
            home: const Scaffold(body: DesktopTab()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Локальный сервер'), findsOneWidget);
      expect(find.text('Домашний NAS'), findsOneWidget);
      final active = find.ancestor(
        of: find.text('Активен'),
        matching: find.byType(TsundokuBadge),
      );
      expect(tester.widget<TsundokuBadge>(active).tone, BadgeTone.success);
      expect(find.text('Переключиться'), findsOneWidget);

      BoxDecoration profile(String id) {
        final row = tester.firstWidget<Container>(
          find.descendant(
            of: find.byKey(ValueKey(id)),
            matching: find.byType(Container),
          ),
        );
        return row.decoration! as BoxDecoration;
      }

      final roles = TsundokuTheme.of(tester.element(active)).roles;
      expect(profile('local').color, roles.selected);
      expect(profile('nas').color, roles.card);
      expect(profile('local').border, Border.all(color: roles.line));
      expect(profile('nas').border, profile('local').border);

      final probesOnStartup = pings;
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('local')),
          matching: find.byTooltip('Редактировать'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField).first,
        'Мой локальный сервер',
      );
      await tester.tap(find.text('Подключиться и сохранить'));
      await tester.pumpAndSettle();
      expect(find.text('Мой локальный сервер'), findsOneWidget);
      expect(pings, probesOnStartup);

      final savesOnStartup = storage.saves;
      final switchButton = find.widgetWithText(OutlinedButton, 'Переключиться');
      denied = true;
      await tester.tap(switchButton);
      await tester.pumpAndSettle();
      expect(storage.saves, savesOnStartup);
      expect(
        container.read(serverConnectionsProvider).activeProfileId,
        'local',
      );
      expect(
        container.read(toastStoreProvider).last.description,
        'Missing permission',
      );

      denied = false;
      final gate = Completer<void>();
      storage.saveGate = gate.future;
      await tester.tap(switchButton);
      await tester.tap(switchButton);
      await tester.pump();

      expect(storage.saves, savesOnStartup + 1);
      expect(pings, probesOnStartup + 2);
      expect(
        container.read(serverConnectionsProvider).activeProfileId,
        'local',
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      gate.complete();
      await tester.pumpAndSettle();

      expect(container.read(serverConnectionsProvider).activeProfileId, 'nas');
      expect(container.read(apiBaseUrlProvider), 'https://nas.example');
      expect(container.read(apiTokenProvider), 'tsk_live_nas');

      denied = true;
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('nas')),
          matching: find.byTooltip('Удалить'),
        ),
      );
      await tester.pump();
      final confirmation = container.read(confirmDialogProvider).current;
      expect(confirmation?.request.allowRemember, isFalse);
      await container
          .read(confirmDialogProvider.notifier)
          .settle(true, ConfirmRemember.none);
      await tester.pumpAndSettle();
      expect(storage.data?.activeProfileId, isNull);
      expect(storage.data?.profiles.single.id, 'local');
      expect(
        container.read(serverConnectionsProvider).needsServerSelection,
        isTrue,
      );
      expect(pings, probesOnStartup + 2);
    },
  );

  testWidgets(
    'new connection binds tokens to the draft origin and honors cancel',
    (tester) async {
      final storage = _MemoryConnectionsStorage(null);
      final probes = <String>[];
      final controller = ServerConnectionsController(
        storage: storage,
        pinger: (url, {apiToken}) async {
          probes.add(url);
          expect(apiToken, isNull);
          return const ServerPingResult(ServerPingStatus.online);
        },
      );
      await tester.binding.setSurfaceSize(const Size(1200, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildSubject(connectionsController: controller));
      await tester.pumpAndSettle();
      final t = app.translationsFor(app.Locale.ru);
      final labels = t.serverConnect;
      Future<void> tap(Finder finder) async {
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.text(labels.addServer));
      await tap(find.text(labels.connectAndSave));
      expect(find.text(labels.enterUrl), findsOneWidget);
      await tap(find.text(labels.cancel));
      expect(storage.saves, 0);
      expect(probes, isEmpty);

      await tap(find.text(labels.addServer));
      final fields = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.at(0), 'Fixture');
      await tester.enterText(fields.at(1), 'https://origin.example');
      await tester.enterText(fields.at(2), 'synthetic');
      expect(tester.widget<TextField>(fields.at(2)).obscureText, isTrue);
      await tap(find.byTooltip(t.appearance.showSecret));
      expect(tester.widget<TextField>(fields.at(2)).obscureText, isFalse);
      await tap(find.byTooltip(t.appearance.hideSecret));
      await tester.enterText(fields.at(1), 'https://other.example');
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(fields.at(2)).controller!.text, isEmpty);
      await tap(find.text(labels.connectAndSave));
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Fixture'), findsOneWidget);
      expect(storage.saves, 1);
      expect(storage.data?.profiles.single.apiToken, isNull);
      expect(probes, ['https://other.example']);
    },
  );

  testWidgets('DesktopTab updates the remembered count while it is open', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildSubject());
    await tester.pumpAndSettle();
    final clear = find.widgetWithText(
      OutlinedButton,
      'Сбросить запомненные решения',
    );
    expect(tester.widget<OutlinedButton>(clear).onPressed, isNull);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(DesktopTab)),
    );
    final confirmations = container.read(confirmDialogProvider.notifier);
    final decision = confirmations.request(
      const ConfirmRequest(key: 'remove-entry', title: 'Remove entry?'),
    );
    await tester.pump();
    await confirmations.settle(true, ConfirmRemember.forever);
    expect(await decision, isTrue);
    await tester.pumpAndSettle();
    expect(tester.widget<OutlinedButton>(clear).onPressed, isNotNull);

    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(tester.widget<OutlinedButton>(clear).onPressed, isNull);
  });

  testWidgets(
    'DesktopTab closes the client without shutting down the remote server',
    (tester) async {
      final adapter = _CapturingAdapter();
      final closeGate = Completer<void>();
      fakePlatform.closeGate = closeGate.future;
      await tester.binding.setSurfaceSize(const Size(1440, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Закрыть Tsundoku'));
      await tester.tap(find.text('Закрыть Tsundoku'));
      await tester.pump();
      expect(fakePlatform.closeCalls, 1);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      closeGate.complete();
      await tester.pumpAndSettle();

      expect(
        adapter.requests.any((r) => r.path.contains('/api/system/shutdown')),
        isFalse,
      );
      expect(fakePlatform.windowClosed, isTrue);
    },
  );
}
