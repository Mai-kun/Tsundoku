import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/features/settings/tabs/update_tab.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/network_activity.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart' as app;
import 'package:tsundoku_flutter/shared/platform/platform.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/ui/context_menu_controller.dart';
import 'package:tsundoku_flutter/shared/utils/app_version.dart';

class _LinkPlatform extends Fake implements PlatformService {
  final opened = <String>[];

  @override
  Future<void> openExternalUrl(String url) async => opened.add(url);
}

_LinkPlatform _captureLinks() {
  final previous = platformService;
  final platform = _LinkPlatform();
  platformService = platform;
  addTearDown(() => platformService = previous);
  return platform;
}

class _CapturingAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  int storageCallCount = 0;
  int progressCallCount = 0;
  int progressFailures = 0;
  Completer<void>? checkGate;
  Completer<void>? applyGate;

  List<Map<String, dynamic>> progressSequence = [
    {
      'stage': 'restarting',
      'bytesReceived': 58131629,
      'totalBytes': 58131629,
      'percent': 100,
      'errorMessage': null,
    },
  ];

  Map<String, dynamic> updateCheckResponse = {
    'currentVersion': '1.2.0',
    'latestVersion': '1.2.0',
    'isUpdateAvailable': false,
    'canSelfUpdate': false,
    'releaseTitle': null,
    'releaseNotes': null,
    'publishedAt': null,
    'releaseUrl': null,
    'downloadUrl': null,
    'assetSizeBytes': null,
    'selfUpdateUnavailableReason': null,
  };

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final path = options.path;

    if (path.contains('/api/settings/update/check')) {
      final gate = checkGate;
      if (gate != null && !gate.isCompleted) {
        await gate.future;
      }
      return ResponseBody.fromString(
        jsonEncode(updateCheckResponse),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path.contains('/api/system/updates/apply')) {
      await applyGate?.future;
      return ResponseBody.fromString(
        '{}',
        202,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path.contains('/api/system/updates/progress')) {
      if (progressFailures > 0) {
        progressFailures--;
        return ResponseBody.fromString('{}', 503);
      }
      final idx = progressCallCount < progressSequence.length
          ? progressCallCount
          : progressSequence.length - 1;
      progressCallCount += 1;
      return ResponseBody.fromString(
        jsonEncode(progressSequence[idx]),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path.contains('/api/settings/storage')) {
      return ResponseBody.fromString(
        '{}',
        storageCallCount++ == 0 ? 503 : 200,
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

Widget _buildSubject({
  _CapturingAdapter? adapter,
  ProviderContainer? container,
  ValueNotifier<bool>? showUpdate,
}) {
  final dio = Dio()..httpClientAdapter = adapter ?? _CapturingAdapter();
  final api = TsundokuApi(dio);
  if (container != null) {
    api
      ..onRequestStart = (() =>
          container.read(networkActivityProvider.notifier).begin())
      ..onRequestEnd = (() =>
          container.read(networkActivityProvider.notifier).end());
    return UncontrolledProviderScope(
      container: container,
      child: ProviderScope(
        overrides: [apiClientProvider.overrideWithValue(api)],
        child: MaterialApp(
          theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
          home: Scaffold(
            body: showUpdate == null
                ? const UpdateTab()
                : ValueListenableBuilder<bool>(
                    valueListenable: showUpdate,
                    builder: (_, visible, _) =>
                        visible ? const UpdateTab() : const SizedBox(),
                  ),
          ),
        ),
      ),
    );
  }
  return ProviderScope(
    overrides: [apiClientProvider.overrideWithValue(api)],
    child: MaterialApp(
      theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
      home: const Scaffold(body: UpdateTab()),
    ),
  );
}

void main() {
  testWidgets(
    'switching servers rechecks updates and ignores the old in-flight result',
    (tester) async {
      final oldGate = Completer<void>();
      final oldAdapter = _CapturingAdapter()..checkGate = oldGate;
      final newAdapter = _CapturingAdapter();
      newAdapter.updateCheckResponse['currentVersion'] = '2.0.0';
      final oldApi = TsundokuApi(Dio()..httpClientAdapter = oldAdapter);
      final newApi = TsundokuApi(Dio()..httpClientAdapter = newAdapter);
      final container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(oldApi)],
      );
      addTearDown(container.dispose);
      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
            home: const Scaffold(body: UpdateTab()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(oldAdapter.requests, hasLength(1));

      container.updateOverrides([apiClientProvider.overrideWithValue(newApi)]);
      await tester.pumpAndSettle();
      expect(find.text('Версия: 2.0.0'), findsOneWidget);
      expect(newAdapter.requests, hasLength(1));

      oldGate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Версия: 2.0.0'), findsOneWidget);
      expect(find.text('Версия: 1.2.0'), findsNothing);
    },
  );

  testWidgets(
    'a reopened update tab immediately displays the last result during a check',
    (tester) async {
      final adapter = _CapturingAdapter();
      final container = ProviderContainer();
      final visible = ValueNotifier(true);
      addTearDown(container.dispose);
      addTearDown(visible.dispose);
      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        _buildSubject(
          adapter: adapter,
          container: container,
          showUpdate: visible,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Установлена актуальная версия.'), findsOneWidget);

      visible.value = false;
      await tester.pump();
      final checkGate = Completer<void>();
      adapter.checkGate = checkGate;
      visible.value = true;
      await tester.pump();
      await tester.pump();
      expect(find.text('Установлена актуальная версия.'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      checkGate.complete();
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'update install waits for a check and retries a transient progress error',
    (tester) async {
      final adapter = _CapturingAdapter();
      adapter.updateCheckResponse = {
        'currentVersion': '0.1.0',
        'latestVersion': 'v0.1.1',
        'isUpdateAvailable': true,
        'canSelfUpdate': true,
      };
      adapter.progressFailures = 1;
      adapter.progressSequence = [
        {
          'stage': 'downloading',
          'bytesReceived': 12,
          'totalBytes': 100,
          'percent': 12,
        },
        {
          'stage': 'failed',
          'bytesReceived': 12,
          'totalBytes': 100,
          'percent': 12,
          'errorMessage': 'Download failed',
        },
      ];
      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      final checkGate = Completer<void>();
      adapter.checkGate = checkGate;
      await tester.tap(find.text('Проверить обновления'));
      await tester.pump();
      final install = find.widgetWithText(
        ElevatedButton,
        'Скачать и установить обновление',
      );
      expect(tester.widget<ElevatedButton>(install).onPressed, isNull);
      checkGate.complete();
      await tester.pumpAndSettle();

      final applyGate = Completer<void>();
      adapter.applyGate = applyGate;
      await tester.tap(install);
      await tester.pump();
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        isNull,
      );
      expect(adapter.progressCallCount, 0);
      applyGate.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('12% · 12 Б / 100 Б'), findsOneWidget);
      expect(adapter.storageCallCount, 0);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();
      expect(find.text('Download failed'), findsOneWidget);
    },
  );

  testWidgets(
    'idle progress does not report success when the running version is unchanged',
    (tester) async {
      final adapter = _CapturingAdapter();
      adapter.updateCheckResponse = {
        'currentVersion': '0.1.0',
        'latestVersion': 'v0.1.1',
        'isUpdateAvailable': true,
        'canSelfUpdate': true,
      };
      adapter.progressSequence = [
        {'stage': 'idle', 'bytesReceived': 0, 'percent': 0},
      ];
      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Скачать и установить обновление'));
      await tester.pumpAndSettle();
      expect(find.text('Запущенная версия не изменилась.'), findsOneWidget);
      expect(find.text('Повторить'), findsOneWidget);
      expect(adapter.storageCallCount, 0);
    },
  );

  testWidgets('UpdateTab checks updates and displays up-to-date status', (
    tester,
  ) async {
    final adapter = _CapturingAdapter();
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    expect(find.text('Версия: 1.2.0'), findsOneWidget);
    expect(find.text('Установлена актуальная версия.'), findsOneWidget);
    expect(find.text('Список изменений (Changelog)'), findsOneWidget);
    expect(find.text('Описание релиза отсутствует.'), findsOneWidget);
    expect(find.text('Проверить обновления'), findsOneWidget);
    expect(find.text('Проверить снова'), findsNothing);
    expect(
      adapter.requests.any(
        (r) => r.path.contains('/api/settings/update/check'),
      ),
      isTrue,
    );
  });

  testWidgets(
    'UpdateTab polls progress, renders bar with megabytes & stages, and applies update',
    (tester) async {
      final adapter = _CapturingAdapter();
      const totalBytes = 49492787; // 47.2 МБ
      const receivedBytes = 22334668; // 21.3 МБ
      adapter.progressSequence = [
        {
          'stage': 'downloading',
          'bytesReceived': receivedBytes,
          'totalBytes': totalBytes,
          'percent': 45,
          'errorMessage': null,
        },
        {
          'stage': 'extracting',
          'bytesReceived': totalBytes,
          'totalBytes': totalBytes,
          'percent': 95,
          'errorMessage': null,
        },
        {
          'stage': 'restarting',
          'bytesReceived': totalBytes,
          'totalBytes': totalBytes,
          'percent': 100,
          'errorMessage': null,
        },
      ];
      adapter.updateCheckResponse = {
        'currentVersion': '0.1.0',
        'latestVersion': 'v0.1.1',
        'isUpdateAvailable': true,
        'canSelfUpdate': true,
        'releaseTitle': 'Tsundoku v0.1.1',
        'releaseNotes': '### Что нового\n- **Автообновление** для Windows\n* Исправлены ошибки',
        'publishedAt': '2026-12-01T12:00:00Z',
        'releaseUrl': 'https://github.com/Mai-kun/Tsundoku/releases/tag/v0.1.1',
        'downloadUrl': 'https://github.com/Mai-kun/Tsundoku/releases/download/v0.1.1/Tsundoku-Windows-x64.zip',
        'assetSizeBytes': totalBytes,
        'selfUpdateUnavailableReason': null,
      };

      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      expect(find.text('Доступна версия: 0.1.0 → v0.1.1'), findsOneWidget);
      expect(find.text('Список изменений (Changelog)'), findsOneWidget);
      expect(find.text('Tsundoku v0.1.1'), findsOneWidget);
      expect(find.text('Что нового'), findsOneWidget);
      expect(
        find.textContaining('Автообновление для Windows', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('Исправлены ошибки', findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('###'), findsNothing);
      expect(find.textContaining('**'), findsNothing);
      expect(find.text('Открыть на GitHub'), findsOneWidget);

      final applyBtn = find.text('Скачать и установить обновление');
      expect(applyBtn, findsOneWidget);

      await tester.tap(applyBtn);
      for (var i = 0; i < 10 && adapter.progressCallCount == 0; i++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.pump();

      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('Скачивание обновления...'), findsOneWidget);
      expect(find.text('45% · 21.3 МБ / 47.2 МБ'), findsOneWidget);

      final applyReq = adapter.requests.firstWhere(
        (r) => r.path.contains('/api/system/updates/apply'),
      );
      expect(applyReq.receiveTimeout, const Duration(minutes: 5));

      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Распаковка файлов...'), findsOneWidget);
      expect(find.text('95% · 47.2 МБ / 47.2 МБ'), findsOneWidget);

      adapter.updateCheckResponse = {
        ...adapter.updateCheckResponse,
        'currentVersion': '0.1.1',
        'isUpdateAvailable': false,
      };
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();

      expect(find.text('Версия: 0.1.1'), findsOneWidget);
      expect(
        adapter.requests
            .where((r) => r.path.contains('/api/settings/update/check'))
            .length,
        2,
      );
    },
  );

  testWidgets(
    'UpdateTab stops polling and shows Retry button when progress stage is failed',
    (tester) async {
      final adapter = _CapturingAdapter();
      adapter.progressSequence = [
        {
          'stage': 'failed',
          'bytesReceived': 1048576,
          'totalBytes': 49492787,
          'percent': 2,
          'errorMessage': 'Network timeout',
        },
      ];
      adapter.updateCheckResponse = {
        'currentVersion': '0.1.0',
        'latestVersion': 'v0.1.1',
        'isUpdateAvailable': true,
        'canSelfUpdate': true,
        'releaseTitle': 'Tsundoku v0.1.1',
        'releaseNotes': null,
        'publishedAt': '2026-12-01',
        'releaseUrl': 'https://github.com/Mai-kun/Tsundoku/releases/tag/v0.1.1',
        'downloadUrl': 'https://github.com/Mai-kun/Tsundoku/releases/download/v0.1.1/Tsundoku-Windows-x64.zip',
        'assetSizeBytes': 49492787,
        'selfUpdateUnavailableReason': null,
      };

      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Скачать и установить обновление'));
      await tester.pumpAndSettle();

      expect(find.text('Network timeout'), findsOneWidget);
      expect(find.text('Повторить'), findsOneWidget);
      expect(
        adapter.requests
            .where((r) => r.path.contains('/api/system/updates/apply'))
            .length,
        1,
      );

      // Retry re-triggers update apply
      adapter.progressSequence = [
        {
          'stage': 'restarting',
          'bytesReceived': 49492787,
          'totalBytes': 49492787,
          'percent': 100,
          'errorMessage': null,
        },
      ];
      await tester.tap(find.text('Повторить'));
      await tester.pumpAndSettle();

      expect(
        adapter.requests
            .where((r) => r.path.contains('/api/system/updates/apply'))
            .length,
        2,
      );
    },
  );

  testWidgets(
    'UpdateTab displays exact reason when release lacks compatible OS archive',
    (tester) async {
      final adapter = _CapturingAdapter();
      adapter.updateCheckResponse = {
        'currentVersion': '0.1.0',
        'latestVersion': 'v0.1.1',
        'isUpdateAvailable': true,
        'canSelfUpdate': false,
        'releaseTitle': 'Tsundoku v0.1.1',
        'releaseNotes': '- Linux only build',
        'publishedAt': '2026-12-01',
        'releaseUrl': 'https://github.com/Mai-kun/Tsundoku/releases/tag/v0.1.1',
        'downloadUrl': null,
        'assetSizeBytes': null,
        'selfUpdateUnavailableReason': 'no_asset_windows',
      };

      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      expect(find.text('Доступна версия: 0.1.0 → v0.1.1'), findsOneWidget);
      expect(
        find.text(
          'В релизе на GitHub не найден архив для Windows — скачайте вручную',
        ),
        findsOneWidget,
      );
      expect(find.text('Скачать и установить обновление'), findsNothing);
      expect(find.text('Открыть на GitHub'), findsOneWidget);
    },
  );

  testWidgets(
    'UpdateTab shows only one spinner inside check button and does not increment networkActivity',
    (tester) async {
      final gate = Completer<void>();
      final adapter = _CapturingAdapter()..checkGate = gate;
      final container = ProviderContainer(
        overrides: [
          appVersionProvider.overrideWith(() => AppVersionController('0.9.0')),
        ],
      );
      addTearDown(container.dispose);

      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _buildSubject(adapter: adapter, container: container),
      );
      // Flush post-frame callback so _handleCheckUpdate starts while checkGate is pending.
      await tester.pump();
      await tester.pump();

      // The check button shows one spinner while the installed version is visible
      // and global network activity stays at zero.
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Версия: 0.9.0'), findsOneWidget);
      expect(find.text('Версия: 0.1.0'), findsNothing);
      expect(container.read(networkActivityProvider), 0);
      expect(container.read(networkActivityLoadingProvider), isFalse);

      gate.complete();
      await tester.pumpAndSettle();

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Версия: 1.2.0'), findsOneWidget);
      expect(container.read(networkActivityProvider), 0);
    },
  );

  testWidgets(
    'UpdateTab renders remote changelog with formatted sections and bullets when up-to-date',
    (tester) async {
      const commitUrl = 'https://github.com/Mai-kun/Tsundoku/commit/abcd123';
      final adapter = _CapturingAdapter();
      adapter.updateCheckResponse = {
        'currentVersion': '0.1.0',
        'latestVersion': 'v0.1.0',
        'isUpdateAvailable': false,
        'canSelfUpdate': true,
        'releaseTitle': 'Tsundoku v0.1.0',
        'releaseNotes':
            '### Что нового\n'
            '- **Быстрый запуск** NativeAOT ([abcd123]($commitUrl))\n'
            '* Поддержка `settings.jsonc`',
        'publishedAt': '2026-12-02T10:00:00Z',
        'releaseUrl': 'https://github.com/Mai-kun/Tsundoku/releases/tag/v0.1.0',
        'downloadUrl': null,
        'assetSizeBytes': null,
        'selfUpdateUnavailableReason': null,
      };

      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      expect(find.text('Установлена актуальная версия.'), findsOneWidget);
      expect(find.text('Список изменений (Changelog)'), findsOneWidget);
      expect(find.text('Tsundoku v0.1.0'), findsOneWidget);
      expect(find.text('Что нового'), findsOneWidget);
      expect(
        find.textContaining('Быстрый запуск NativeAOT', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('Поддержка settings.jsonc', findRichText: true),
        findsOneWidget,
      );
      final commit = find.ancestor(
        of: find.text('abcd123'),
        matching: find.byType(LinkContextArea),
      );
      expect(tester.widget<LinkContextArea>(commit).url, commitUrl);
      final platform = _captureLinks();
      await tester.ensureVisible(commit);
      await tester.pumpAndSettle();
      await tester.tap(find.text('abcd123'));
      await tester.pumpAndSettle();
      expect(platform.opened, [commitUrl]);
      expect(find.textContaining(commitUrl, findRichText: true), findsNothing);
      expect(find.text('Описание релиза отсутствует.'), findsNothing);
    },
  );

  testWidgets(
    'UpdateTab shows the offered release and the five latest distinct stable history entries',
    (tester) async {
      const releaseUrl =
          'https://github.com/Mai-kun/Tsundoku/releases/tag/v1.10.0';
      const compareUrl =
          'https://github.com/Mai-kun/Tsundoku/compare/v1.6.0...v1.7.0';
      final adapter = _CapturingAdapter();
      adapter.updateCheckResponse.addAll({
        'currentVersion': '1.9.0',
        'latestVersion': 'v1.10.0',
        'isUpdateAvailable': true,
        'releaseUrl': releaseUrl,
        'releaseTitle': 'Tsundoku v1.10.0',
        'releaseNotes': '### New\n- Update notes',
        'releases': [
          {
            'tagName': ' V1.7.0 ',
            'notes': '**Full Changelog**: $compareUrl',
            'releaseUrl':
                'https://github.com/Mai-kun/Tsundoku/releases/tag/v1.7.0',
          },
          {'tagName': 'v1.2.0', 'notes': 'Older notes'},
          {'tagName': 'v1.10.0', 'notes': 'Update notes'},
          {'tagName': 'v1.8.0'},
          {'tagName': 'v1.9.1-beta.1', 'notes': 'Prerelease notes'},
          {'tagName': 'v1.9.0', 'notes': 'Installed release notes'},
          {'tagName': '1.9.0', 'notes': 'Duplicate notes'},
          {'tagName': 'v1.5.0', 'notes': 'Fifth most recent notes'},
          {'tagName': 'v1.6.0', 'notes': 'Fourth most recent notes'},
        ],
      });

      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      expect(find.text('Tsundoku v1.10.0'), findsOneWidget);
      expect(find.text('v1.10.0'), findsNothing);
      expect(find.text('v1.2.0'), findsNothing);
      expect(find.text('v1.9.1-beta.1'), findsNothing);

      final tags = ['v1.9.0', 'v1.8.0', 'v1.7.0', 'v1.6.0', 'v1.5.0'];
      final rows = tags.map(find.text).toList();
      for (final row in rows) {
        expect(row, findsOneWidget);
      }
      final positions = rows.map((row) => tester.getTopLeft(row).dy).toList();
      expect(positions, orderedEquals([...positions]..sort()));

      await tester.tap(find.text('v1.8.0'));
      await tester.pumpAndSettle();
      expect(find.text('Описание релиза отсутствует.'), findsOneWidget);
      await tester.tap(find.text('v1.8.0'));
      await tester.pumpAndSettle();

      expect(find.text('Сравнение коммитов на GitHub'), findsNothing);
      await tester.tap(find.text('v1.7.0'));
      await tester.pumpAndSettle();
      final link = find.ancestor(
        of: find.text('Сравнение коммитов на GitHub'),
        matching: find.byType(LinkContextArea),
      );
      expect(tester.widget<LinkContextArea>(link).url, compareUrl);
      final platform = _captureLinks();
      await tester.ensureVisible(link);
      await tester.pumpAndSettle();
      await tester.tap(link);
      await tester.pumpAndSettle();
      final labels = app.translationsFor(app.Locale.ru).settingsModal.update;
      final release = find.text(labels.openOnGithub);
      await tester.ensureVisible(release);
      await tester.pumpAndSettle();
      await tester.tap(release);
      await tester.pumpAndSettle();
      expect(platform.opened, [compareUrl, releaseUrl]);
      expect(adapter.requests.where((r) => r.method != 'GET'), isEmpty);
    },
  );

  testWidgets(
    'UpdateTab shows five published releases for an unpublished running build',
    (tester) async {
      final adapter = _CapturingAdapter();
      adapter.updateCheckResponse.addAll({
        'currentVersion': '1.20.0-dev',
        'latestVersion': 'v1.10.0',
        'releaseTitle': 'Tsundoku v1.10.0',
        'releaseNotes': '### New\n- Latest release notes',
        'releaseUrl':
            'https://github.com/Mai-kun/Tsundoku/releases/tag/v1.10.0',
        'releases': [
          {'tagName': 'v1.10.0', 'notes': '### New\n- Latest release notes'},
          for (final minor in [9, 8, 7, 6, 5]) {'tagName': 'v1.$minor.0'},
        ],
      });

      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      expect(find.text('Версия: 1.20.0-dev'), findsOneWidget);
      expect(
        find.text('Что нового в текущей версии (v1.20.0-dev)'),
        findsNothing,
      );
      for (final minor in [10, 9, 8, 7, 6]) {
        expect(find.text('v1.$minor.0'), findsOneWidget);
      }
      expect(find.text('v1.5.0'), findsNothing);
    },
  );

  testWidgets(
    'UpdateTab displays the current compare link alongside exactly four older releases',
    (tester) async {
      final adapter = _CapturingAdapter();
      adapter.updateCheckResponse = {
        'currentVersion': '0.3.3',
        'latestVersion': 'v0.3.3',
        'isUpdateAvailable': false,
        'canSelfUpdate': true,
        'releaseTitle': 'Tsundoku v0.3.3',
        'releaseNotes': '**Full Changelog**: https://github.com/Mai-kun/Tsundoku/compare/v0.3.2...v0.3.3',
        'publishedAt': '2026-12-03T20:50:23Z',
        'releaseUrl': 'https://github.com/Mai-kun/Tsundoku/releases/tag/v0.3.3',
        'downloadUrl': null,
        'assetSizeBytes': null,
        'selfUpdateUnavailableReason': null,
        'releases': [
          {
            'tagName': 'v0.3.3',
            'title': 'Tsundoku v0.3.3',
            'notes': '**Full Changelog**: https://github.com/Mai-kun/Tsundoku/compare/v0.3.2...v0.3.3',
            'publishedAt': '2026-12-03T20:50:23Z',
            'releaseUrl':
                'https://github.com/Mai-kun/Tsundoku/releases/tag/v0.3.3',
          },
          {
            'tagName': 'v0.3.2',
            'title': 'Tsundoku v0.3.2',
            'notes': '**Full Changelog**: https://github.com/Mai-kun/Tsundoku/compare/v0.3.1...v0.3.2',
            'publishedAt': '2026-12-03T19:14:15Z',
            'releaseUrl':
                'https://github.com/Mai-kun/Tsundoku/releases/tag/v0.3.2',
          },
          for (final version in ['0.3.1', '0.3.0', '0.2.1', '0.2.0'])
            {'tagName': 'v$version', 'notes': 'Release notes for $version'},
        ],
      };

      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      expect(find.text('Что нового в текущей версии (v0.3.3)'), findsOneWidget);
      expect(find.text('Описание релиза отсутствует.'), findsOneWidget);
      expect(find.text('Сравнение коммитов на GitHub'), findsOneWidget);
      expect(find.text('История релизов'), findsOneWidget);
      expect(find.text('v0.3.2'), findsOneWidget);
      expect(find.text('v0.2.1'), findsOneWidget);
      expect(find.text('v0.2.0'), findsNothing);
      expect(find.textContaining('###'), findsNothing);
      expect(find.textContaining('**'), findsNothing);
    },
  );
}
