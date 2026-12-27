import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/features/settings/tabs/storage_tab.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/franchise_counting.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart' as app;
import 'package:tsundoku_flutter/shared/platform/platform.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/ui/button.dart';
import 'package:tsundoku_flutter/shared/ui/confirm_modal.dart';
import 'package:tsundoku_flutter/shared/ui/selection_tile.dart';

class _Clipboard extends Fake implements PlatformService {
  final copied = <String>[];

  @override
  Future<void> copyText(String text) async => copied.add(text);
}

class _CapturingAdapter implements HttpClientAdapter {
  _CapturingAdapter({this.isDevSandbox = false, this.initialMode = 'default'});

  final bool isDevSandbox;
  final String initialMode;
  final List<RequestOptions> requests = [];
  Completer<void>? storageGate;
  Completer<int>? clearCacheGate;
  int storageStatus = 200;
  String? failedRead;
  int cacheEntryCount = 42;
  String franchiseCountingMode = 'GroupAsOne';

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final path = options.path;
    if (path == failedRead && options.method == 'GET') {
      return ResponseBody.fromString(
        '{"detail":"fixture unavailable"}',
        503,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path == '/api/settings') {
      if (options.method == 'PUT') {
        franchiseCountingMode =
            (options.data as Map<String, dynamic>)['franchiseCountingMode']
                as String;
      }
      return ResponseBody.fromString(
        jsonEncode({'franchiseCountingMode': franchiseCountingMode}),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path.contains('/api/settings/storage')) {
      if (options.method == 'POST') {
        return ResponseBody.fromString(
          jsonEncode({'restartScheduled': false}),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      }
      await storageGate?.future;
      final current = isDevSandbox ? '/repo/data-dev' : '/home/user/.tsundoku';
      final portable = isDevSandbox ? '/repo/data-dev' : '/home/user/app/data';
      return ResponseBody.fromString(
        jsonEncode({
          'mode': initialMode,
          'dataDirectory': current,
          'defaultDirectory': '/home/user/.tsundoku',
          'portableDirectory': portable,
          'customPath': null,
          'isFirstRunSetupRequired': false,
          'isDevSandbox': isDevSandbox,
          'currentPaths': {
            'rootDirectory': current,
            'databaseFilePath': '$current/tracker.db',
            'mediaDirectory': '$current/data/media',
            'coversDirectory': '$current/data/covers',
            'logsDirectory': '$current/data/logs',
          },
          'defaultPaths': {
            'rootDirectory': '/home/user/.tsundoku',
            'databaseFilePath': '/home/user/.tsundoku/tracker.db',
            'mediaDirectory': '/home/user/.tsundoku/data/media',
            'coversDirectory': '/home/user/.tsundoku/data/covers',
            'logsDirectory': '/home/user/.tsundoku/data/logs',
          },
          'portablePaths': {
            'rootDirectory': portable,
            'databaseFilePath': '$portable/tracker.db',
            'mediaDirectory': '$portable/media',
            'coversDirectory': '$portable/covers',
            'logsDirectory': '$portable/logs',
          },
        }),
        storageStatus,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path.contains('/api/settings/search-cache')) {
      if (options.method == 'DELETE') {
        final status = await clearCacheGate?.future ?? 200;
        return ResponseBody.fromString(
          '{}',
          status,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      }
      return ResponseBody.fromString(
        jsonEncode({
          'entryCount': cacheEntryCount,
          'fileSizeBytes': 10240,
          'imageFileCount': 10,
          'imageFileSizeBytes': 20480,
          'databasePath': '/home/user/.tsundoku/search_cache.db',
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path.contains('/api/settings/franchises/reindex')) {
      return ResponseBody.fromString(
        jsonEncode({
          'scannedCount': 15,
          'suggestionsCreated': 2,
          'relationsUpdated': 0,
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path == '/api/settings/franchises/relations') {
      return ResponseBody.fromString(
        '{"uncheckedCount":6}',
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path == '/api/jobs') {
      return ResponseBody.fromString(
        '[]',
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

Widget _buildSubject({
  _CapturingAdapter? adapter,
  ProviderContainer? container,
}) {
  final dio = Dio()..httpClientAdapter = adapter ?? _CapturingAdapter();
  final app = MaterialApp(
    theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
    home: const Scaffold(body: Stack(children: [StorageTab(), ConfirmModal()])),
  );
  if (container != null) {
    return UncontrolledProviderScope(container: container, child: app);
  }
  return ProviderScope(
    overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
    child: app,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  for (final path in ['/api/settings', '/api/settings/search-cache']) {
    testWidgets('manual retry of storage maintenance read for $path', (
      tester,
    ) async {
      final adapter = _CapturingAdapter()..failedRead = path;
      final container = ProviderContainer(
        // Surface a terminal failure immediately to exercise manual retry.
        retry: (_, _) => null,
        overrides: [
          apiClientProvider.overrideWithValue(
            TsundokuApi(Dio()..httpClientAdapter = adapter),
          ),
        ],
      );
      addTearDown(container.dispose);
      await tester.binding.setSurfaceSize(const Size(1440, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildSubject(container: container));
      await tester.pumpAndSettle();
      final t = container.read(app.tProvider);
      final retry = find.text(t.common.retry);
      expect(retry, findsOneWidget);
      adapter.failedRead = null;
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(retry, findsNothing);
      expect(adapter.requests.where((r) => r.path == path), hasLength(2));
      expect(adapter.requests.where((r) => r.method != 'GET'), isEmpty);
      if (path == '/api/settings') {
        final group = find.widgetWithText(
          ChoiceChip,
          t.settingsModal.storage.franchiseCountAsOne,
        );
        expect(tester.widget<ChoiceChip>(group).selected, isTrue);
      } else {
        expect(find.textContaining('42 '), findsOneWidget);
      }
    });
  }

  testWidgets('franchise counting mode loads and saves from Storage', (
    tester,
  ) async {
    final adapter = _CapturingAdapter();
    final api = TsundokuApi(Dio()..httpClientAdapter = adapter);
    final container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(api)],
    );
    addTearDown(container.dispose);
    await tester.binding.setSurfaceSize(const Size(1440, 1700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildSubject(container: container));
    await tester.pumpAndSettle();

    final group = find.widgetWithText(ChoiceChip, 'Как 1 сущность');
    final members = find.widgetWithText(
      ChoiceChip,
      'Каждый экземпляр отдельно',
    );
    expect(tester.widget<ChoiceChip>(group).selected, isTrue);
    await tester.ensureVisible(members);
    await tester.tap(members);
    await tester.pumpAndSettle();

    expect(tester.widget<ChoiceChip>(members).selected, isTrue);
    expect(adapter.franchiseCountingMode, 'CountMembers');
    expect(container.read(franchiseRevisionProvider), 1);
    expect(
      adapter.requests
          .where((r) => r.path == '/api/settings')
          .map((r) => r.method),
      ['GET', 'PUT'],
    );
  });

  testWidgets(
    'maintenance stays usable during a failed storage load and storage can retry',
    (tester) async {
      final gate = Completer<void>();
      final adapter = _CapturingAdapter()
        ..storageGate = gate
        ..storageStatus = 500;
      await tester.binding.setSurfaceSize(const Size(1440, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();

      expect(find.textContaining('42 записей, 10 картинок'), findsOneWidget);
      await tester.tap(find.text('Быстрый поиск по библиотеке'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        adapter.requests.any((r) => r.path.contains('/franchises/reindex')),
        isTrue,
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(StorageTab)),
        listen: false,
      );
      expect(container.read(franchiseRevisionProvider), 1);
      expect(
        adapter.requests.any((r) => r.path == '/api/franchises/suggestions'),
        isTrue,
      );

      gate.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('42 записей, 10 картинок'), findsOneWidget);
      adapter.storageStatus = 200;
      await tester.tap(find.text('Повторить'));
      await tester.pumpAndSettle();
      expect(find.text('Место хранения данных'), findsOneWidget);
    },
  );

  testWidgets(
    'a server switch reloads storage independently of an old pending response',
    (tester) async {
      final oldGate = Completer<void>();
      final oldAdapter = _CapturingAdapter()..storageGate = oldGate;
      final newAdapter = _CapturingAdapter(isDevSandbox: true)
        ..cacheEntryCount = 7;
      final oldApi = TsundokuApi(Dio()..httpClientAdapter = oldAdapter);
      final newApi = TsundokuApi(Dio()..httpClientAdapter = newAdapter);
      final container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(oldApi)],
      );
      addTearDown(container.dispose);
      await tester.binding.setSurfaceSize(const Size(1440, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildSubject(container: container));
      await tester.pump(const Duration(milliseconds: 100));

      container.updateOverrides([apiClientProvider.overrideWithValue(newApi)]);
      await tester.pumpAndSettle();
      expect(find.textContaining('Активен режим разработки'), findsOneWidget);
      expect(find.textContaining('7 записей, 10 картинок'), findsOneWidget);

      oldGate.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('Активен режим разработки'), findsOneWidget);
      expect(find.textContaining('42 записей, 10 картинок'), findsNothing);
    },
  );

  testWidgets(
    'storage options align despite uneven labels and selection changes',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildSubject());
      await tester.pumpAndSettle();
      final choices = find.byType(SelectionTile);
      expect(choices, findsNWidgets(3));
      final first = tester.getRect(choices.first);
      for (final option in [choices.at(1), choices.last]) {
        final rect = tester.getRect(option);
        expect(rect.top, first.top);
        expect(rect.height, first.height);
      }
      await tester.tap(choices.last);
      await tester.pumpAndSettle();
      expect(tester.widget<SelectionTile>(choices.last).selected, isTrue);
      expect(tester.getRect(choices.first), first);
    },
  );

  testWidgets('unchanged storage and blank custom paths cannot submit', (
    tester,
  ) async {
    final adapter = _CapturingAdapter();
    await tester.binding.setSurfaceSize(const Size(1440, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();
    final migrate = find.text('Перенести существующие данные в новое место');
    final row = find.widgetWithText(
      CheckboxListTile,
      'Перенести существующие данные в новое место',
    );
    expect(
      tester.getSemantics(migrate),
      isSemantics(isChecked: false, hasTapAction: true),
    );
    await tester.tapAt(tester.getRect(row).centerRight - const Offset(12, 0));
    await tester.pumpAndSettle();
    expect(tester.getSemantics(migrate), isSemantics(isChecked: true));
    await tester.tap(migrate);
    await tester.pumpAndSettle();
    expect(tester.getSemantics(migrate), isSemantics(isChecked: false));
    final save = find.widgetWithText(
      ElevatedButton,
      'Сохранить и перезапустить',
    );
    expect(tester.widget<ElevatedButton>(save).onPressed, isNull);
    await tester.tap(find.text('Свой путь'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    expect(tester.widget<ElevatedButton>(save).onPressed, isNull);
    expect(adapter.requests.where((r) => r.method == 'POST'), isEmpty);
    await tester.enterText(find.byType(TextField), '/new/path');
    await tester.pump();
    expect(find.text('→ /new/path/tracker.db'), findsOneWidget);
    expect(tester.widget<ElevatedButton>(save).onPressed, isNotNull);
  });

  testWidgets('a configured path that is still inactive can retry saving', (
    tester,
  ) async {
    final adapter = _CapturingAdapter(initialMode: 'portable');
    await tester.binding.setSurfaceSize(const Size(1440, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();
    expect(find.text('→ /home/user/app/data/tracker.db'), findsOneWidget);
    final save = find.widgetWithText(
      ElevatedButton,
      'Сохранить и перезапустить',
    );
    expect(tester.widget<ElevatedButton>(save).onPressed, isNotNull);
  });

  testWidgets(
    'cache clear updates immediately and restores the previous counts on failure',
    (tester) async {
      final gate = Completer<int>();
      final adapter = _CapturingAdapter()..clearCacheGate = gate;
      await tester.binding.setSurfaceSize(const Size(1440, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();
      final clear = find.text('Очистить кэш поиска');
      await tester.ensureVisible(clear);
      await tester.tap(clear);
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .widgetWithText(TsundokuButton, 'Очистить кэш поиска')
            .hitTestable(),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('0 записей, 0 картинок'), findsOneWidget);
      expect(find.textContaining('42 записей, 10 картинок'), findsNothing);
      gate.complete(500);
      await tester.pumpAndSettle();
      expect(find.textContaining('42 записей, 10 картинок'), findsOneWidget);
    },
  );
  testWidgets(
    'StorageTab loads and renders modes, paths, cache info and buttons',
    (tester) async {
      final adapter = _CapturingAdapter();
      await tester.binding.setSurfaceSize(const Size(1440, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      expect(find.text('Место хранения данных'), findsOneWidget);
      expect(find.byIcon(LucideIcons.search), findsNothing);
      expect(find.byIcon(LucideIcons.gitFork), findsOneWidget);
      expect(find.text('По умолчанию (системная папка)'), findsOneWidget);
      expect(find.text('Рядом с программой (portable)'), findsOneWidget);
      expect(find.text('Свой путь'), findsOneWidget);

      expect(
        find.text('Текущее расположение данных (сейчас):'),
        findsOneWidget,
      );
      final previous = platformService;
      final clipboard = _Clipboard();
      platformService = clipboard;
      addTearDown(() => platformService = previous);
      await tester.tap(find.text('/home/user/.tsundoku/tracker.db'));
      await tester.pumpAndSettle();
      expect(clipboard.copied, ['/home/user/.tsundoku/tracker.db']);
      expect(find.text('/home/user/.tsundoku/tracker.db'), findsOneWidget);
      expect(find.text('/home/user/.tsundoku/data/media'), findsOneWidget);
      expect(find.text('/home/user/.tsundoku/data/logs'), findsOneWidget);
      expect(find.text('Файл настроек (settings.jsonc)'), findsOneWidget);
      expect(find.text('/home/user/app/settings.jsonc'), findsOneWidget);
      expect(
        find.text('Конфигурация хранилища (storage.json)'),
        findsOneWidget,
      );
      expect(find.text('/home/user/app/storage.json'), findsOneWidget);
      expect(
        find.text(
          'Новое расположение (куда переместятся данные после сохранения):',
        ),
        findsNothing,
      );

      // Switch to portable mode -> preview block appears with target paths
      await tester.tap(find.text('Рядом с программой (portable)'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Новое расположение (куда переместятся данные после сохранения):',
        ),
        findsOneWidget,
      );
      final destination = find.textContaining('/app/data/tracker.db');
      await tester.ensureVisible(destination);
      await tester.pumpAndSettle();
      await tester.tap(destination);
      await tester.pumpAndSettle();
      expect(clipboard.copied, [
        '/home/user/.tsundoku/tracker.db',
        '/home/user/app/data/tracker.db',
      ]);
      expect(find.text('→ /home/user/app/data/tracker.db'), findsOneWidget);
      expect(find.text('→ /home/user/app/data/media'), findsOneWidget);
      expect(find.text('→ /home/user/app/data/logs'), findsOneWidget);

      expect(find.text('Предложения по франшизам'), findsOneWidget);
      expect(find.text('Кэш поисковых запросов'), findsOneWidget);
      expect(find.textContaining('42 записей, 10 картинок'), findsOneWidget);
    },
  );

  testWidgets('StorageTab switches to custom mode and saves settings', (
    tester,
  ) async {
    final adapter = _CapturingAdapter();
    await tester.binding.setSurfaceSize(const Size(1440, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    // Select "Свой путь"
    await tester.tap(find.text('Свой путь'));
    await tester.pumpAndSettle();

    // Enter custom path
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), '/mnt/storage/tsundoku');
    await tester.pumpAndSettle();

    // Tap save
    await tester.tap(find.text('Сохранить и перезапустить'));
    await tester.pumpAndSettle();

    final postReq = adapter.requests.firstWhere(
      (r) => r.path.contains('/api/settings/storage') && r.method == 'POST',
    );
    final data = postReq.data is Map
        ? postReq.data as Map
        : jsonDecode(postReq.data.toString()) as Map;
    expect(data['mode'], 'custom');
    expect(data['customPath'], '/mnt/storage/tsundoku');
  });

  testWidgets('StorageTab triggers franchise rescan and search cache clear', (
    tester,
  ) async {
    final adapter = _CapturingAdapter();
    await tester.binding.setSurfaceSize(const Size(1440, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    // Rescan franchises
    await tester.tap(find.text('Быстрый поиск по библиотеке'));
    await tester.pumpAndSettle();
    expect(
      adapter.requests.any(
        (r) => r.path.contains('/api/settings/franchises/reindex'),
      ),
      isTrue,
    );
    expect(
      adapter.requests.any((r) => r.path == '/api/franchises/suggestions'),
      isTrue,
    );
    expect(
      adapter.requests.where(
        (r) => r.path == '/api/settings/franchises/relations',
      ),
      isEmpty,
    );

    // Clear search cache -> opens confirm dialog
    final clearBtn = find.text('Очистить кэш поиска');
    await tester.ensureVisible(clearBtn);
    await tester.tap(clearBtn);
    await tester.pumpAndSettle();

    // Dialog should show up
    expect(
      find.textContaining('Очистить кэш поисковых запросов?'),
      findsOneWidget,
    );

    // Confirm inside dialog
    final modalConfirmBtn = find.descendant(
      of: find.byType(ConfirmModal),
      matching: find.widgetWithText(TsundokuButton, 'Очистить кэш поиска'),
    );
    expect(modalConfirmBtn, findsOneWidget);
    await tester.tap(modalConfirmBtn);
    await tester.pumpAndSettle();

    // DELETE request dispatched
    expect(
      adapter.requests.any(
        (r) =>
            r.path.contains('/api/settings/search-cache') &&
            r.method == 'DELETE',
      ),
      isTrue,
    );
  });

  testWidgets(
    'Storage offers the quick local scan without API relation backfill',
    (tester) async {
      final adapter = _CapturingAdapter();
      await tester.binding.setSurfaceSize(const Size(1440, 1700));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();
      expect(find.text('Быстрый поиск по библиотеке'), findsOneWidget);
      expect(find.text('Догрузить связи из API (в фоне)'), findsNothing);
      expect(find.text('Тайтлов без проверки связей: 6'), findsNothing);
      expect(
        adapter.requests.where(
          (r) => r.path == '/api/settings/franchises/relations',
        ),
        isEmpty,
      );
    },
  );

  testWidgets(
    'StorageTab shows Dev Sandbox banner and disables system folder selection when isDevSandbox is true',
    (tester) async {
      final adapter = _CapturingAdapter(
        isDevSandbox: true,
        initialMode: 'portable',
      );
      await tester.binding.setSurfaceSize(const Size(1440, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      expect(
        find.textContaining(
          'Активен режим разработки (Dev Sandbox): все данные, база, обложки и логи принудительно изолированы в папке data-dev внутри проекта.',
        ),
        findsOneWidget,
      );

      // Tapping disabled default mode card must not switch away from portable
      await tester.tap(find.text('По умолчанию (системная папка)'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Новое расположение (куда переместятся данные после сохранения):',
        ),
        findsNothing,
      );
    },
  );
}
