import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/features/settings/tabs/update_tab.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';

class _CapturingAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  int storageCallCount = 0;
  Completer<void>? applyCompleter;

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
      return ResponseBody.fromString(
        jsonEncode(updateCheckResponse),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json']
        },
      );
    }

    if (path.contains('/api/settings/update/apply')) {
      if (applyCompleter != null) {
        await applyCompleter!.future;
      }
      return ResponseBody.fromString(
        '{}',
        202,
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

Widget _buildSubject({_CapturingAdapter? adapter}) {
  final dio = Dio()..httpClientAdapter = adapter ?? _CapturingAdapter();
  return ProviderScope(
    overrides: [
      apiClientProvider.overrideWithValue(TsundokuApi(dio)),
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
    expect(find.text('Проверить обновления'), findsOneWidget);
    expect(find.text('Проверить снова'), findsNothing);
    expect(
      adapter.requests.any((r) => r.path.contains('/api/settings/update/check')),
      isTrue,
    );
  });

  testWidgets(
      'UpdateTab shows current -> latest, release notes, installing status and applies update',
      (tester) async {
    final adapter = _CapturingAdapter();
    adapter.applyCompleter = Completer<void>();
    adapter.updateCheckResponse = {
      'currentVersion': '0.1.0',
      'latestVersion': 'v0.1.1',
      'isUpdateAvailable': true,
      'canSelfUpdate': true,
      'releaseTitle': 'Tsundoku v0.1.1',
      'releaseNotes': '- Fixed bugs\n- Added Windows auto-update',
      'publishedAt': '2026-12-01',
      'releaseUrl': 'https://github.com/Mai-kun/Tsundoku/releases/tag/v0.1.1',
      'downloadUrl':
          'https://github.com/Mai-kun/Tsundoku/releases/download/v0.1.1/Tsundoku-Windows-x64.zip',
      'assetSizeBytes': 58131629,
      'selfUpdateUnavailableReason': null,
    };

    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    expect(find.text('Доступна версия: 0.1.0 → v0.1.1'), findsOneWidget);
    expect(find.text('- Fixed bugs\n- Added Windows auto-update'), findsOneWidget);
    expect(find.text('Открыть на GitHub'), findsOneWidget);

    final applyBtn = find.text('Скачать и установить обновление');
    expect(applyBtn, findsOneWidget);

    await tester.tap(applyBtn);
    await tester.pump();

    expect(
      find.text(
        'Скачивание и установка обновления... Приложение автоматически перезапустится',
      ),
      findsOneWidget,
    );

    // Allow Dio's async interceptor/transformer chain to reach HttpClientAdapter.fetch
    for (var i = 0;
        i < 5 &&
            !adapter.requests
                .any((r) => r.path.contains('/api/settings/update/apply'));
        i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }

    final applyReq = adapter.requests.firstWhere(
      (r) => r.path.contains('/api/settings/update/apply'),
    );
    expect(applyReq.receiveTimeout, const Duration(minutes: 5));

    adapter.applyCompleter!.complete();
    await tester.pumpAndSettle();

    expect(
      adapter.requests.where((r) => r.path.contains('/api/settings/update/check')).length,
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
}
