import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/features/settings/tabs/update_tab.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/network_activity.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/utils/app_version.dart';

class _CapturingAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  int storageCallCount = 0;
  int progressCallCount = 0;
  Completer<void>? checkGate;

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
          Headers.contentTypeHeader: ['application/json']
        },
      );
    }

    if (path.contains('/api/system/updates/apply')) {
      return ResponseBody.fromString(
        '{}',
        202,
        headers: {
          Headers.contentTypeHeader: ['application/json']
        },
      );
    }

    if (path.contains('/api/system/updates/progress')) {
      final idx = progressCallCount < progressSequence.length
          ? progressCallCount
          : progressSequence.length - 1;
      progressCallCount += 1;
      return ResponseBody.fromString(
        jsonEncode(progressSequence[idx]),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json']
        },
      );
    }

    if (path.contains('/api/settings/storage')) {
      return ResponseBody.fromString(
        '{}',
        storageCallCount++ == 0 ? 503 : 200,
        headers: {
          Headers.contentTypeHeader: ['application/json']
        },
      );
    }

    return ResponseBody.fromString(
      '{}',
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json']
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Widget _buildSubject({
  _CapturingAdapter? adapter,
  ProviderContainer? container,
}) {
  final dio = Dio()..httpClientAdapter = adapter ?? _CapturingAdapter();
  final api = TsundokuApi(dio);
  if (container != null) {
    api
      ..onRequestStart =
          (() => container.read(networkActivityProvider.notifier).begin())
      ..onRequestEnd =
          (() => container.read(networkActivityProvider.notifier).end());
    return UncontrolledProviderScope(
      container: container,
      child: ProviderScope(
        overrides: [
          apiClientProvider.overrideWithValue(api),
        ],
        child: MaterialApp(
          theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
          home: const Scaffold(
            body: UpdateTab(),
          ),
        ),
      ),
    );
  }
  return ProviderScope(
    overrides: [
      apiClientProvider.overrideWithValue(api),
    ],
    child: MaterialApp(
      theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
      home: const Scaffold(
        body: UpdateTab(),
      ),
    ),
  );
}

void main() {
  testWidgets('UpdateTab checks updates and displays up-to-date status',
      (tester) async {
    final adapter = _CapturingAdapter();
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    expect(find.text('Версия: 1.2.0'), findsOneWidget);
    expect(find.text('Установлена актуальная версия.'), findsOneWidget);
    expect(find.text('Список изменений (Changelog)'), findsOneWidget);
    expect(
      find.text(
        'Описание релиза на GitHub пустое — показаны ключевые изменения текущей версии.',
      ),
      findsOneWidget,
    );
    expect(find.text('Ключевые возможности v1.2.0'), findsOneWidget);
    expect(find.text('Проверить обновления'), findsOneWidget);
    expect(find.text('Проверить снова'), findsNothing);
    expect(
      adapter.requests.any((r) => r.path.contains('/api/settings/update/check')),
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
      'downloadUrl':
          'https://github.com/Mai-kun/Tsundoku/releases/download/v0.1.1/Tsundoku-Windows-x64.zip',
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
    expect(find.textContaining('Автообновление для Windows', findRichText: true), findsOneWidget);
    expect(find.textContaining('Исправлены ошибки', findRichText: true), findsOneWidget);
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

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();

    expect(
      adapter.requests.where((r) => r.path.contains('/api/settings/update/check')).length,
      2,
    );
  });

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
      'downloadUrl':
          'https://github.com/Mai-kun/Tsundoku/releases/download/v0.1.1/Tsundoku-Windows-x64.zip',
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
      adapter.requests.where((r) => r.path.contains('/api/system/updates/apply')).length,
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
      adapter.requests.where((r) => r.path.contains('/api/system/updates/apply')).length,
      2,
    );
  });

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
      find.text('В релизе на GitHub не найден архив для Windows — скачайте вручную'),
      findsOneWidget,
    );
    expect(find.text('Скачать и установить обновление'), findsNothing);
    expect(find.text('Открыть на GitHub'), findsOneWidget);
  });

  testWidgets(
      'UpdateTab shows only one spinner inside check button and does not increment networkActivity',
      (tester) async {
    final gate = Completer<void>();
    final adapter = _CapturingAdapter()..checkGate = gate;
    final container = ProviderContainer(overrides: [
      appVersionProvider.overrideWith(() => AppVersionController('0.9.0')),
    ]);
    addTearDown(container.dispose);

    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject(
      adapter: adapter,
      container: container,
    ));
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
  });

  testWidgets(
      'UpdateTab renders remote changelog with formatted sections and bullets when up-to-date',
      (tester) async {
    final adapter = _CapturingAdapter();
    adapter.updateCheckResponse = {
      'currentVersion': '0.1.0',
      'latestVersion': 'v0.1.0',
      'isUpdateAvailable': false,
      'canSelfUpdate': true,
      'releaseTitle': 'Tsundoku v0.1.0',
      'releaseNotes': '### Что нового\n- **Быстрый запуск** NativeAOT\n* Поддержка `settings.jsonc`',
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
    expect(find.textContaining('Быстрый запуск NativeAOT', findRichText: true), findsOneWidget);
    expect(find.textContaining('Поддержка settings.jsonc', findRichText: true), findsOneWidget);
    expect(
      find.text(
        'Описание релиза на GitHub пустое — показаны ключевые изменения текущей версии.',
      ),
      findsNothing,
    );
  });

  testWidgets(
      'UpdateTab renders structured current version changelog and history when GitHub only has compare link',
      (tester) async {
    final adapter = _CapturingAdapter();
    adapter.updateCheckResponse = {
      'currentVersion': '0.3.3',
      'latestVersion': 'v0.3.3',
      'isUpdateAvailable': false,
      'canSelfUpdate': true,
      'releaseTitle': 'Tsundoku v0.3.3',
      'releaseNotes':
          '**Full Changelog**: https://github.com/Mai-kun/Tsundoku/compare/v0.3.2...v0.3.3',
      'publishedAt': '2026-12-03T20:50:23Z',
      'releaseUrl': 'https://github.com/Mai-kun/Tsundoku/releases/tag/v0.3.3',
      'downloadUrl': null,
      'assetSizeBytes': null,
      'selfUpdateUnavailableReason': null,
      'releases': [
        {
          'tagName': 'v0.3.3',
          'title': 'Tsundoku v0.3.3',
          'notes':
              '**Full Changelog**: https://github.com/Mai-kun/Tsundoku/compare/v0.3.2...v0.3.3',
          'publishedAt': '2026-12-03T20:50:23Z',
          'releaseUrl':
              'https://github.com/Mai-kun/Tsundoku/releases/tag/v0.3.3',
        },
        {
          'tagName': 'v0.3.2',
          'title': 'Tsundoku v0.3.2',
          'notes':
              '**Full Changelog**: https://github.com/Mai-kun/Tsundoku/compare/v0.3.1...v0.3.2',
          'publishedAt': '2026-12-03T19:14:15Z',
          'releaseUrl':
              'https://github.com/Mai-kun/Tsundoku/releases/tag/v0.3.2',
        },
      ],
    };

    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    expect(find.text('Что нового в текущей версии (v0.3.3)'), findsOneWidget);
    expect(find.text('Новое'), findsOneWidget);
    expect(find.text('Улучшения'), findsOneWidget);
    expect(find.text('Исправления'), findsOneWidget);
    expect(find.text('Сравнение коммитов на GitHub'), findsOneWidget);
    expect(find.text('История релизов'), findsOneWidget);
    expect(find.text('v0.3.2'), findsOneWidget);
    expect(find.textContaining('###'), findsNothing);
    expect(find.textContaining('**'), findsNothing);
  });
}
