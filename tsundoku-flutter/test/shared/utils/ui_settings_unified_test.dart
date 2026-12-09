import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect, Size;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';
import 'package:tsundoku_flutter/shared/utils/settings_jsonc_file_io.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';

class StubAdapter implements HttpClientAdapter {
  final FutureOr<ResponseBody> Function(RequestOptions options) handler;
  StubAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
      RequestOptions options,
      Stream<Uint8List>? requestStream,
      Future<void>? cancelFuture) async =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

/// Синхронизация единых настроек settings.jsonc: сервер (GET/PUT) →
/// локальное зеркало → стейт; импорт файла; кламп геометрии окна.
void main() {
  late Directory tmpDir;

  ResponseBody jsonBody(Object? json, [int status = 200]) =>
      ResponseBody.fromString(jsonEncode(json), status, headers: {
        Headers.contentTypeHeader: ['application/json'],
      });

  Map<String, dynamic> serverConfig() => <String, dynamic>{
        'window': {
          'width': 1600,
          'height': 1000,
          'x': 20,
          'y': 30,
          'isMaximized': false,
          'closeBehavior': 'exit',
        },
        'appearance': {
          'language': 'ru',
          'theme': 'obsidian',
          'appIcon': 'alt',
          'castSizeByCategory': {'anime': 'compact'},
          'staffSizeByCategory': <String, dynamic>{},
        },
        'network': {
          // Серверная секция, которую клиент не трогает — должна пережить PUT.
          'proxyEnabled': true,
          'proxyUrl': 'http://127.0.0.1:2080',
          'proxiedSources': ['anilist'],
        },
        'importPresets': <String, dynamic>{},
        'readingAndPace': {
          'bookMinutesPerPage': 2.0,
          'mangaMinutesPerChapter': 7.0,
          'defaultEpisodePace': 3,
          'defaultChapterPace': 5,
          'defaultPagePace': 20,
        },
        'libraryView': {
          'defaultSort': 'newest',
          'sortDescending': true,
          'defaultGroupBy': 'status',
        },
      };

  /// Тестовый стенд: dio-стаб + локальное зеркало во временной папке.
  ({
    UiSettingsController ctrl,
    ProviderContainer container,
    String mirrorPath,
    String Function() lastPutBody,
  }) buildHarness({
    Map<String, dynamic>? serverResponse,
    bool serverAlive = true,
    Future<void> Function()? beforePutResponse,
    Duration syncDebounce = Duration.zero,
  }) {
    final mirrorPath =
        '${tmpDir.path}${Platform.pathSeparator}settings.jsonc';
    String? lastPut;
    final adapter = StubAdapter((options) async {
      if (options.path == '/api/settings/unified') {
        if (options.method == 'PUT') {
          lastPut = options.data is String
              ? options.data as String
              : jsonEncode(options.data);
          final data = options.data;
          final echo = data is String
              ? (jsonDecode(data) as Map<String, dynamic>)
              : (data is Map<String, dynamic> ? data : serverConfig());
          await beforePutResponse?.call();
          return jsonBody(echo);
        }
        if (!serverAlive) return ResponseBody.fromString('', 500);
        return jsonBody(serverResponse);
      }
      if (options.path == '/api/settings/reading') {
        return jsonBody({'bookPageMinutes': 0, 'mangaChapterMinutes': 0});
      }
      return ResponseBody.fromString('', 404);
    });
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    dio.httpClientAdapter = adapter;
    final api = TsundokuApi(dio);
    final store = IoSettingsJsoncFileStore(customPath: mirrorPath);
    final container = ProviderContainer(overrides: [
      apiClientProvider.overrideWithValue(api),
      uiSettingsProvider.overrideWith(
        () => UiSettingsController(null, store, syncDebounce),
      ),
    ]);
    final ctrl = container.read(uiSettingsProvider.notifier);
    return (
      ctrl: ctrl,
      container: container,
      mirrorPath: mirrorPath,
      lastPutBody: () => lastPut ?? '',
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tmpDir = Directory.systemTemp.createTempSync('tsundoku-ui-settings-');
  });

  tearDown(() {
    tmpDir.deleteSync(recursive: true);
  });

  test('loadUnified: серверный снимок гидратирует стейт', () async {
    final h = buildHarness(serverResponse: serverConfig());
    await h.ctrl.loadPersisted();
    addTearDown(h.container.dispose);

    final s = h.container.read(uiSettingsProvider);
    expect(s.onCloseAction, OnCloseActionPref.exit);
    expect(s.window.width, 1600);
    expect(s.window.x, 20);
    expect(s.appIcon, 'alt');
    expect(h.ctrl.getCastSize('anime'), PeopleCardSize.compact);
    expect(h.ctrl.paceFor(paceKindEpisode, 99), 3);
    expect(s.importPresets, isEmpty);

    // Серверная секция network сохранена в снимке (не потеряется при PUT).
    expect(
      (h.ctrl.unifiedSnapshot()['network'] as Map)['proxyUrl'],
      'http://127.0.0.1:2080',
    );

    // Локальное зеркало записано (офлайн-старт) с комментариями.
    final mirror = File(h.mirrorPath);
    expect(mirror.existsSync(), isTrue);
    final mirrorText = mirror.readAsStringSync();
    expect(mirrorText, contains('// ─── Окно приложения ───'));
    expect(mirrorText, contains('"proxyUrl": "http://127.0.0.1:2080"'));
  });

  test('loadUnified: сервер недоступен → читаем локальный файл', () async {
    final mirrorPath =
        '${tmpDir.path}${Platform.pathSeparator}settings.jsonc';
    final store = IoSettingsJsoncFileStore(customPath: mirrorPath);
    await store.write('''
    {
        // ─── Окно приложения ───
        "window": { "closeBehavior": "tray", },
        "appearance": { "appIcon": "alt", },
    }
    ''');

    final h = buildHarness(serverAlive: false);
    await h.ctrl.loadPersisted();
    addTearDown(h.container.dispose);

    final s = h.container.read(uiSettingsProvider);
    expect(s.onCloseAction, OnCloseActionPref.tray);
    expect(s.appIcon, 'alt');
  });

  test('setters обновляют единый снимок и уходят в PUT после flush', () async {
    final h = buildHarness(serverResponse: serverConfig());
    await h.ctrl.loadPersisted();

    await h.ctrl.setCastSize('manga', PeopleCardSize.large);
    await h.ctrl.setSortOption('title');
    await h.ctrl.setGroupByType(true);
    await h.ctrl.setOnCloseAction(OnCloseActionPref.tray);
    await h.ctrl.setPace(paceKindChapter, 7);
    await h.ctrl.setWindowGeometry(const WindowGeometry(
      width: 1024,
      height: 768,
      x: 5,
      y: 10,
      isMaximized: false,
    ));
    await h.ctrl.flushUnifiedSync();

    final sent = jsonDecode(h.lastPutBody()) as Map<String, dynamic>;
    final appearance = sent['appearance'] as Map;
    expect(appearance['castSizeByCategory'], containsPair('manga', 'large'));
    expect(appearance['castSizeByCategory'], containsPair('anime', 'compact'),
        reason: 'гидратированные значения не теряются при записи');
    final library = sent['libraryView'] as Map;
    expect(library['defaultSort'], 'title');
    expect(library['sortDescending'], isFalse,
        reason: 'title — по возрастанию');
    expect(library['defaultGroupBy'], 'type');
    final window = sent['window'] as Map;
    expect(window['closeBehavior'], 'tray');
    expect(window['width'], 1024);
    expect((sent['readingAndPace'] as Map)['defaultChapterPace'], 7);
    // Серверная секция прокси доехала в PUT нетронутой.
    expect((sent['network'] as Map)['proxyUrl'], 'http://127.0.0.1:2080');
  });

  test('an in-flight settings response preserves a newer status order', () async {
    final firstPutStarted = Completer<void>();
    final releaseFirstPut = Completer<void>();
    final h = buildHarness(
      serverResponse: serverConfig(),
      syncDebounce: const Duration(minutes: 1),
      beforePutResponse: () async {
        if (firstPutStarted.isCompleted) return;
        firstPutStarted.complete();
        await releaseFirstPut.future;
      },
    );
    addTearDown(h.container.dispose);
    await h.ctrl.loadPersisted();
    await h.ctrl.setStatusGroupOrder([MediaStatus.completed]);
    final firstSync = h.ctrl.flushUnifiedSync();
    await firstPutStarted.future;
    await h.ctrl.setStatusGroupOrder([MediaStatus.onHold]);
    releaseFirstPut.complete();
    await firstSync;
    await h.ctrl.flushUnifiedSync();

    final saved = (jsonDecode(h.lastPutBody()) as Map)['libraryView'] as Map;
    expect(saved['statusGroupOrder'], ['onHold', 'inProgress', 'planned', 'completed', 'dropped']);
  });

  test('setImportPreset: пресеты провайдеров живут в unified-снимке', () async {
    final h = buildHarness();
    await h.ctrl.loadPersisted();

    await h.ctrl.setImportPreset(
      'anilist',
      const ImportPreset(
        mode: 'profile',
        lastUsername: 'reader',
        selectedLists: ['1', '2'],
        skipDuplicates: true,
        addToList: true,
        targetListId: 'abc-123',
      ),
    );
    await h.ctrl.setImportPreset(
      'mangalib',
      const ImportPreset(
        mode: 'collector',
        lastUsername: '42',
        selectedSites: ['1', '5'],
        includeCustomFolders: true,
      ),
    );
    await h.ctrl.flushUnifiedSync();

    final sent = jsonDecode(h.lastPutBody()) as Map<String, dynamic>;
    final presets = sent['importPresets'] as Map<String, dynamic>;
    expect((presets['anilist'] as Map)['lastUsername'], 'reader');
    expect((presets['anilist'] as Map)['targetListId'], 'abc-123');
    expect((presets['mangalib'] as Map)['mode'], 'collector');
    expect((presets['mangalib'] as Map)['selectedSites'], ['1', '5']);
    expect((presets['mangalib'] as Map)['includeCustomFolders'], isTrue);

    // Повторное чтение контроллером возвращает сохранённые пресеты.
    expect(h.ctrl.getImportPreset('anilist').lastUsername, 'reader');
    expect(h.ctrl.getImportPreset('mangalib').selectedSites, ['1', '5']);
  });

  test('applyImportedJsonc: импорт файла применяет настройки и уходит на сервер',
      () async {
    final h = buildHarness();
    await h.ctrl.loadPersisted();

    const imported = '''
    // Экспорт с другого устройства
    {
        "window": { "closeBehavior": "exit", "width": 800, },
        "importPresets": {
            "anilist": { "mode": "profile", "lastUsername": "imported", },
        },
    }
    ''';
    final error = await h.ctrl.applyImportedJsonc(imported);
    expect(error, isNull);

    final s = h.container.read(uiSettingsProvider);
    expect(s.onCloseAction, OnCloseActionPref.exit);
    expect(s.window.width, 800);
    expect(s.importPresets['anilist']?.lastUsername, 'imported');

    await h.ctrl.flushUnifiedSync();
    final sent = jsonDecode(h.lastPutBody()) as Map<String, dynamic>;
    expect((sent['window'] as Map)['width'], 800);
  });

  test('applyImportedJsonc: битый файл возвращает ошибку и ничего не меняет',
      () async {
    final h = buildHarness();
    await h.ctrl.loadPersisted();
    final before = h.container.read(uiSettingsProvider).onCloseAction;

    final error = await h.ctrl.applyImportedJsonc('{ "window": ');
    expect(error, isNotNull);
    expect(h.container.read(uiSettingsProvider).onCloseAction, before);
  });

  test('clampWindowGeometry: окно возвращается на монитор и вписывается в него',
      () {
    const displays = [
      Rect.fromLTWH(0, 0, 1920, 1080),
      Rect.fromLTWH(1920, 0, 2560, 1440),
    ];

    // Окно уехало за второй монитор — кламп к хост-монитору с видимостью.
    final away = clampWindowGeometry(
      const WindowGeometry(width: 1200, height: 800, x: 5000, y: 5000),
      minimumSize: const Size(960, 640),
      displays: displays,
    );
    final awayRect = Rect.fromLTWH(
      away.x!.toDouble(),
      away.y!.toDouble(),
      away.width.toDouble(),
      away.height.toDouble(),
    );
    expect(
      awayRect.overlaps(displays[1]),
      isTrue,
      reason: 'окно обязано пересекаться с монитором, на который указывает x/y',
    );

    // Слишком большое окно — вписывается в монитор.
    final huge = clampWindowGeometry(
      const WindowGeometry(width: 9999, height: 9999, x: 1920, y: 0),
      minimumSize: const Size(960, 640),
      displays: displays,
    );
    expect(huge.width, lessThanOrEqualTo(2560));
    expect(huge.height, lessThanOrEqualTo(1440));

    // Без мониторов — консервативный кламп и валидный размер.
    final blind = clampWindowGeometry(
      const WindowGeometry(width: 0, height: 0, x: 100, y: 100),
      minimumSize: const Size(960, 640),
    );
    expect(blind.width, 1440);
    expect(blind.height, 900);
    expect(blind.width, greaterThanOrEqualTo(960));

    // Позиция не сохранялась — null x/y остаются (центрирование).
    final noPosition = clampWindowGeometry(
      const WindowGeometry(width: 800, height: 600),
      minimumSize: const Size(960, 640),
      displays: displays,
    );
    expect(noPosition.x, isNull);
    expect(noPosition.y, isNull);
  });
}
