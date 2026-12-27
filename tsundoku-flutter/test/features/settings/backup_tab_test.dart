import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/features/settings/tabs/backup_tab.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart' as app;
import 'package:tsundoku_flutter/shared/platform/platform.dart';
import 'package:tsundoku_flutter/shared/utils/settings_jsonc_file_types.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart'
    show UiSettingsController, uiSettingsProvider;
import 'package:tsundoku_flutter/shared/utils/window_geometry.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/ui/button.dart';
import 'package:tsundoku_flutter/shared/ui/toast.dart';

class _FakePlatformService implements PlatformService {
  final List<({String suggestedName, Uint8List bytes, bool atomic})>
  savedFiles = [];
  ({String name, Uint8List bytes})? pickedFileToReturn;
  Completer<void>? pickGate;
  Completer<void>? saveGate;
  int pickCalls = 0;

  @override
  Future<void> saveFile({
    required String suggestedName,
    required Uint8List bytes,
    bool atomic = false,
  }) async {
    savedFiles.add((
      suggestedName: suggestedName,
      bytes: bytes,
      atomic: atomic,
    ));
    await saveGate?.future;
  }

  @override
  Future<({String name, Uint8List bytes})?> pickFile({
    List<String>? allowedExtensions,
  }) async {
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

class _MemoryMirror implements SettingsJsoncFileStore {
  String? content;

  @override
  String get path => 'memory://fixture';

  @override
  Future<String?> read() async => content;

  @override
  Future<bool> write(String value) async {
    content = value;
    return true;
  }
}

const _exported = '// Fixture settings\n{"appearance":{"appIcon":"alt"}}';

class _CapturingAdapter implements HttpClientAdapter {
  _CapturingAdapter({this.supportsBatchReset = true, this.restoreStatus = 200});

  final bool supportsBatchReset;
  final int restoreStatus;
  final List<RequestOptions> requests = [];
  final counts = {'game': 3, 'book': 1};
  int countsStatus = 200;
  Completer<ResponseBody>? patch;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final path = options.path;
    if (options.method == 'PATCH' && patch != null) return patch!.future;

    if (path == '/api/settings/unified/raw') {
      return ResponseBody.fromString(_exported, 200);
    }
    if (path == '/api/settings/unified/import') {
      return ResponseBody.fromString(
        '{"appearance":{"appIcon":"alt"}}',
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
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
        restoreStatus,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path == '/api/settings/reset/selected-categories') {
      if (!supportsBatchReset) return ResponseBody.fromString('', 404);
      counts.removeWhere((key, _) => (options.data as Map).containsKey(key));
      return ResponseBody.fromString('', 204);
    }

    if (path == '/api/settings/reset/categories') {
      return ResponseBody.fromString(
        jsonEncode(counts),
        countsStatus,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    if (path == '/api/settings/reset') {
      final category = (options.data as Map?)?['mediaType'];
      if (category == null) {
        counts.clear();
      } else {
        counts.remove(category);
      }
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

Widget _buildSubject({
  _CapturingAdapter? adapter,
  _MemoryMirror? mirror,
  bool embedded = false,
  double textScale = 1,
}) {
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:5000'))
    ..httpClientAdapter = adapter ?? _CapturingAdapter();
  return ProviderScope(
    overrides: [
      apiClientProvider.overrideWithValue(TsundokuApi(dio)),
      if (mirror != null)
        uiSettingsProvider.overrideWith(
          () => UiSettingsController(null, mirror),
        ),
    ],
    child: MaterialApp(
      theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: embedded
            ? const SingleChildScrollView(child: BackupTab(embedded: true))
            : const BackupTab(),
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
      final reset = find.widgetWithText(TsundokuButton, 'Сбросить данные...');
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
    expect(find.text('Сбросить данные...'), findsOneWidget);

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
      find.widgetWithText(TsundokuButton, 'Сбросить данные...'),
    );
    expect(jsonBtn.variant, ButtonVariant.secondary);
    expect(csvBtn.variant, ButtonVariant.secondary);
    expect(restoreBtn.variant, ButtonVariant.secondary);
    expect(resetBtn.variant, ButtonVariant.danger);
  });

  testWidgets(
    'configuration transfer exports raw JSONC and validates imports',
    (tester) async {
      final adapter = _CapturingAdapter();
      final mirror = _MemoryMirror();
      await tester.binding.setSurfaceSize(const Size(1440, 1800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildSubject(adapter: adapter, mirror: mirror));
      await tester.pumpAndSettle();
      final scope = ProviderScope.containerOf(
        tester.element(find.byType(BackupTab)),
        listen: false,
      );
      final t = scope.read(app.tProvider);
      final labels = t.settingsModal.backup;
      await tester.tap(find.text(labels.transferExport));
      await tester.pumpAndSettle();
      final file = fakePlatform.savedFiles.single;
      expect(file.suggestedName, 'settings.jsonc');
      expect(file.atomic, isTrue);
      expect(utf8.decode(file.bytes), _exported);

      final pick = find.text(labels.transferImport);
      final initial = scope.read(uiSettingsProvider).appIcon;
      final writes = adapter.requests.where((r) => r.method != 'GET');
      await tester.tap(pick);
      await tester.pumpAndSettle();
      expect(fakePlatform.pickCalls, 1);
      expect(writes, isEmpty);
      fakePlatform.pickedFileToReturn = (
        name: file.suggestedName,
        bytes: Uint8List.fromList(utf8.encode('{')),
      );
      await tester.tap(pick);
      await tester.pumpAndSettle();
      expect(
        scope.read(toastStoreProvider).last.description,
        t.errors.invalidJsonc,
      );
      expect(scope.read(uiSettingsProvider).appIcon, initial);
      expect(writes, isEmpty);
      expect(mirror.content, isNull);

      fakePlatform.pickedFileToReturn = (
        name: file.suggestedName,
        bytes: file.bytes,
      );
      await tester.tap(pick);
      await tester.pumpAndSettle();
      expect(writes.single.path, '/api/settings/unified/import');
      expect(writes.single.method, 'POST');
      expect(writes.single.data, _exported);
      expect(scope.read(uiSettingsProvider).appIcon, 'alt');
      expect(mirror.content, contains('appIcon'));
      expect(
        scope.read(toastStoreProvider).last.title,
        labels.transferImportSuccess,
      );
    },
  );

  testWidgets('backup awaits edits without replaying a rejected patch', (
    tester,
  ) async {
    final adapter = _CapturingAdapter()..patch = Completer<ResponseBody>();
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(BackupTab)),
      listen: false,
    );
    final settings = container.read(uiSettingsProvider.notifier);
    settings.setQuotesNotesRatio(0.7);
    final download = find.text('Скачать резервную копию');
    await tester.tap(download);
    // Drain Dio's zero-delay dispatch while the response barrier holds the spinner open.
    await tester.pump(Duration.zero);
    expect(adapter.requests.where((r) => r.method == 'PATCH'), hasLength(1));
    expect(fakePlatform.savedFiles, isEmpty);
    expect(
      adapter.requests.any((r) => r.path.endsWith('/backup/export')),
      isFalse,
    );
    adapter.patch!.complete(ResponseBody.fromString('{}', 400));
    await tester.pumpAndSettle();
    expect(fakePlatform.savedFiles, hasLength(1));
    await tester.tap(download);
    await tester.pumpAndSettle();
    expect(fakePlatform.savedFiles, hasLength(2));
    expect(adapter.requests.where((r) => r.method == 'PATCH'), hasLength(1));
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
          (f) => f.atomic && f.suggestedName.startsWith('tsundoku-backup-'),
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
    final adapter = _CapturingAdapter(restoreStatus: 202);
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
    final container = ProviderScope.containerOf(
      tester.element(find.byType(BackupTab)),
    );
    expect(container.read(toastStoreProvider).single.title, 'Архив проверен');
    expect(
      container.read(toastStoreProvider).single.description,
      contains('Перезапустите сервер Tsundoku'),
    );
  });

  testWidgets(
    'full reset requires confirmation on a narrow screen with larger text',
    (tester) async {
      final adapter = _CapturingAdapter();
      await tester.binding.setSurfaceSize(const Size(320, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        _buildSubject(adapter: adapter, embedded: true, textScale: 1.4),
      );
      await tester.pumpAndSettle();

      final openReset = find.text('Сбросить данные...');
      await tester.ensureVisible(openReset);
      await tester.tap(openReset);
      await tester.pumpAndSettle();

      final selectAll = find.text('Выбрать все категории');
      final keepKeys = find.widgetWithText(
        CheckboxListTile,
        'Сохранить настроенные API-ключи',
      );
      final confirm = find.byKey(const ValueKey('confirm-library-reset'));
      final field = find.byType(TextField);
      expect(selectAll, findsOneWidget);
      expect(field, findsOneWidget);
      expect(find.byType(CheckboxListTile), findsNWidgets(7));
      expect(keepKeys, findsNothing);

      await tester.tap(find.text('Игры'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(field);
      await tester.enterText(field, 'УДАЛИТЬ');
      await tester.pumpAndSettle();
      expect(tester.widget<TsundokuButton>(confirm).onPressed, isNotNull);

      await tester.ensureVisible(selectAll);
      await tester.tap(selectAll);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
      expect(tester.widget<TsundokuButton>(confirm).onPressed, isNull);
      expect(find.byType(CheckboxListTile), findsNWidgets(8));
      expect(
        tester.widgetList<CheckboxListTile>(find.byType(CheckboxListTile)),
        everyElement(
          isA<CheckboxListTile>().having((tile) => tile.value, 'value', true),
        ),
      );
      await tester.ensureVisible(keepKeys);
      await tester.tap(keepKeys);
      await tester.pumpAndSettle();
      expect(tester.widget<TsundokuButton>(confirm).onPressed, isNull);

      await tester.ensureVisible(field);
      await tester.enterText(field, 'НЕ ТО');
      await tester.pumpAndSettle();
      expect(tester.widget<TsundokuButton>(confirm).onPressed, isNull);

      await tester.enterText(field, 'УДАЛИТЬ');
      await tester.pumpAndSettle();
      expect(tester.widget<TsundokuButton>(confirm).onPressed, isNotNull);
      await tester.tap(confirm);
      await tester.pumpAndSettle();

      final request = adapter.requests.where((r) => r.method == 'POST').single;
      expect(request.path, '/api/settings/reset');
      expect(request.data, {'keepApiKeys': false});
    },
  );

  testWidgets('one selected category can still be reset on an older server', (
    tester,
  ) async {
    final adapter = _CapturingAdapter(supportsBatchReset: false);
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Сбросить данные...'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Игры'));
    await tester.pumpAndSettle();
    final delete = find.widgetWithText(TsundokuButton, 'Удалить выбранное (3)');
    expect(tester.widget<TsundokuButton>(delete).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'УДАЛИТЬ');
    await tester.pumpAndSettle();
    await tester.tap(delete);
    await tester.pumpAndSettle();

    final request = adapter.requests.where((r) => r.method == 'POST').single;
    expect(request.path, '/api/settings/reset');
    expect(request.data, {'mediaType': 'game', 'expectedCount': 3});
  });

  testWidgets(
    'multi-category reset on an older server explains the required update',
    (tester) async {
      final adapter = _CapturingAdapter(supportsBatchReset: false);
      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildSubject(adapter: adapter));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(BackupTab)),
      );

      await tester.tap(find.text('Сбросить данные...'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Игры'));
      await tester.tap(find.text('Книги'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'УДАЛИТЬ');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Удалить выбранное (4)'));
      await tester.pumpAndSettle();

      expect(
        container.read(toastStoreProvider).single.description,
        'Обновите сервер, чтобы удалить несколько категорий за один раз.',
      );
      expect(adapter.requests.where((r) => r.method == 'POST').length, 1);
    },
  );

  testWidgets(
    'embedded reset submits only the selected categories with items',
    (tester) async {
      final adapter = _CapturingAdapter();
      await tester.binding.setSurfaceSize(const Size(320, 720));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildSubject(adapter: adapter, embedded: true));
      await tester.pumpAndSettle();

      final openReset = find.text('Сбросить данные...');
      expect(find.byType(ExpansionTile), findsNothing);
      await tester.ensureVisible(openReset);
      await tester.tap(openReset);
      await tester.pumpAndSettle();

      final games = find.text('Игры');
      final books = find.text('Книги');
      final empty = find.widgetWithText(CheckboxListTile, 'Сериалы');
      final delete = find.widgetWithText(
        TsundokuButton,
        'Удалить выбранное (4)',
      );
      expect(tester.getTopLeft(games).dy, tester.getTopLeft(books).dy);
      expect(tester.widget<CheckboxListTile>(empty).value, isFalse);
      expect(
        tester
            .widget<TsundokuButton>(
              find.byKey(const ValueKey('confirm-library-reset')),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(games);
      await tester.tap(books);
      await tester.pumpAndSettle();
      expect(tester.widget<TsundokuButton>(delete).onPressed, isNull);
      final field = find.byType(TextField);
      await tester.ensureVisible(field);
      await tester.enterText(field, 'УДАЛИТЬ');
      await tester.pumpAndSettle();
      expect(tester.widget<TsundokuButton>(delete).onPressed, isNotNull);
      expect(adapter.requests.where((r) => r.method == 'POST'), isEmpty);

      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(adapter.requests.where((r) => r.method == 'POST'), isEmpty);

      await tester.tap(openReset);
      await tester.pumpAndSettle();
      await tester.tap(empty);
      await tester.tap(games);
      await tester.tap(books);
      await tester.pumpAndSettle();
      await tester.ensureVisible(field);
      await tester.enterText(field, 'УДАЛИТЬ');
      await tester.pumpAndSettle();
      await tester.tap(delete);
      await tester.pumpAndSettle();
      final request = adapter.requests.where((r) => r.method == 'POST').single;
      expect(request.path, '/api/settings/reset/selected-categories');
      expect(request.data, {'game': 3, 'book': 1});

      await tester.tap(openReset);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Выбрать все категории'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(field);
      await tester.enterText(field, 'УДАЛИТЬ');
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TsundokuButton>(
              find.byKey(const ValueKey('confirm-library-reset')),
            )
            .onPressed,
        isNull,
      );
    },
  );

  testWidgets('category counts must load before a reset can be confirmed', (
    tester,
  ) async {
    final adapter = _CapturingAdapter()..countsStatus = 503;
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сбросить данные...'));
    await tester.pumpAndSettle();

    final confirm = find.byKey(const ValueKey('confirm-library-reset'));
    final field = find.byType(TextField);
    await tester.enterText(field, 'УДАЛИТЬ');
    await tester.pumpAndSettle();
    expect(tester.widget<TsundokuButton>(confirm).onPressed, isNull);

    adapter.countsStatus = 200;
    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();
    expect(tester.widget<TsundokuButton>(confirm).onPressed, isNull);
    await tester.tap(find.text('Игры'));
    await tester.pumpAndSettle();
    expect(tester.widget<TsundokuButton>(confirm).onPressed, isNull);
    await tester.enterText(field, 'УДАЛИТЬ');
    await tester.pumpAndSettle();
    expect(tester.widget<TsundokuButton>(confirm).onPressed, isNotNull);
  });
}
