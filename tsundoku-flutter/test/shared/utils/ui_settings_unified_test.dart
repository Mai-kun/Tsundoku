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
    Future<void>? cancelFuture,
  ) async => handler(options);

  @override
  void close({bool force = false}) {}
}

/// Синхронизация единых настроек settings.jsonc: сервер (GET/PATCH) →
/// локальное зеркало → стейт; импорт файла; кламп геометрии окна.
void main() {
  late Directory tmpDir;

  ResponseBody jsonBody(Object? json, [int status = 200]) =>
      ResponseBody.fromString(
        jsonEncode(json),
        status,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );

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
      // Серверная секция, которую клиент не трогает — должна пережить PATCH.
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
    String Function() lastPatchBody,
    Dio dio,
  })
  buildHarness({
    Map<String, dynamic>? serverResponse,
    bool serverAlive = true,
    Map<String, dynamic> Function(String baseUrl)? responseForUrl,
    Future<void> Function()? beforePatchResponse,
    Duration syncDebounce = const Duration(days: 1),
  }) {
    final mirrorPath = '${tmpDir.path}${Platform.pathSeparator}settings.jsonc';
    String? lastPatch;
    final adapter = StubAdapter((options) async {
      if (options.path == '/api/settings/unified') {
        if (options.method == 'PATCH') {
          expect(options.contentType, 'application/merge-patch+json');
          lastPatch = jsonEncode(options.data);
          final echo = Map<String, dynamic>.of(serverResponse ?? serverConfig())
            ..addAll(options.data as Map<String, dynamic>);
          await beforePatchResponse?.call();
          return jsonBody(echo);
        }
        if (!serverAlive) return ResponseBody.fromString('', 500);
        return jsonBody(
          responseForUrl?.call(options.baseUrl) ?? serverResponse,
        );
      }
      if (options.path == '/api/settings/unified/import') {
        return jsonBody(parseJsonc(options.data as String));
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
    final container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(api),
        uiSettingsProvider.overrideWith(
          () => UiSettingsController(null, store, syncDebounce),
        ),
      ],
    );
    final ctrl = container.read(uiSettingsProvider.notifier);
    return (
      ctrl: ctrl,
      container: container,
      mirrorPath: mirrorPath,
      lastPatchBody: () => lastPatch ?? '',
      dio: dio,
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

  test(
    'search aliases hydrate, replace old names, and survive the JSONC mirror',
    () async {
      final config = serverConfig()
        ..['sourcesAndSearch'] = {
          'autoExternalSearch': false,
          'searchAliases': [
            {'alias': 'st', 'target': 'steam'},
            {'alias': 'ма', 'target': 'manga'},
          ],
        };
      final h = buildHarness(serverResponse: config);
      addTearDown(h.container.dispose);
      await h.ctrl.loadPersisted();
      expect(h.container.read(searchAliasesProvider), {
        'st': 'steam',
        'ма': 'manga',
      });
      expect(h.container.read(uiSettingsProvider).autoExternalSearch, isFalse);
      h.ctrl.setSearchAliases({'steam': 'steam'});
      h.ctrl.setAutoExternalSearch(true);
      await h.ctrl.flushUnifiedSync();
      final patch = jsonDecode(h.lastPatchBody());
      expect(patch['sourcesAndSearch']['searchAliases'], [
        {'alias': 'steam', 'target': 'steam'},
      ]);
      final mirror = parseJsonc(await File(h.mirrorPath).readAsString()) as Map;
      expect(
        mirror['sourcesAndSearch']['searchAliases'],
        patch['sourcesAndSearch']['searchAliases'],
      );
      expect(patch['sourcesAndSearch']['autoExternalSearch'], isTrue);
      expect(mirror['sourcesAndSearch']['autoExternalSearch'], isTrue);
    },
  );

  test(
    'quotes and notes layout and split ratio survive unified settings sync',
    () async {
      final config = serverConfig();
      (config['appearance'] as Map).addAll(<String, Object>{
        'quotesNotesSideBySide': true,
        'quotesNotesRatio': 0.68,
      });
      final h = buildHarness(serverResponse: config);
      addTearDown(h.container.dispose);
      await h.ctrl.loadPersisted();

      expect(
        h.container.read(uiSettingsProvider).quotesNotesSideBySide,
        isTrue,
      );
      expect(h.container.read(uiSettingsProvider).quotesNotesRatio, 0.68);
      h.ctrl.setQuotesNotesSideBySide(false);
      h.ctrl.setQuotesNotesRatio(0.27);
      await h.ctrl.flushUnifiedSync();
      expect(jsonDecode(h.lastPatchBody()), {
        'appearance': {
          'quotesNotesSideBySide': false,
          'quotesNotesRatio': 0.27,
        },
      });
      final mirror = parseJsonc(await File(h.mirrorPath).readAsString());
      expect((mirror['appearance'] as Map)['quotesNotesRatio'], 0.27);
    },
  );

  test('loadUnified: сервер недоступен → читаем локальный файл', () async {
    final mirrorPath = '${tmpDir.path}${Platform.pathSeparator}settings.jsonc';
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

  test(
    'grouping and Home row limit survive sync and offline restart',
    () async {
      final config = serverConfig()
        ..['libraryView'] = {
          'defaultGroupBy': 'franchise',
          'homeClampRows': false,
        };
      final h = buildHarness(serverResponse: config);
      addTearDown(h.container.dispose);
      await h.ctrl.loadPersisted();
      expect(h.container.read(uiSettingsProvider).defaultGroupBy, 'franchise');
      expect(h.container.read(uiSettingsProvider).homeClampRows, isFalse);

      await h.ctrl.setDefaultGroupBy('all');
      await h.ctrl.setHomeClampRows(true);
      await h.ctrl.flushUnifiedSync();
      expect(jsonDecode(h.lastPatchBody()), {
        'libraryView': {'defaultGroupBy': 'all', 'homeClampRows': true},
      });

      final offline = buildHarness(serverAlive: false);
      addTearDown(offline.container.dispose);
      await offline.ctrl.loadPersisted();
      expect(offline.container.read(uiSettingsProvider).defaultGroupBy, 'all');
      expect(offline.container.read(uiSettingsProvider).homeClampRows, isTrue);

      h.ctrl.resetUnified();
      expect(h.container.read(uiSettingsProvider).defaultGroupBy, 'status');
      expect(h.container.read(uiSettingsProvider).homeClampRows, isTrue);
    },
  );

  test('setters send only the edited settings in a merge patch', () async {
    final h = buildHarness(serverResponse: serverConfig());
    await h.ctrl.loadPersisted();

    await h.ctrl.setCastSize('manga', PeopleCardSize.large);
    await h.ctrl.setSortOption('title');
    await h.ctrl.setGroupByType(true);
    await h.ctrl.setOnCloseAction(OnCloseActionPref.tray);
    await h.ctrl.setPace(paceKindChapter, 7);
    await h.ctrl.setWindowGeometry(
      const WindowGeometry(
        width: 1024,
        height: 768,
        x: 5,
        y: 10,
        isMaximized: false,
      ),
    );
    await h.ctrl.flushUnifiedSync();

    final sent = jsonDecode(h.lastPatchBody()) as Map<String, dynamic>;
    final appearance = sent['appearance'] as Map;
    expect(appearance['castSizeByCategory'], containsPair('manga', 'large'));
    expect(appearance['castSizeByCategory'], isNot(contains('anime')));
    final library = sent['libraryView'] as Map;
    expect(library['defaultSort'], 'title');
    expect(
      library['sortDescending'],
      isFalse,
      reason: 'title — по возрастанию',
    );
    expect(library['defaultGroupBy'], 'type');
    final window = sent['window'] as Map;
    expect(window['closeBehavior'], 'tray');
    expect(window['width'], 1024);
    expect((sent['readingAndPace'] as Map)['defaultChapterPace'], 7);
    expect(sent, isNot(contains('network')));
  });

  test('switching servers discards the old server patch and loads the new snapshot', () async {
    final h = buildHarness(
      responseForUrl: (baseUrl) => {
        ...serverConfig(),
        'network': {'proxyUrl': baseUrl},
      },
    );
    addTearDown(h.container.dispose);
    await h.ctrl.loadUnified();
    await h.ctrl.setAppIcon('alt');
    h.ctrl.resetUnified();
    h.dio.options.baseUrl = 'https://other.example';
    await h.ctrl.loadUnified();
    expect(h.ctrl.unifiedSnapshot()['network'], {
      'proxyUrl': 'https://other.example',
    });
    await h.ctrl.setWindowGeometry(
      const WindowGeometry(width: 1050, height: 800),
    );
    await h.ctrl.flushUnifiedSync();
    final sent = jsonDecode(h.lastPatchBody()) as Map<String, dynamic>;
    expect(sent.keys, ['window']);
  });

  test(
    'an in-flight settings response preserves a newer status order',
    () async {
      final firstPatchStarted = Completer<void>();
      final releaseFirstPatch = Completer<void>();
      final h = buildHarness(
        serverResponse: serverConfig(),
        syncDebounce: const Duration(minutes: 1),
        beforePatchResponse: () async {
          if (firstPatchStarted.isCompleted) return;
          firstPatchStarted.complete();
          await releaseFirstPatch.future;
        },
      );
      addTearDown(h.container.dispose);
      await h.ctrl.loadPersisted();
      await h.ctrl.setStatusGroupOrder([MediaStatus.completed]);
      final firstSync = h.ctrl.flushUnifiedSync();
      await firstPatchStarted.future;
      await h.ctrl.setStatusGroupOrder([MediaStatus.onHold]);
      releaseFirstPatch.complete();
      await firstSync;
      await h.ctrl.flushUnifiedSync();

      const statusOrder = [
        'onHold',
        'inProgress',
        'planned',
        'completed',
        'dropped',
      ];
      final saved = jsonDecode(h.lastPatchBody()) as Map<String, dynamic>;
      expect(saved, {
        'libraryView': {'statusGroupOrder': statusOrder},
      });
      expect(
        h.ctrl.unifiedSnapshot()['libraryView'],
        containsPair('statusGroupOrder', statusOrder),
      );
    },
  );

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

    final sent = jsonDecode(h.lastPatchBody()) as Map<String, dynamic>;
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

  test(
    'applyImportedJsonc: импорт файла применяет настройки и уходит на сервер',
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

      expect(h.lastPatchBody(), isEmpty);
    },
  );

  test(
    'applyImportedJsonc: битый файл возвращает ошибку и ничего не меняет',
    () async {
      final h = buildHarness();
      await h.ctrl.loadPersisted();
      final before = h.container.read(uiSettingsProvider).onCloseAction;

      final error = await h.ctrl.applyImportedJsonc('{ "window": ');
      expect(error, isNotNull);
      expect(h.container.read(uiSettingsProvider).onCloseAction, before);
    },
  );

  test(
    'clampWindowGeometry: окно возвращается на монитор и вписывается в него',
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
        reason:
            'окно обязано пересекаться с монитором, на который указывает x/y',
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
    },
  );
}
