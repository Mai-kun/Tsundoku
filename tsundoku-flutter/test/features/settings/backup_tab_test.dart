import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/features/settings/tabs/backup_tab.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/platform/platform.dart';
import 'package:tsundoku_flutter/shared/utils/window_geometry.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/ui/button.dart';
import 'package:tsundoku_flutter/shared/ui/confirm_modal.dart';

class _FakePlatformService implements PlatformService {
  final List<({String suggestedName, Uint8List bytes})> savedFiles = [];
  ({String name, Uint8List bytes})? pickedFileToReturn;
  Completer<void>? pickGate;
  Completer<void>? saveGate;
  int pickCalls = 0;

  @override
  Future<void> saveFile({
    required String suggestedName,
    required Uint8List bytes,
  }) async {
    savedFiles.add((suggestedName: suggestedName, bytes: bytes));
    await saveGate?.future;
  }

  @override
  Future<({String name, Uint8List bytes})?> pickFile() async {
    pickCalls++;
    await pickGate?.future;
    return pickedFileToReturn;
  }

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
  Future<void> openExternalUrl(String url) async {}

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

class _CapturingAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  int gameCount = 3;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final path = options.path;

    if (path.contains('/api/settings/backup/export')) {
      final bytes = utf8.encode('dummy-zip-bytes');
      return ResponseBody.fromBytes(
        bytes,
        200,
        headers: {
          Headers.contentTypeHeader: ['application/zip'],
        },
      );
    }

    if (path.contains('/api/settings/export/json')) {
      final bytes = utf8.encode('{"items": []}');
      return ResponseBody.fromBytes(
        bytes,
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path.contains('/api/settings/export/csv')) {
      final bytes = utf8.encode('id,title,type\n');
      return ResponseBody.fromBytes(
        bytes,
        200,
        headers: {
          Headers.contentTypeHeader: ['text/csv'],
        },
      );
    }

    if (path.contains('/api/settings/backup/restore')) {
      return ResponseBody.fromString(
        '{}',
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path == '/api/settings/reset/categories') {
      return ResponseBody.fromString(
        jsonEncode({'game': gameCount, 'book': 1}),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path == '/api/settings/reset') {
      if ((options.data as Map?)?['mediaType'] == 'game') gameCount = 0;
      return ResponseBody.fromString(
        '{}',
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
      home: const Scaffold(
        body: Stack(children: [BackupTab(), ConfirmModal()]),
      ),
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

  testWidgets(
    'pending restore picker is single-flight and blocks reset until cancellation',
    (tester) async {
      final gate = Completer<void>();
      fakePlatform.pickGate = gate;
      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildSubject());
      await tester.pumpAndSettle();

      final restore = find.widgetWithText(
        TsundokuButton,
        'Восстановить из файла...',
      );
      final reset = find.widgetWithText(
        TsundokuButton,
        'Сбросить медиатеку...',
      );
      await tester.tap(restore);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(tester.widget<TsundokuButton>(restore).loading, isTrue);
      expect(tester.widget<TsundokuButton>(reset).onPressed, isNull);
      await tester.tap(restore);
      expect(fakePlatform.pickCalls, 1);
      gate.complete();
      await tester.pumpAndSettle();
      expect(tester.widget<TsundokuButton>(reset).onPressed, isNotNull);
    },
  );

  testWidgets('empty restore file skips confirmation and upload', (
    tester,
  ) async {
    final adapter = _CapturingAdapter();
    fakePlatform.pickedFileToReturn = (name: 'empty.zip', bytes: Uint8List(0));
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Восстановить из файла...'));
    await tester.pumpAndSettle();
    expect(find.text('Подтверждение восстановления'), findsNothing);
    expect(
      adapter.requests.where((r) => r.path.contains('/backup/restore')),
      isEmpty,
    );
  });

  testWidgets('a pending save dialog prevents competing export requests', (
    tester,
  ) async {
    final adapter = _CapturingAdapter();
    final gate = Completer<void>();
    fakePlatform.saveGate = gate;
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Скачать резервную копию'));
    await tester.pump();
    final json = find.widgetWithText(TsundokuButton, 'Скачать JSON');
    expect(tester.widget<TsundokuButton>(json).onPressed, isNull);
    expect(
      adapter.requests.where((r) => r.path.contains('/export/json')),
      isEmpty,
    );
    gate.complete();
    await tester.pumpAndSettle();
    expect(tester.widget<TsundokuButton>(json).onPressed, isNotNull);
  });

  testWidgets('BackupTab renders all 4 sections', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject());
    await tester.pumpAndSettle();

    expect(find.text('Экспорт резервной копии'), findsOneWidget);
    expect(find.text('Скачать резервную копию'), findsOneWidget);

    expect(find.text('Экспорт таблицы данных'), findsOneWidget);
    expect(find.text('Скачать JSON'), findsOneWidget);
    expect(find.text('Скачать CSV'), findsOneWidget);

    expect(find.text('Восстановление из резервной копии'), findsOneWidget);
    expect(find.text('Восстановить из файла...'), findsOneWidget);

    expect(find.text('Сброс медиатеки'), findsOneWidget);
    expect(find.text('Сбросить медиатеку...'), findsOneWidget);

    expect(find.textContaining('ОПАСНАЯ ЗОНА'), findsNothing);

    final jsonBtn = tester.widget<TsundokuButton>(
      find.widgetWithText(TsundokuButton, 'Скачать JSON'),
    );
    final csvBtn = tester.widget<TsundokuButton>(
      find.widgetWithText(TsundokuButton, 'Скачать CSV'),
    );
    final restoreBtn = tester.widget<TsundokuButton>(
      find.widgetWithText(TsundokuButton, 'Восстановить из файла...'),
    );
    final resetBtn = tester.widget<TsundokuButton>(
      find.widgetWithText(TsundokuButton, 'Сбросить медиатеку...'),
    );
    expect(jsonBtn.variant, ButtonVariant.secondary);
    expect(csvBtn.variant, ButtonVariant.secondary);
    expect(restoreBtn.variant, ButtonVariant.secondary);
    expect(resetBtn.variant, ButtonVariant.danger);
  });

  testWidgets(
    'BackupTab export buttons trigger download API requests and platform save',
    (tester) async {
      final adapter = _CapturingAdapter();
      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      // 1. Export backup
      await tester.tap(find.text('Скачать резервную копию'));
      await tester.pumpAndSettle();
      expect(
        adapter.requests.any(
          (r) => r.path.contains('/api/settings/backup/export'),
        ),
        isTrue,
      );
      expect(
        fakePlatform.savedFiles.any(
          (f) => f.suggestedName.startsWith('tsundoku-backup-'),
        ),
        isTrue,
      );

      // 2. Export JSON
      await tester.tap(find.text('Скачать JSON'));
      await tester.pumpAndSettle();
      expect(
        adapter.requests.any(
          (r) => r.path.contains('/api/settings/export/json'),
        ),
        isTrue,
      );
      expect(
        fakePlatform.savedFiles.any((f) => f.suggestedName.endsWith('.json')),
        isTrue,
      );

      // 3. Export CSV
      await tester.tap(find.text('Скачать CSV'));
      await tester.pumpAndSettle();
      expect(
        adapter.requests.any(
          (r) => r.path.contains('/api/settings/export/csv'),
        ),
        isTrue,
      );
      expect(
        fakePlatform.savedFiles.any((f) => f.suggestedName.endsWith('.csv')),
        isTrue,
      );
    },
  );

  testWidgets('BackupTab restore flow confirms and calls restore API', (
    tester,
  ) async {
    final adapter = _CapturingAdapter();
    fakePlatform.pickedFileToReturn = (
      name: 'tsundoku-mybackup.zip',
      bytes: Uint8List.fromList(utf8.encode('zip-contents')),
    );

    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    // Tap restore
    await tester.tap(find.text('Восстановить из файла...'));
    await tester.pumpAndSettle();

    // Confirmation dialog should be shown
    expect(find.text('Подтверждение восстановления'), findsOneWidget);
    expect(find.textContaining('tsundoku-mybackup.zip'), findsOneWidget);

    // Tap confirm button
    await tester.tap(find.text('Да, восстановить базу'));
    await tester.pumpAndSettle();

    // Verify restore request was dispatched
    expect(
      adapter.requests.any(
        (r) => r.path.contains('/api/settings/backup/restore'),
      ),
      isTrue,
    );
  });

  testWidgets(
    'BackupTab reset dialog requires confirmation word before submitting',
    (tester) async {
      final adapter = _CapturingAdapter();
      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      // Open Reset Dialog
      await tester.tap(find.text('Сбросить медиатеку...'));
      await tester.pumpAndSettle();

      // Verify modal elements
      expect(find.text('Полный сброс данных'), findsOneWidget);
      expect(find.text('Подтвердить полное удаление'), findsOneWidget);

      // Button should be disabled initially (not matching УДАЛИТЬ)
      final confirmButtonFinder = find.widgetWithText(
        ElevatedButton,
        'Подтвердить полное удаление',
      );
      ElevatedButton btn = tester.widget<ElevatedButton>(confirmButtonFinder);
      expect(btn.onPressed, isNull);

      // Enter wrong word
      await tester.enterText(find.byType(TextField), 'НЕ ТО');
      await tester.pumpAndSettle();
      btn = tester.widget<ElevatedButton>(confirmButtonFinder);
      expect(btn.onPressed, isNull);

      // Enter correct confirmation word
      await tester.enterText(find.byType(TextField), 'УДАЛИТЬ');
      await tester.pumpAndSettle();
      btn = tester.widget<ElevatedButton>(confirmButtonFinder);
      expect(btn.onPressed, isNotNull);

      // Tap confirm
      await tester.tap(confirmButtonFinder);
      await tester.pumpAndSettle();

      // Verify reset request was sent
      expect(
        adapter.requests.any(
          (r) => r.path == '/api/settings/reset' && r.method == 'POST',
        ),
        isTrue,
      );
    },
  );

  testWidgets(
    'category reset confirms the count and sends only the selected category',
    (tester) async {
      final adapter = _CapturingAdapter();
      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();

      final games = find.text('Удалить все игры');
      final openReset = find.text('Сбросить медиатеку...');
      expect(games, findsNothing);
      await tester.tap(openReset);
      await tester.pumpAndSettle();
      await tester.tap(games);
      await tester.pumpAndSettle();
      expect(
        find.text('Удалить все тайтлы в категории «Игры»?'),
        findsOneWidget,
      );
      expect(
        find.text('Безвозвратно будет удалено тайтлов — 3'),
        findsOneWidget,
      );
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(adapter.requests.where((r) => r.method == 'POST'), isEmpty);

      await tester.tap(openReset);
      await tester.pumpAndSettle();
      await tester.tap(games);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Удалить'));
      await tester.pumpAndSettle();
      final request = adapter.requests.where((r) => r.method == 'POST').single;
      expect(request.path, '/api/settings/reset');
      expect(request.data, {'mediaType': 'game', 'expectedCount': 3});
      expect(
        adapter.requests
            .where((r) => r.path == '/api/settings/reset/categories')
            .length,
        greaterThan(1),
      );
    },
  );
}
