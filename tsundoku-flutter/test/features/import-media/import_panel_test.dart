import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/features/import-media/import_panel.dart';
import 'package:tsundoku_flutter/features/import-media/import_preview_modal.dart';
import 'package:tsundoku_flutter/features/import-media/mangalib_auth.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/jobs_client.dart';
import 'package:tsundoku_flutter/shared/api/server_connections.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart' as app_i18n;
import 'package:tsundoku_flutter/shared/platform/platform.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/dtos.dart';
import 'package:tsundoku_flutter/shared/ui/context_menu_controller.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_image.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';
import 'package:tsundoku_flutter/widgets/layout/background_jobs_modal.dart';

class _SmartDestinationSettings extends UiSettingsController {
  @override
  UiSettingsState build() => const UiSettingsState(
    importPresets: {
      'anilist': ImportPreset(
        lastUsername: 'reader',
        addToList: true,
        targetListId: 'l2',
      ),
    },
  );
}

class _ImportPicker implements PlatformService {
  String? next;
  List<String>? extensions;
  String? copied;
  final opened = <String>[];
  final saved = <({String name, Uint8List bytes})>[];

  @override
  Future<void> openExternalUrl(String url) async => opened.add(url);

  @override
  Future<void> saveFile({
    required String suggestedName,
    required Uint8List bytes,
    bool atomic = false,
  }) async {
    saved.add((name: suggestedName, bytes: bytes));
  }

  @override
  Future<void> copyText(String text) async {
    copied = text;
  }

  @override
  Future<({String name, Uint8List bytes})?> pickFile({
    List<String>? allowedExtensions,
  }) async {
    extensions = allowedExtensions;
    final name = next;
    return name == null ? null : (name: name, bytes: Uint8List(16));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _LocalServer extends ServerConnectionsController {
  @override
  ServerConnectionsState build() => const ServerConnectionsState(
    profiles: [
      ServerProfile(
        id: 'local',
        name: 'Local',
        url: 'http://localhost:5150',
        isLocalAuto: true,
      ),
    ],
  );
}

class _CapturingAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  final List<Object?> bodies = [];
  bool mangalibConnected = false;
  int? mangalibUserId;
  int? detectedProfile;
  String? mangalibMaskedKey;
  DioException Function(RequestOptions)? importError;
  bool rejectCommit = false;
  Completer<void>? commitGate;
  List<Map<String, dynamic>>? previewItemsOverride;
  Map<String, dynamic>? fileReport;
  Map<String, dynamic>? commitResponseOverride;

  RequestOptions? get lastPreviewRequest => requests
      .where((r) => r.path.contains('/api/media/import/preview'))
      .lastOrNull;

  Object? get lastPreviewBody {
    final idx = requests.lastIndexWhere(
      (r) => r.path.contains('/api/media/import/preview'),
    );
    return idx != -1 ? bodies[idx] : null;
  }

  RequestOptions? get lastCommitRequest => requests
      .where((r) => r.path.contains('/api/media/import/commit'))
      .lastOrNull;

  Object? get lastCommitBody {
    final idx = requests.lastIndexWhere(
      (r) => r.path.contains('/api/media/import/commit'),
    );
    return idx != -1 ? bodies[idx] : null;
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    bodies.add(options.data);

    final path = options.uri.path;
    if (path == '/api/media/pending-matches' &&
        commitResponseOverride?['clarificationCount'] == 1) {
      return ResponseBody.fromString(
        jsonEncode([
          {
            'id': 'pending-2',
            'type': 'manga',
            'title': 'Pending fixture',
            'candidates': [
              {
                'title': 'Fixture match',
                'type': 'manga',
                'externalSource': 'anilist',
                'externalId': '55',
              },
            ],
          },
        ]),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path.contains('/api/lists')) {
      return ResponseBody.fromString(
        jsonEncode([
          {
            'id': 'l1',
            'name': 'Избранное',
            'itemsCount': 5,
            'updatedAt': '2024-01-01T00:00:00Z',
            'isSmart': false,
          },
          {
            'id': 'l2',
            'name': 'Films by rule',
            'itemsCount': 10,
            'updatedAt': '2024-01-01T00:00:00Z',
            'isSmart': true,
          },
        ]),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path == '/api/settings/sources/steam/key') {
      return ResponseBody.fromString(
        '{"success":true,"hasKey":true}',
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path == '/api/media/import/dump/bookmarks.json') {
      return ResponseBody.fromBytes(utf8.encode('{"shelves":2}'), 200);
    }
    if (path == '/api/settings/sources/mangalib/detect-token') {
      if (detectedProfile != null) {
        mangalibConnected = true;
        mangalibUserId = detectedProfile;
      }
      return ResponseBody.fromString(
        jsonEncode({
          'success': detectedProfile != null,
          'userId': detectedProfile,
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path.contains('/api/settings/sources/mangalib/key')) {
      if (options.method == 'PUT') {
        mangalibConnected = (options.data as Map)['apiKey'] != '';
        mangalibUserId = mangalibConnected ? 111 : null;
      }
      return ResponseBody.fromString(
        jsonEncode({
          'success': true,
          'hasKey': mangalibConnected,
          'maskedKey': mangalibMaskedKey,
          'userId': mangalibUserId,
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path.contains('/api/sources') ||
        path.contains('/api/settings/sources')) {
      return ResponseBody.fromString(
        jsonEncode([
          {'id': 'steam', 'name': 'Steam', 'hasKey': true},
          {'id': 'mangalib', 'name': 'MangaLib', 'hasKey': mangalibConnected},
        ]),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path.contains('/api/media/import/preview')) {
      if (importError != null) {
        throw importError!(options);
      }
      final provider = options.data is FormData
          ? Map<String, String>.fromEntries(
              (options.data as FormData).fields,
            )['provider']!
          : (options.data is Map)
          ? (options.data['provider']?.toString() ?? 'anilist')
          : 'anilist';
      final items =
          previewItemsOverride ??
          [
            {
              'title': 'Berserk',
              'originalTitle': 'ベルセルク',
              'type': 'manga',
              'status': 2,
              'score': 10,
              'currentProgress': 374,
              'totalCount': 374,
              'author': 'Kentaro Miura',
              'releaseYear': 1989,
              'previewId': '$provider-1',
              'sourceProvider': provider,
              'sourceSiteName': provider == 'mangalib' ? 'MangaLib' : 'AniList',
              'sourceListName': 'Прочитано',
              'isExistingInLibrary': false,
            },
            {
              'title': 'Steins;Gate',
              'type': 'tvshow',
              'status': 2,
              'score': 9,
              'currentProgress': 24,
              'totalCount': 24,
              'releaseYear': 2011,
              'previewId': '$provider-2',
              'sourceProvider': provider,
              'sourceSiteName': provider == 'mangalib' ? 'AnimeLib' : 'AniList',
              'sourceListName': 'Прочитано',
              'isExistingInLibrary': false,
            },
            {
              'title': 'Already Added Title',
              'type': 'manga',
              'status': 1,
              'currentProgress': 12,
              'previewId': '$provider-3',
              'sourceProvider': provider,
              'sourceSiteName': provider == 'mangalib'
                  ? 'RanobeLib'
                  : 'AniList',
              'sourceListName': 'Читаю',
              'isExistingInLibrary': true,
            },
          ];
      final existingCount = items
          .where((i) => i['isExistingInLibrary'] == true)
          .length;
      final probableCount = items
          .where((i) => i['duplicateStatus'] == 'ProbableDuplicate')
          .length;
      final countsByList = <String, int>{};
      final countsBySite = <String, int>{};
      for (final item in items) {
        final listName = (item['sourceListName'] as String?) ?? '';
        if (listName.isNotEmpty) {
          countsByList[listName] = (countsByList[listName] ?? 0) + 1;
        }
        final siteName = (item['sourceSiteName'] as String?) ?? '';
        if (siteName.isNotEmpty) {
          countsBySite[siteName] = (countsBySite[siteName] ?? 0) + 1;
        }
      }
      return ResponseBody.fromString(
        jsonEncode({
          'provider': provider,
          if (provider == 'steam' && options.data is Map)
            'steamId64': (options.data as Map)['steamId'],
          'items': items,
          'totalCount': items.length,
          'newCount': items.length - existingCount - probableCount,
          'existingCount': existingCount,
          'probableDuplicateCount': probableCount,
          'countsByList': countsByList,
          'countsBySite': countsBySite,
          if (fileReport != null) 'fileReport': fileReport,
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path.contains('/api/media/import/commit')) {
      await commitGate?.future;
      if (rejectCommit) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        );
      }
      if (commitResponseOverride != null) {
        return ResponseBody.fromString(
          jsonEncode(commitResponseOverride),
          200,
          headers: {
            Headers.contentTypeHeader: ['application/json'],
          },
        );
      }
      final count = options.data is Map && options.data['items'] is List
          ? (options.data['items'] as List).length
          : 0;
      return ResponseBody.fromString(
        jsonEncode({
          'totalFound': count,
          'importedCount': count,
          'skippedDuplicates': 0,
          'targetListId': 'l1',
          'targetListName': 'Избранное',
          'skippedTitles': <String>[],
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    return ResponseBody.fromString(
      jsonEncode(<String, dynamic>{}),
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
  VoidCallback? onImportCompleted,
  ValueChanged<String>? onNavigateToList,
  ValueChanged<String>? onNavigateToMedia,
  bool showJobs = false,
  bool localServer = false,
  VoidCallback? onClose,
  bool showCloseButton = false,
  _CapturingAdapter? adapter,
}) {
  // The large preview crosses Dio's isolate decoding threshold. Keep the
  // fixture inside the widget tester's fake clock, like the 5000-row tests.
  final dio = Dio()
    ..transformer = SyncTransformer()
    ..httpClientAdapter = adapter ?? _CapturingAdapter();
  final panel = SingleChildScrollView(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: ImportPanel(
        onImportCompleted: onImportCompleted,
        onNavigateToList: onNavigateToList,
        onNavigateToMedia: onNavigateToMedia,
        onClose: onClose,
        showCloseButton: showCloseButton,
      ),
    ),
  );
  return ProviderScope(
    overrides: [
      apiClientProvider.overrideWithValue(TsundokuApi(dio)),
      if (localServer) serverConnectionsProvider.overrideWith(_LocalServer.new),
    ],
    child: MaterialApp(
      theme: buildTsundokuTheme(),
      home: Scaffold(
        body: showJobs
            ? Consumer(
                builder: (context, ref, _) => Stack(
                  children: [
                    panel,
                    if (ref.watch(
                      jobsClientProvider.select((state) => state.isModalOpen),
                    ))
                      const BackgroundJobsModal(),
                  ],
                ),
              )
            : panel,
      ),
    ),
  );
}

Future<void> _pumpSubject(
  WidgetTester tester, {
  VoidCallback? onImportCompleted,
  ValueChanged<String>? onNavigateToList,
  ValueChanged<String>? onNavigateToMedia,
  bool showJobs = false,
  bool localServer = false,
  VoidCallback? onClose,
  bool showCloseButton = false,
  _CapturingAdapter? adapter,
}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    _buildSubject(
      onImportCompleted: onImportCompleted,
      onNavigateToList: onNavigateToList,
      onNavigateToMedia: onNavigateToMedia,
      showJobs: showJobs,
      localServer: localServer,
      onClose: onClose,
      showCloseButton: showCloseButton,
      adapter: adapter,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('large-text narrow import retains a reachable commit action', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var commits = 0;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 720),
                textScaler: TextScaler.linear(2),
              ),
              child: ImportPreviewModal(
                isOpen: true,
                preview: const ImportPreviewResponseDto(
                  provider: 'anixart',
                  totalCount: 1,
                  newCount: 1,
                  existingCount: 0,
                  items: [
                    ParsedMediaItemDto(
                      title: 'The long way home',
                      type: 'anime',
                      status: 2,
                      previewId: 'item',
                    ),
                  ],
                ),
                onClose: () {},
                onConfirmCommit:
                    (items, {totalPreviewCount, skippedItems}) async {
                      expect(items.single.previewId, 'item');
                      commits++;
                    },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final selectAll = find.text('Выбрать все видимые');
    await tester.ensureVisible(selectAll);
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(selectAll),
      isSemantics(isChecked: true, hasTapAction: true),
    );
    Focus.of(tester.element(selectAll)).requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(tester.getSemantics(selectAll), isSemantics(isChecked: false));
    await tester.tap(selectAll);
    await tester.pumpAndSettle();
    expect(tester.getSemantics(selectAll), isSemantics(isChecked: true));
    final action = find.descendant(
      of: find.byType(ImportPreviewModal),
      matching: find.byType(FilledButton),
    );
    expect(action, findsOneWidget);
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(commits, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a rejected file can be replaced before reviewing valid items', (
    tester,
  ) async {
    final previous = platformService;
    addTearDown(() => platformService = previous);
    final picker = _ImportPicker();
    platformService = picker;
    final adapter = _CapturingAdapter()
      ..previewItemsOverride = []
      ..fileReport = {
        'format': 'json',
        'sourceCount': 3,
        'acceptedCount': 0,
        'rejectedCount': 3,
        'rejectedRows': [
          {'position': 0, 'reason': 'invalidRecord'},
          {'position': 1, 'reason': 'missingTitle'},
        ],
      };
    await _pumpSubject(tester, adapter: adapter);
    Future<void> tap(String label) async {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tap('Свой файл');
    final zone = tester.widget<PlatformDropZone>(find.byType(PlatformDropZone));
    zone.onFilesDropped([(name: 'bad.json', bytes: Uint8List(16), path: null)]);
    await tester.pumpAndSettle();
    await tap('Начать импорт');
    expect(find.text('В файле 3 · Принято 0 · Отклонено 3'), findsOneWidget);
    expect(find.text('Индекс JSON 1 · Нет названия'), findsOneWidget);
    expect(find.textContaining('Показаны первые 2'), findsOneWidget);
    expect(find.text('Проверить принятые записи'), findsNothing);
    await tap('Выбрать исправленный файл');
    expect(find.text('Проверка файла'), findsOneWidget);
    picker.next = 'fixed.csv';
    await tap('Выбрать исправленный файл');
    expect(find.text('fixed.csv'), findsOneWidget);
    expect(adapter.lastCommitRequest, isNull);
    adapter
      ..previewItemsOverride = null
      ..fileReport = {
        'format': 'csv',
        'sourceCount': 4,
        'acceptedCount': 3,
        'rejectedCount': 1,
        'rejectedRows': [
          {'position': 2, 'reason': 'unknownType'},
        ],
      };
    await tap('Начать импорт');
    expect(find.textContaining('Запись CSV 2'), findsOneWidget);
    await tap('Проверить принятые записи');
    await tap('Steins;Gate');
    await tap('Проверка файла');
    await tap('Проверить принятые записи');
    await tap('Импортировать (1)');
    final body = adapter.lastCommitBody! as Map;
    expect(body['totalPreviewCount'], 3);
    expect((body['items'] as List).single['title'], 'Berserk');
  });

  testWidgets('loads import dependencies only when their form needs them', (
    tester,
  ) async {
    final adapter = _CapturingAdapter();
    await _pumpSubject(tester, adapter: adapter);

    int calls(String path) =>
        adapter.requests.where((r) => r.uri.path == path).length;
    expect(calls('/api/lists'), 0);
    expect(calls('/api/settings/sources'), 0);
    expect(calls('/api/settings/sources/steam/key'), 0);
    expect(calls('/api/settings/sources/mangalib/key'), 0);

    await tester.tap(find.text('Steam'));
    await tester.pumpAndSettle();
    expect(calls('/api/settings/sources/steam/key'), 1);
    expect(calls('/api/settings/sources'), 0);
    expect(calls('/api/lists'), 0);

    await tester.tap(find.text('MangaLib'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Steam'));
    await tester.pumpAndSettle();
    expect(calls('/api/settings/sources/steam/key'), 1);
    expect(calls('/api/settings/sources/mangalib/key'), 1);
  });

  testWidgets('renders the enabled import providers', (tester) async {
    await _pumpSubject(tester);

    expect(find.text('AniList'), findsOneWidget);
    expect(find.text('MangaLib'), findsOneWidget);
    expect(find.text('Steam'), findsOneWidget);
    expect(find.text('Anixart'), findsOneWidget);
    expect(find.text('Свой файл'), findsOneWidget);
    await tester.tap(find.text('Свой файл'));
    await tester.pumpAndSettle();
    for (final name in [
      'MyAnimeList',
      'Shikimori',
      'Letterboxd',
      'Goodreads',
    ]) {
      expect(find.text(name), findsOneWidget);
    }
  });

  testWidgets(
    'file templates disclose together and confirm the copied format',
    (tester) async {
      final previous = platformService;
      addTearDown(() => platformService = previous);
      final picker = _ImportPicker();
      platformService = picker;
      await _pumpSubject(tester);
      await tester.tap(find.text('Свой файл'));
      await tester.pumpAndSettle();
      final row = find.byKey(const ValueKey('import-templates'));
      final labels = app_i18n.translationsFor(app_i18n.Locale.ru);
      final copy = find.text(labels.common.copy);
      final copied = find.text(labels.common.copied);
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      expect(tester.getSemantics(row), isSemantics(isExpanded: false));
      await tester.tapAt(tester.getRect(row).centerRight - const Offset(12, 0));
      await tester.pumpAndSettle();
      expect(tester.getSemantics(row), isSemantics(isExpanded: true));
      expect(copy, findsNWidgets(2));
      await tester.ensureVisible(copy.last);
      await tester.pumpAndSettle();
      await tester.tap(copy.last);
      await tester.pumpAndSettle();
      expect(picker.copied, startsWith('title,type,status,'));
      final csv = find.text(labels.importModal.templateCsvLabel);
      expect(tester.getCenter(copied).dy, closeTo(tester.getCenter(csv).dy, 1));
      await tester.pump(const Duration(seconds: 2));
      expect(copy, findsNWidgets(2));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(csv, findsNothing);
    },
  );

  for (final (label, provider, file, extensions) in [
    ('Goodreads', 'goodreads', 'books.csv', '.csv'),
    ('Letterboxd', 'letterboxd', 'diary.csv', '.csv'),
    ('MyAnimeList', 'mal', 'anime.xml.gz', '.xml, .json, .gz'),
    ('Shikimori', 'shikimori', 'list.json', '.xml, .json'),
  ]) {
    testWidgets('$label opens only the offline file preview', (tester) async {
      final adapter = _CapturingAdapter();
      await _pumpSubject(tester, adapter: adapter);
      await tester.tap(find.text('Свой файл'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(find.text('Поддерживаемые форматы: $extensions'), findsOneWidget);
      final zone = tester.widget<PlatformDropZone>(
        find.byType(PlatformDropZone),
      );
      zone.onFilesDropped([(name: file, bytes: Uint8List(20), path: null)]);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Начать импорт'));
      await tester.tap(find.text('Начать импорт'));
      await tester.pumpAndSettle();
      final form = adapter.lastPreviewBody! as FormData;
      expect(Map.fromEntries(form.fields)['provider'], provider);
      expect(form.files.single.value.filename, file);
      expect(find.byType(ImportPreviewModal), findsOneWidget);
      expect(adapter.lastCommitRequest, isNull);
    });
  }

  testWidgets('switches to Steam provider and shows Steam inputs', (
    tester,
  ) async {
    await _pumpSubject(tester);

    await tester.tap(find.text('Steam'));
    await tester.pumpAndSettle();

    expect(find.text('Публичный профиль'), findsOneWidget);
    expect(
      find.text('SteamID64 или ссылка на публичный профиль'),
      findsOneWidget,
    );
    expect(
      find.text('Steam Web API key (необязательно, если настроен на сервере)'),
      findsOneWidget,
    );
    expect(
      find.text('Пропускать игры с временем менее 2 часов'),
      findsOneWidget,
    );
    final link = find.text(
      'Получить API-ключ Steam: steamcommunity.com/dev/apikey',
    );
    await tester.ensureVisible(link);
    expect(link.hitTestable(), findsOneWidget);
    final linkArea = find.ancestor(
      of: link,
      matching: find.byType(LinkContextArea),
    );
    expect(
      tester.widget<LinkContextArea>(linkArea).url,
      'https://steamcommunity.com/dev/apikey',
    );
    final platform = _ImportPicker();
    final previous = platformService;
    platformService = platform;
    addTearDown(() => platformService = previous);
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(platform.opened, ['https://steamcommunity.com/dev/apikey']);
  });

  testWidgets('Letterboxd explains watched status and blocks watchlist drops', (
    tester,
  ) async {
    final adapter = _CapturingAdapter();
    await _pumpSubject(tester, adapter: adapter);
    await tester.tap(find.text('Свой файл'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Letterboxd'));
    await tester.pumpAndSettle();
    expect(find.textContaining('отмечены как просмотренные'), findsOneWidget);
    final zone = tester.widget<PlatformDropZone>(find.byType(PlatformDropZone));
    zone.onFilesDropped([
      (name: 'WatchList (1).csv', bytes: Uint8List(20), path: null),
    ]);
    await tester.pumpAndSettle();
    expect(find.textContaining('Похоже, это список'), findsOneWidget);
    expect(find.text('WatchList (1).csv'), findsNothing);
    expect(adapter.lastPreviewRequest, isNull);
  });

  testWidgets('Steam file picker and drop zone accept only JSON', (
    tester,
  ) async {
    final previous = platformService;
    addTearDown(() => platformService = previous);
    final picker = _ImportPicker()..next = 'games.csv';
    platformService = picker;
    final adapter = _CapturingAdapter();
    await _pumpSubject(tester, adapter: adapter);
    await tester.tap(find.text('Steam'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('JSON-файл'));
    await tester.pumpAndSettle();
    expect(find.text('Поддерживаемые форматы: .json'), findsOneWidget);
    expect(find.textContaining('response.games'), findsOneWidget);
    expect(find.textContaining('CSV выберите «Свой файл»'), findsOneWidget);
    final pick = find.text('Перетащите файл сюда или нажмите для выбора');
    await tester.tap(pick);
    await tester.pumpAndSettle();
    expect(picker.extensions, ['json']);
    expect(find.text('games.csv'), findsNothing);
    expect(
      find.textContaining('Формат файла не поддерживается'),
      findsOneWidget,
    );
    picker.next = 'games.JSON';
    await tester.tap(pick);
    await tester.pumpAndSettle();
    expect(find.text('games.JSON'), findsOneWidget);
    final zone = tester.widget<PlatformDropZone>(find.byType(PlatformDropZone));
    zone.onFilesDropped([(name: 'new.csv', bytes: Uint8List(20), path: null)]);
    await tester.pumpAndSettle();
    expect(find.text('games.JSON'), findsNothing);
    expect(find.text('new.csv'), findsNothing);
    expect(
      find.textContaining('Формат файла не поддерживается'),
      findsOneWidget,
    );
    expect(adapter.lastPreviewRequest, isNull);
    await tester.tap(find.text('Свой файл'));
    await tester.pumpAndSettle();
    picker.next = 'new.csv';
    await tester.tap(pick);
    await tester.pumpAndSettle();
    expect(picker.extensions, ['json', 'csv']);
    expect(find.text('new.csv'), findsOneWidget);
  });

  testWidgets(
    'AniList preview opens ImportPreviewModal and commits only selected items',
    (tester) async {
      final adapter = _CapturingAdapter();
      var importCompleted = false;

      await _pumpSubject(
        tester,
        onImportCompleted: () => importCompleted = true,
        adapter: adapter,
      );

      // Click import with empty username
      await tester.ensureVisible(find.text('Начать импорт'));
      await tester.tap(find.text('Начать импорт'));
      await tester.pumpAndSettle();

      expect(
        find.text('Введите никнейм пользователя AniList.'),
        findsOneWidget,
      );

      // Enter username
      await tester.enterText(
        find
            .descendant(
              of: find.byType(TsundokuTextField),
              matching: find.byType(TextField),
            )
            .first,
        'Mai-kun',
      );
      await tester.pumpAndSettle();

      // Start preview
      await tester.ensureVisible(find.text('Начать импорт'));
      await tester.tap(find.text('Начать импорт'));
      await tester.pumpAndSettle();

      expect(
        adapter.lastPreviewRequest?.path,
        contains('/api/media/import/preview'),
      );
      expect(
        adapter.lastPreviewRequest?.receiveTimeout,
        const Duration(minutes: 5),
      );
      expect((adapter.lastPreviewBody as Map)['provider'], 'anilist');
      expect((adapter.lastPreviewBody as Map)['username'], 'Mai-kun');
      expect(importCompleted, isFalse);

      // ImportPreviewModal is open with summary & 2 'Прочитано' items checked (3rd is existing).
      expect(find.byType(ImportPreviewModal), findsOneWidget);
      expect(find.text('Предпросмотр импорта'), findsOneWidget);
      expect(find.text('Найдено 3', findRichText: true), findsOneWidget);
      expect(find.text('Выбрано 2', findRichText: true), findsOneWidget);
      expect(
        find.text('Уже в медиатеке 1', findRichText: true),
        findsOneWidget,
      );

      // Both groups and all items are immediately visible in the two-column layout
      expect(find.text('Berserk'), findsOneWidget);
      expect(find.text('Steins;Gate'), findsOneWidget);
      expect(find.text('Already Added Title'), findsOneWidget);
      expect(find.text('Уже в медиатеке'), findsWidgets);

      // Uncheck Steins;Gate so only Berserk (1 item) gets committed
      await tester.tap(find.text('Steins;Gate'));
      await tester.pumpAndSettle();
      expect(find.text('Импортировать (1)'), findsOneWidget);

      await tester.tap(find.text('Импортировать (1)'));
      await tester.pumpAndSettle();

      expect(
        adapter.lastCommitRequest?.path,
        contains('/api/media/import/commit'),
      );
      final committedItems =
          (adapter.lastCommitBody as Map)['items'] as List<dynamic>;
      expect(committedItems.length, 1);
      expect((committedItems.first as Map)['title'], 'Berserk');
      expect(importCompleted, isTrue);

      expect(find.text('Импорт завершён'), findsOneWidget);
      expect(find.text('1'), findsWidgets);
    },
  );

  testWidgets('Steam profile sends correct preview payload', (tester) async {
    final adapter = _CapturingAdapter();

    await _pumpSubject(tester, adapter: adapter);

    await tester.tap(find.text('Steam'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find
          .descendant(
            of: find.byType(TsundokuTextField),
            matching: find.byType(TextField),
          )
          .first,
      '76561198000000001',
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Начать импорт'));
    await tester.tap(find.text('Начать импорт'));
    await tester.pumpAndSettle();

    expect(
      adapter.lastPreviewRequest?.path,
      contains('/api/media/import/preview'),
    );
    expect(adapter.lastPreviewBody, {
      'provider': 'steam',
      'steamId': '76561198000000001',
      'minPlaytimeMinutes': 120,
    });
    expect(find.text('Предпросмотр импорта'), findsOneWidget);
  });

  testWidgets(
    'Steam import applies key consent, playtime and achievement choices',
    (tester) async {
      const id = '76561198000000001';
      const synthetic = 'fixture-only';
      final adapter = _CapturingAdapter()
        ..previewItemsOverride = [
          {
            'previewId': 'steam-1',
            'title': 'Fixture Game',
            'type': 'game',
            'status': 1,
            'platform': 'PC',
            'externalId': '42',
            'externalSource': 'steam',
          },
        ];
      await _pumpSubject(tester, adapter: adapter);
      Future<void> tap(String label) async {
        final target = find.text(label);
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await tap('Steam');
      final fields = find.descendant(
        of: find.byType(TsundokuTextField),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.first, id);
      final secret = find.byWidgetPredicate(
        (w) => w is TextField && w.obscureText,
      );
      await tester.enterText(secret, synthetic);
      await tester.pumpAndSettle();
      final saved = adapter.requests.where(
        (r) => r.method == 'PUT' && r.path.endsWith('/sources/steam/key'),
      );
      await tap('Сохранить ключ в настройках');
      await tap('Пропускать игры с временем менее 2 часов');
      await tap('Подтянуть выбитые достижения из Steam профиля');
      expect(saved, isEmpty);
      await tap('Начать импорт');
      expect(adapter.lastPreviewBody, {
        'provider': 'steam',
        'steamId': id,
        'steamApiKey': synthetic,
      });
      expect(saved.single.data, {'apiKey': synthetic});
      expect(adapter.lastCommitRequest, isNull);
      // The completed-only preset leaves an in-progress game unchecked.
      final submit = find.widgetWithText(FilledButton, 'Импортировать (0)');
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      await tap('Fixture Game');
      await tap('Импортировать (1)');
      final commit = adapter.lastCommitBody! as Map;
      expect(commit['syncSteamPlayer'], isFalse);
      expect(commit['steamId64'], id);
      expect(commit['steamApiKey'], synthetic);
      expect(
        (commit['items'] as List).single,
        containsPair('title', 'Fixture Game'),
      );
      expect(find.text('Импорт завершён'), findsOneWidget);
    },
  );

  testWidgets('toggles addToList and shows new list text field', (
    tester,
  ) async {
    await _pumpSubject(tester);

    expect(find.byType(FilterChip), findsNothing);
    expect(find.text('Название нового списка'), findsNothing);

    await tester.tap(find.text('Добавить импортированные тайтлы в список'));
    await tester.pumpAndSettle();

    expect(find.text('Название нового списка'), findsOneWidget);
  });

  testWidgets('F06a only manual lists are import destinations', (tester) async {
    await _pumpSubject(tester);
    await tester.tap(find.text('Добавить импортированные тайтлы в список'));
    await tester.pumpAndSettle();
    final existing = find.text('В существующий список');
    await tester.ensureVisible(existing);
    await tester.tap(existing);
    await tester.pumpAndSettle();
    final dropdown = find.byType(DropdownButtonFormField<String>);
    final choices = tester.widgetList<DropdownMenuItem<String>>(
      find.descendant(
        of: dropdown,
        matching: find.byType(DropdownMenuItem<String>, skipOffstage: false),
        skipOffstage: false,
      ),
    );
    expect(choices.map((item) => item.value), ['l1']);
  });

  testWidgets('F06a preset pointing to a smart list needs a new choice', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final adapter = _CapturingAdapter();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          uiSettingsProvider.overrideWith(_SmartDestinationSettings.new),
        ],
        child: _buildSubject(adapter: adapter),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('reader'), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
    final start = find.text('Начать импорт');
    await tester.ensureVisible(start);
    await tester.tap(start);
    await tester.pumpAndSettle();
    expect(find.text('Выберите список.'), findsOneWidget);
    expect(adapter.lastPreviewRequest, isNull);
    expect(adapter.lastCommitRequest, isNull);
  });

  testWidgets('switches across all active providers and modes without errors', (
    tester,
  ) async {
    await _pumpSubject(tester);

    expect(find.text('По никнейму профиля'), findsOneWidget);
    expect(find.text('Загрузить JSON-файл'), findsNothing);

    await tester.tap(find.text('MangaLib'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Файл JSON'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Мгновенный сборщик закладок'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Steam'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('JSON-файл'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    for (final label in ['Anixart', 'Свой файл']) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  Future<void> tapImportLabel(WidgetTester tester, String label) async {
    final control = find.text(label);
    await tester.ensureVisible(control);
    await tester.pumpAndSettle();
    await tester.tap(control);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'MangaLib session entry refresh and disconnect use isolated API',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final adapter = _CapturingAdapter();
      final platform = _ImportPicker();
      final previous = platformService;
      platformService = platform;
      addTearDown(() => platformService = previous);
      final labels = app_i18n
          .translationsFor(app_i18n.Locale.ru)
          .importModal
          .mangalibAuth;
      await _pumpSubject(tester, adapter: adapter, localServer: true);

      await tapImportLabel(tester, 'MangaLib');
      await tapImportLabel(tester, labels.openLoginPage);
      expect(platform.opened, ['https://auth.lib.social/auth/login']);
      await tapImportLabel(tester, labels.manualTokenTitle);
      final token = find.byWidgetPredicate(
        (w) => w is TextField && w.obscureText,
      );
      await tester.enterText(token, 'synthetic-session');
      await tapImportLabel(tester, labels.manualTokenSave);
      final keys = adapter.requests.where(
        (r) => r.method == 'PUT' && r.path.endsWith('/mangalib/key'),
      );
      expect(keys.single.data, containsPair('apiKey', 'synthetic-session'));
      expect(find.text(labels.sessionActive), findsOneWidget);
      expect(token, findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(userIdKey), '111');

      final detections = adapter.requests.where(
        (r) => r.method == 'POST' && r.path.endsWith('/mangalib/detect-token'),
      );
      final initial = detections.length;
      adapter.detectedProfile = 222;
      await tapImportLabel(tester, labels.refreshSession);
      expect(detections.length, initial + 1);
      expect(prefs.getString(userIdKey), '222');
      expect(find.textContaining('222'), findsWidgets);
      await tapImportLabel(tester, labels.logout);
      expect(keys, hasLength(2));
      expect(keys.last.data, containsPair('apiKey', ''));
      expect(prefs.getString(userIdKey), isNull);
      expect(find.text(labels.sessionActive), findsNothing);
      expect(find.text(labels.detectFromBrowser), findsOneWidget);
      adapter.detectedProfile = 333;
      await tapImportLabel(tester, labels.detectFromBrowser);
      expect(detections.length, initial + 2);
      expect(find.text(labels.sessionActive), findsOneWidget);
      expect(prefs.getString(userIdKey), '333');
    },
  );

  testWidgets(
    'MangaLib folder choices survive commit and save the exact dump',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final adapter = _CapturingAdapter()
        ..mangalibConnected = true
        ..mangalibUserId = 987654
        ..previewItemsOverride = [
          for (final folder in ['Shelf A', 'Shelf B'])
            {
              'title': 'Work $folder',
              'type': 'manga',
              'status': 2,
              'previewId': folder,
              'sourceProvider': 'mangalib',
              'sourceSiteName': 'MangaLib',
              'sourceListName': folder,
              'folderName': folder,
              'isCustomFolder': true,
            },
        ]
        ..commitResponseOverride = {
          'totalFound': 2,
          'importedCount': 2,
          'skippedDuplicates': 0,
          'dumpFileName': 'bookmarks.json',
          'dumpUrl': '/api/media/import/dump/bookmarks.json',
        };
      final platform = _ImportPicker();
      final previous = platformService;
      platformService = platform;
      addTearDown(() => platformService = previous);
      final labels = app_i18n.translationsFor(app_i18n.Locale.ru).importModal;
      await _pumpSubject(tester, adapter: adapter);

      await tapImportLabel(tester, 'MangaLib');
      await tapImportLabel(tester, labels.start);
      expect((adapter.lastPreviewBody as Map)['saveDump'], isTrue);
      await tapImportLabel(
        tester,
        labels.customFoldersCreateListFor(folder: 'Shelf A'),
      );
      expect(adapter.lastCommitRequest, isNull);
      await tapImportLabel(tester, labels.preview.importCountButton(count: 2));
      final body = adapter.lastCommitBody as Map;
      expect((body['items'] as List).map((item) => item['folderName']), [
        'Shelf A',
        'Shelf B',
      ]);
      final configs = jsonDecode(body['customFolderConfigs'] as String) as Map;
      expect(configs['Shelf A']['createList'], isFalse);
      expect(configs['Shelf B']['createList'], isTrue);
      expect(platform.saved, isEmpty);
      await tapImportLabel(tester, labels.downloadBookmarksDump);
      expect(platform.saved.single.name, 'bookmarks.json');
      expect(utf8.decode(platform.saved.single.bytes), '{"shelves":2}');
      expect(
        adapter.requests.where(
          (r) => r.path == '/api/media/import/dump/bookmarks.json',
        ),
        hasLength(1),
      );
    },
  );

  testWidgets(
    'MangaLib connected state always shows profile ID input prefilled with userId and previews SocialLib',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{userIdKey: '0'});
      final adapter = _CapturingAdapter()
        ..mangalibConnected = true
        ..mangalibUserId = 987654
        ..mangalibMaskedKey = 'eyJ0••••••••abcd';

      await _pumpSubject(tester, adapter: adapter);

      await tester.tap(find.text('MangaLib'));
      await tester.pumpAndSettle();

      expect(find.text('Сессия SocialLib активна'), findsOneWidget);
      expect(find.text('· ID: 987654'), findsOneWidget);
      expect(find.text('ID: 0'), findsNothing);
      expect(find.byIcon(LucideIcons.sparkles), findsNothing);
      expect(find.text('Обновить сессию'), findsNothing);
      expect(find.text('Ввести другой ID / ссылку'), findsNothing);

      // Profile input MUST always be visible immediately without clicking any reveal button
      expect(find.byType(TsundokuTextField), findsOneWidget);
      expect(
        find.text('ID пользователя или ссылка на профиль MangaLib'),
        findsOneWidget,
      );
      final fieldWidget = tester.widget<TextField>(
        find.descendant(
          of: find.byType(TsundokuTextField),
          matching: find.byType(TextField),
        ),
      );
      expect(fieldWidget.controller?.text, '987654');

      // Logical block order: mode -> session/ID input -> sites
      final modeY = tester
          .getTopLeft(find.text('Мгновенный сборщик закладок'))
          .dy;
      final sessionY = tester
          .getTopLeft(find.text('Сессия SocialLib активна'))
          .dy;
      final inputY = tester
          .getTopLeft(
            find.text('ID пользователя или ссылка на профиль MangaLib'),
          )
          .dy;
      final sitesY = tester
          .getTopLeft(find.text('Сайты экосистемы SocialLib'))
          .dy;
      expect(modeY, lessThan(sessionY));
      expect(sessionY, lessThan(inputY));
      expect(inputY, lessThan(sitesY));

      // Start preview -> opens modal with multi-site SocialLib chips
      await tester.ensureVisible(find.text('Начать импорт'));
      await tester.tap(find.text('Начать импорт'));
      await tester.pumpAndSettle();
      expect(
        adapter.lastPreviewRequest?.path,
        contains('/api/media/import/preview'),
      );
      expect((adapter.lastPreviewBody as Map)['profileUrlOrId'], '987654');
      expect((adapter.lastPreviewBody as Map)['provider'], 'mangalib');
      expect(
        (adapter.lastPreviewBody as Map).containsKey('statusIds'),
        isFalse,
      );

      // Groups on the left and site dropdown in the toolbar appear inside preview modal
      expect(find.text('Прочитано'), findsWidgets);
      expect(find.text('Читаю'), findsWidgets);
      expect(find.text('Все сайты (3)'), findsOneWidget);

      // Filter by AnimeLib via site dropdown shows only Steins;Gate
      await tester.tap(find.text('Все сайты (3)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('AnimeLib (1)').last);
      await tester.pumpAndSettle();
      expect(find.text('Steins;Gate'), findsOneWidget);
      expect(find.text('Berserk'), findsNothing);
      expect(find.text('Сайт: AnimeLib'), findsOneWidget);

      // Clear site filter via chip and search within preview modal
      final siteChip = find.widgetWithText(InputChip, 'Сайт: AnimeLib');
      await tester.tap(
        find.descendant(of: siteChip, matching: find.byIcon(Icons.clear)),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(ImportPreviewModal),
          matching: find.byType(TextField),
        ),
        'Berserk',
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(ListView).last,
          matching: find.text('Berserk'),
        ),
        findsOneWidget,
      );
      expect(find.text('Steins;Gate'), findsNothing);
    },
  );

  testWidgets(
    'MangaLib import timeout renders localized error without raw DioException',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final adapter = _CapturingAdapter()
        ..mangalibConnected = true
        ..mangalibMaskedKey = 'eyJ0••••••••abcd'
        ..importError = (opts) => DioException(
          requestOptions: opts,
          type: DioExceptionType.receiveTimeout,
          message: 'The request connection took longer than 0:00:15.000000. It was aborted. To get rid of this exception, try raising RequestOptions.receiveTimeout.',
        );

      await _pumpSubject(tester, adapter: adapter);

      await tester.tap(find.text('MangaLib'));
      await tester.pumpAndSettle();

      expect(find.text('Сессия SocialLib активна'), findsOneWidget);
      expect(find.text('· eyJ0••••••••abcd'), findsOneWidget);
      expect(find.textContaining('ID: 0'), findsNothing);
      expect(find.byType(TsundokuTextField), findsOneWidget);

      await tester.ensureVisible(find.text('Начать импорт'));
      await tester.tap(find.text('Начать импорт'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Сервер не успел завершить операцию'),
        findsOneWidget,
      );
      expect(find.textContaining('DioException'), findsNothing);
      expect(
        find.textContaining('RequestOptions.receiveTimeout'),
        findsNothing,
      );
    },
  );

  testWidgets(
    'MangaLib active session with null userId keeps ID field visible and previews without blocking',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final adapter = _CapturingAdapter()
        ..mangalibConnected = true
        ..mangalibUserId = null
        ..mangalibMaskedKey = 'eyJ0••••••••hbGc';

      await _pumpSubject(tester, adapter: adapter);

      await tester.tap(find.text('MangaLib'));
      await tester.pumpAndSettle();

      expect(find.text('Сессия SocialLib активна'), findsOneWidget);
      expect(find.text('· eyJ0••••••••hbGc'), findsOneWidget);
      expect(find.byType(TsundokuTextField), findsOneWidget);

      await tester.ensureVisible(find.text('Начать импорт'));
      await tester.tap(find.text('Начать импорт'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Укажите'), findsNothing);
      expect(
        adapter.lastPreviewRequest?.path,
        contains('/api/media/import/preview'),
      );
      expect((adapter.lastPreviewBody as Map)['profileUrlOrId'], '');
      expect(find.text('Предпросмотр импорта'), findsOneWidget);
    },
  );

  testWidgets(
    'ImportPreviewModal renders ExactMatch named badge and ProbableDuplicate comparison with actions',
    (tester) async {
      final adapter = _CapturingAdapter()
        ..previewItemsOverride = [
          {
            'title': 'Bastard',
            'type': 'manga',
            'status': 0,
            'author': 'Carnby Kim',
            'releaseYear': 2014,
            'totalCount': 94,
            'previewId': 'dup-exact',
            'sourceProvider': 'anilist',
            'sourceSiteName': 'AniList',
            'sourceListName': 'В планах',
            'isExistingInLibrary': true,
            'duplicateStatus': 'ExactMatch',
            'matchedLibraryItemId': 'id-1',
            'matchedLibraryTitle': 'Сволочь',
          },
          {
            'title': 'Monster',
            'type': 'manga',
            'status': 2,
            'author': 'Naoki Urasawa',
            'releaseYear': 1994,
            'totalCount': 162,
            'previewId': 'dup-prob',
            'sourceProvider': 'anilist',
            'sourceSiteName': 'AniList',
            'sourceListName': 'Прочитано',
            'isExistingInLibrary': false,
            'duplicateStatus': 'ProbableDuplicate',
            'matchedLibraryItemId': 'id-2',
            'matchedLibraryTitle': 'Монстр',
            'matchedLibraryAuthor': 'Урасава Наоки',
            'matchedLibraryReleaseYear': 1994,
            'matchedLibraryTotalCount': 162,
            'matchedLibraryScore': 10,
            'duplicateConfidence': 68,
          },
        ];

      await _pumpSubject(tester, adapter: adapter);
      await tester.enterText(
        find
            .descendant(
              of: find.byType(TsundokuTextField),
              matching: find.byType(TextField),
            )
            .first,
        'testuser',
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Начать импорт'));
      await tester.tap(find.text('Начать импорт'));
      await tester.pumpAndSettle();

      // Both duplicate indicators use the semantic warning mark.
      expect(find.byIcon(Icons.error_outline), findsWidgets);

      // Filter dropdown: Все / Только новые / Уже в медиатеке / Требует уточнения
      await tester.tap(find.text('Все'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Уже в медиатеке').last);
      await tester.pumpAndSettle();
      expect(find.text('Уже в библиотеке: «Сволочь»'), findsOneWidget);
      expect(find.text('Monster'), findsNothing);

      // Open filter dropdown and pick "Требует уточнения" -> shows Monster with comparison block
      await tester.tap(
        find
            .descendant(
              of: find.byType(ImportPreviewModal),
              matching: find.text('Уже в медиатеке'),
            )
            .last,
      );
      await tester.pumpAndSettle();
      expect(find.text('Требует уточнения'), findsOneWidget);
      await tester.tap(find.text('Требует уточнения'));
      await tester.pumpAndSettle();

      expect(find.text('Возможный дубликат (68% совпадение)'), findsOneWidget);
      expect(find.text('В «Уточнить»'), findsOneWidget);
      expect(find.text('Объединить'), findsOneWidget);
      expect(find.text('Добавить отдельно'), findsOneWidget);
      expect(find.text('Пропустить'), findsOneWidget);

      // Choose "Добавить отдельно" and commit
      await tester.tap(find.text('Добавить отдельно'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Импортировать (1)'));
      await tester.pumpAndSettle();

      final committed =
          (adapter.lastCommitBody as Map)['items'] as List<dynamic>;
      expect(committed, hasLength(1));
      expect((committed.first as Map)['resolutionAction'], 'CreateNew');
      final skipped =
          (adapter.lastCommitBody as Map)['skippedItems'] as List<dynamic>;
      expect(skipped, hasLength(1));
      expect((skipped.first as Map)['title'], 'Bastard');
    },
  );

  testWidgets(
    'Result metric cards toggle interactive item lists for imported, skipped, clarification, and total',
    (tester) async {
      final adapter = _CapturingAdapter()
        ..previewItemsOverride = [
          {
            'title': 'Bastard',
            'type': 'manga',
            'status': 2,
            'previewId': 'dup-1',
            'sourceProvider': 'anilist',
            'sourceSiteName': 'AniList',
            'sourceListName': 'Completed',
            'isExistingInLibrary': true,
            'duplicateStatus': 'ExactMatch',
            'matchedLibraryItemId': 'lib-1',
            'matchedLibraryTitle': 'Сволочь',
            'duplicateConfidence': 100,
          },
          {
            'title': 'New Work',
            'type': 'manga',
            'status': 1,
            'author': 'Author A',
            'previewId': 'new-1',
            'sourceProvider': 'anilist',
            'sourceSiteName': 'AniList',
            'sourceListName': 'Reading',
            'isExistingInLibrary': false,
          },
        ]
        ..commitResponseOverride = {
          'totalFound': 2,
          'importedCount': 1,
          'skippedDuplicates': 1,
          'clarificationCount': 0,
          'targetListId': null,
          'targetListName': null,
          'skippedTitles': ['Bastard'],
          'items': [
            {
              'mediaItemId': 'new-id-1',
              'title': 'New Work',
              'type': 'manga',
              'resultKind': 'Imported',
              'author': 'Author A',
              'sourceListName': 'Reading',
              'status': 1,
            },
            {
              'mediaItemId': 'lib-1',
              'title': 'Bastard',
              'type': 'manga',
              'resultKind': 'SkippedDuplicate',
              'sourceListName': 'Completed',
              'status': 2,
              'matchedLibraryItemId': 'lib-1',
              'matchedLibraryTitle': 'Сволочь',
              'matchPercentage': 100,
            },
          ],
        };

      await _pumpSubject(tester, adapter: adapter);
      await tester.enterText(
        find
            .descendant(
              of: find.byType(TsundokuTextField),
              matching: find.byType(TextField),
            )
            .first,
        'testuser',
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Начать импорт'));
      await tester.tap(find.text('Начать импорт'));
      await tester.pumpAndSettle();

      // Default preset is "Только прочитанное", so "New Work" (Reading) is unselected until "Выбрать всё" is tapped.
      expect(find.text('Импортировать (0)'), findsOneWidget);
      await tester.tap(find.text('Выбрать всё'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Импортировать (1)'));
      await tester.pumpAndSettle();

      expect(find.text('Импорт завершён'), findsOneWidget);

      // Click "Пропущено дубликатов" card -> reveals Bastard -> Сволочь (100%)
      await tester.tap(find.text('Пропущено дубликатов'));
      await tester.pumpAndSettle();
      expect(find.text('Bastard'), findsOneWidget);
      expect(find.textContaining('Сволочь'), findsOneWidget);
      expect(find.textContaining('100%'), findsOneWidget);

      // Click "Успешно импортировано" card -> reveals New Work
      await tester.tap(find.text('Успешно импортировано'));
      await tester.pumpAndSettle();
      expect(find.text('New Work'), findsOneWidget);
      expect(find.text('Author A'), findsOneWidget);

      // Click "Всего найдено" card -> shows both
      await tester.tap(find.text('Всего найдено'));
      await tester.pumpAndSettle();
      expect(find.text('New Work'), findsOneWidget);
      expect(find.text('Bastard'), findsOneWidget);
    },
  );

  testWidgets('Anixart results show the complete summaries and video status', (
    tester,
  ) async {
    final anime = {
      'title': 'Log Horizon 2',
      'type': 'anime',
      'status': 2,
      'sourceListName': 'Просмотрено',
    };
    final adapter = _CapturingAdapter()
      ..previewItemsOverride = [
        {
          ...anime,
          'previewId': 'anixart-2',
          'sourceProvider': 'anixart',
          'sourceSiteName': 'Anixart',
        },
      ]
      ..commitResponseOverride = {
        'totalFound': 2,
        'importedCount': 1,
        'skippedDuplicates': 0,
        'clarificationCount': 1,
        'targetListId': 'destination-1',
        'items': [
          {...anime, 'resultKind': 'Imported', 'mediaItemId': 'imported-1'},
          {
            'title': 'Another anime',
            'type': 'anime',
            'status': 2,
            'resultKind': 'NeedsClarification',
          },
        ],
      };

    final t = app_i18n.translationsFor(app_i18n.Locale.ru);
    final labels = t.importModal;
    final events = <String>[];
    await _pumpSubject(
      tester,
      adapter: adapter,
      showJobs: true,
      onNavigateToList: (id) => events.add('list:$id'),
      onNavigateToMedia: (id) => events.add('media:$id'),
      onClose: () => events.add('close'),
    );
    Future<void> activate(Finder control) async {
      await tester.ensureVisible(control);
      await tester.pumpAndSettle();
      await tester.tap(control);
      await tester.pumpAndSettle();
    }

    expect(find.byType(BackgroundJobsModal), findsNothing);
    await activate(find.text('Anixart'));
    await activate(find.text(labels.anixartFavoritesCheckbox));
    final dropZone = tester.widget<PlatformDropZone>(
      find.byType(PlatformDropZone),
    );
    dropZone.onFilesDropped([
      (
        name: 'Anixart_Bookmarks.csv',
        bytes: Uint8List.fromList(utf8.encode('2,Log Horizon 2')),
        path: null,
      ),
    ]);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Начать импорт'));
    await tester.tap(find.text('Начать импорт'));
    await tester.pumpAndSettle();
    final preview = adapter.lastPreviewBody! as FormData;
    expect(Map.fromEntries(preview.fields)['createCustomLists'], 'false');
    await tester.tap(find.text('Импортировать (1)'));
    await tester.pumpAndSettle();

    expect((adapter.lastCommitBody as Map)['createCustomLists'], isFalse);
    final scope = ProviderScope.containerOf(
      tester.element(find.byType(ImportPanel)),
      listen: false,
    );
    final closeJobs = find.byTooltip(t.backgroundJobs.close);
    await activate(find.text(labels.openClarify).last);
    expect(scope.read(jobsClientProvider).modalTab, JobsModalTab.review);
    expect(find.text('Pending fixture'), findsWidgets);
    await activate(closeJobs);
    expect(scope.read(jobsClientProvider).isModalOpen, isFalse);
    await activate(find.text(labels.openJobs));
    expect(scope.read(jobsClientProvider).modalTab, JobsModalTab.jobs);
    expect(closeJobs.hitTestable(), findsOneWidget);
    await activate(closeJobs);
    await activate(find.text(labels.openList));
    expect(events, ['list:destination-1']);

    await tester.tap(find.text('Успешно импортировано'));
    await tester.pumpAndSettle();
    expect(find.text('Log Horizon 2'), findsOneWidget);
    expect(find.text('Просмотрено'), findsNWidgets(2));
    expect(find.text('Прочитано'), findsNothing);

    await activate(find.text(labels.openCard));
    expect(events, ['list:destination-1', 'close', 'media:imported-1']);

    tester.view.physicalSize = const Size(800, 900);
    await tester.pumpAndSettle();
    for (final label in [
      'Всего найдено',
      'Успешно импортировано',
      'Пропущено дубликатов',
      'Требуют уточнения',
    ]) {
      expect(
        tester
            .renderObject<RenderParagraph>(find.text(label))
            .didExceedMaxLines,
        isFalse,
        reason: label,
      );
    }
    await activate(find.text(labels.importAnother));
    expect(find.text(labels.success), findsNothing);
    expect(find.byType(PlatformDropZone), findsOneWidget);
    expect(find.text('Anixart_Bookmarks.csv'), findsNothing);
    expect(find.text(labels.start), findsOneWidget);
    expect(
      adapter.requests.where((r) => r.path.contains('/import/commit')),
      hasLength(1),
    );
  });

  testWidgets(
    'ImportPreviewModal presets, group mapping, Удалено warning, and empty reset work',
    (tester) async {
      final adapter = _CapturingAdapter()
        ..previewItemsOverride = [
          {
            'title': 'Deleted Manga',
            'originalTitle': 'Deleted Orig',
            'type': 'manga',
            'status': 4,
            'previewId': 'del-1',
            'sourceProvider': 'mangalib',
            'sourceSiteName': 'MangaLib',
            'sourceListName': 'Удалено',
            'isExistingInLibrary': false,
          },
          {
            'title': 'Read Manga',
            'originalTitle': 'Read Orig',
            'type': 'manga',
            'status': 2,
            'currentProgress': 20,
            'totalCount': 20,
            'previewId': 'read-1',
            'sourceProvider': 'mangalib',
            'sourceSiteName': 'MangaLib',
            'sourceListName': 'Прочитано',
            'isExistingInLibrary': false,
          },
        ];

      await _pumpSubject(tester, adapter: adapter);
      await tester.enterText(
        find
            .descendant(
              of: find.byType(TsundokuTextField),
              matching: find.byType(TextField),
            )
            .first,
        'testuser',
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Начать импорт'));
      await tester.tap(find.text('Начать импорт'));
      await tester.pumpAndSettle();

      expect(
        find.text('⚠ Удалённые будут добавлены как «Брошено»'),
        findsOneWidget,
      );
      expect(find.text('Импортировать (1)'), findsOneWidget);

      // Preset "Ничего" unchecks all; "Выбрать всё" selects both
      await tester.tap(find.text('Ничего'));
      await tester.pumpAndSettle();
      expect(find.text('Импортировать (0)'), findsOneWidget);
      expect(find.text('Ничего не выбрано'), findsOneWidget);

      await tester.tap(find.text('Выбрать всё'));
      await tester.pumpAndSettle();
      expect(find.text('Импортировать (2)'), findsOneWidget);

      // Empty search -> shows reset button, tapping resets filters
      await tester.enterText(
        find.descendant(
          of: find.byType(ImportPreviewModal),
          matching: find.byType(TextField),
        ),
        'nonexistent-query',
      );
      await tester.pumpAndSettle();
      expect(find.text('Ничего не найдено.'), findsOneWidget);
      await tester.tap(find.text('Сбросить фильтры'));
      await tester.pumpAndSettle();
      expect(find.text('Deleted Manga'), findsOneWidget);

      // Change target status mapping for "Удалено" from "Брошено" to "В планах" (0)
      await tester.tap(find.text('Брошено').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('В планах').last);
      await tester.pumpAndSettle();
      expect(
        find.text('⚠ Удалённые будут добавлены как «В планах»'),
        findsOneWidget,
      );

      await tester.tap(find.text('Импортировать (2)'));
      await tester.pumpAndSettle();
      final committed =
          (adapter.lastCommitBody as Map)['items'] as List<dynamic>;
      final deletedItem = committed.firstWhere(
        (e) => e['title'] == 'Deleted Manga',
      );
      expect(deletedItem['status'], 0);
    },
  );

  testWidgets('preview sort, cancel, failed commit and explicit retry', (
    tester,
  ) async {
    final t = app_i18n.translationsFor(app_i18n.Locale.ru).importModal;
    final p = t.preview;
    final adapter = _CapturingAdapter()..rejectCommit = true;
    var completed = 0;
    await _pumpSubject(
      tester,
      adapter: adapter,
      onImportCompleted: () => completed++,
    );
    await tester.enterText(
      find
          .descendant(
            of: find.byType(TsundokuTextField),
            matching: find.byType(TextField),
          )
          .first,
      'fixture',
    );
    Future<void> tap(String label) async {
      final target = find.text(label);
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap(t.start);
    await tap(p.sortDefault);
    await tap(p.sortTitle);
    expect(
      tester.getTopLeft(find.text('Already Added Title')).dy,
      lessThan(tester.getTopLeft(find.text('Berserk')).dy),
    );
    await tap(p.cancel);
    expect(adapter.lastCommitRequest, isNull);
    expect(completed, 0);
    await tap(t.start);
    await tap('Steins;Gate');
    final commit = p.importCountButton(count: 1);
    await tap(commit);
    expect(completed, 0);
    expect(
      find.textContaining('Сервер не успел завершить операцию'),
      findsOneWidget,
    );
    expect(find.textContaining('DioException'), findsNothing);
    final rejected = adapter.lastCommitBody as Map;
    expect((rejected['items'] as List).single['title'], 'Berserk');
    adapter.rejectCommit = false;
    await tap(commit);
    expect(completed, 1);
    expect((adapter.lastCommitBody as Map)['items'], rejected['items']);
    expect(find.text('Импорт завершён'), findsOneWidget);
  });

  testWidgets('preview selection cannot drift during an in-flight commit', (
    tester,
  ) async {
    final t = app_i18n.translationsFor(app_i18n.Locale.ru).importModal;
    final gate = Completer<void>();
    final adapter = _CapturingAdapter()..commitGate = gate;
    await _pumpSubject(tester, adapter: adapter);
    await tester.enterText(
      find
          .descendant(
            of: find.byType(TsundokuTextField),
            matching: find.byType(TextField),
          )
          .first,
      'fixture',
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(t.start));
    await tester.tap(find.text(t.start));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.preview.importCountButton(count: 2)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect((adapter.lastCommitBody as Map)['items'], hasLength(2));
    await tester.tapAt(tester.getCenter(find.text('Steins;Gate')));
    await tester.pump();
    expect(find.text(t.preview.importingCount(count: 2)), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('Импорт завершён'), findsOneWidget);
    expect(
      adapter.requests.where(
        (r) => r.path.contains('/api/media/import/commit'),
      ),
      hasLength(1),
    );
  });

  testWidgets('large preview commits only checked rows across search changes', (
    tester,
  ) async {
    final adapter = _CapturingAdapter()
      ..previewItemsOverride = [
        for (var index = 0; index < 600; index++)
          {
            'title': 'Fixture #$index',
            'type': 'manga',
            'status': index.isEven ? 1 : 2,
            'previewId': 'entry-$index',
            'sourceProvider': 'mangalib',
            'sourceSiteName': 'MangaLib',
            'sourceListName': index.isEven ? 'Читаю' : 'Прочитано',
            'isExistingInLibrary': false,
          },
      ];
    await _pumpSubject(tester, adapter: adapter);
    await tester.enterText(
      find
          .descendant(
            of: find.byType(TsundokuTextField),
            matching: find.byType(TextField),
          )
          .first,
      'testuser',
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Начать импорт'));
    await tester.tap(find.text('Начать импорт'));
    await tester.pumpAndSettle();
    expect(find.text('Fixture #599'), findsNothing);
    await tester.tap(find.text('Ничего'));
    await tester.pumpAndSettle();
    final disabled = find.widgetWithText(FilledButton, 'Импортировать (0)');
    expect(tester.widget<FilledButton>(disabled).onPressed, isNull);
    final search = find.descendant(
      of: find.byType(ImportPreviewModal),
      matching: find.byType(TextField),
    );
    for (final index in [599, 100]) {
      final title = 'Fixture #$index';
      await tester.enterText(search, title);
      await tester.pumpAndSettle();
      final result = find.descendant(
        of: find.byType(ListView),
        matching: find.text(title),
      );
      expect(result, findsOneWidget);
      await tester.tap(result);
      await tester.pumpAndSettle();
    }
    await tester.enterText(search, '');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Импортировать (2)'));
    await tester.pumpAndSettle();
    final committed = (adapter.lastCommitBody as Map)['items'] as List;
    expect(
      committed.map((item) => item['title']),
      unorderedEquals(['Fixture #599', 'Fixture #100']),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('ImportPreviewModal adapts cleanly to narrow (<760px) viewport', (
    tester,
  ) async {
    final adapter = _CapturingAdapter();

    tester.view.physicalSize = const Size(520, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_buildSubject(adapter: adapter));
    await tester.pumpAndSettle();

    await tester.enterText(
      find
          .descendant(
            of: find.byType(TsundokuTextField),
            matching: find.byType(TextField),
          )
          .first,
      'Mai-kun',
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Начать импорт'));
    await tester.tap(find.text('Начать импорт'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Предпросмотр импорта'), findsOneWidget);
    expect(find.text('Berserk'), findsOneWidget);
  });

  testWidgets(
    'Quick clarify actions apply to all visible ProbableDuplicate items and cover tap opens lightbox without toggling',
    (tester) async {
      final adapter = _CapturingAdapter()
        ..previewItemsOverride = [
          {
            'title': 'Monster',
            'type': 'manga',
            'status': 2,
            'coverUrl': '/media-assets/m1/cover.jpg',
            'previewId': 'dup-1',
            'sourceProvider': 'anilist',
            'sourceSiteName': 'AniList',
            'sourceListName': 'Прочитано',
            'isExistingInLibrary': false,
            'duplicateStatus': 'ProbableDuplicate',
            'matchedLibraryItemId': 'id-1',
            'matchedLibraryTitle': 'Монстр',
            'duplicateConfidence': 70,
          },
          {
            'title': 'Pluto',
            'type': 'manga',
            'status': 2,
            'previewId': 'dup-2',
            'sourceProvider': 'anilist',
            'sourceSiteName': 'AniList',
            'sourceListName': 'Прочитано',
            'isExistingInLibrary': false,
            'duplicateStatus': 'ProbableDuplicate',
            'matchedLibraryItemId': 'id-2',
            'matchedLibraryTitle': 'Плутон',
            'duplicateConfidence': 65,
          },
        ];

      await _pumpSubject(tester, adapter: adapter);
      await tester.enterText(
        find
            .descendant(
              of: find.byType(TsundokuTextField),
              matching: find.byType(TextField),
            )
            .first,
        'testuser',
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Начать импорт'));
      await tester.tap(find.text('Начать импорт'));
      await tester.pumpAndSettle();

      // Switch filter to "Требует уточнения" -> "Быстрые действия" appears
      expect(find.text('Быстрые действия'), findsNothing);
      await tester.tap(find.text('Все'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Требует уточнения'));
      await tester.pumpAndSettle();
      expect(find.text('Быстрые действия'), findsOneWidget);

      // Tapping cover image opens lightbox and keeps 2 selected
      final lightbox = find.byWidgetPredicate(
        (w) => w is TsundokuImage && w.fullSize,
      );
      expect(lightbox, findsNothing);
      await tester.tap(find.byType(Image).first);
      await tester.pumpAndSettle();
      expect(lightbox, findsOneWidget);
      expect(find.text('Импортировать (2)'), findsOneWidget);

      // Close lightbox via backdrop tap
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(lightbox, findsNothing);

      // Apply bulk "Пропустить" to all visible clarification items
      await tester.tap(find.text('Быстрые действия'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Пропустить').first);
      await tester.pumpAndSettle();
      expect(find.text('Импортировать (0)'), findsOneWidget);
    },
  );

  testWidgets('Anixart accepts .csv and localizes the open preview', (
    tester,
  ) async {
    final adapter = _CapturingAdapter();

    await _pumpSubject(tester, adapter: adapter);
    await tester.tap(find.text('Anixart'));
    await tester.pumpAndSettle();

    expect(find.text('Поддерживаемые форматы: .csv'), findsOneWidget);

    final dropZone = tester.widget<PlatformDropZone>(
      find.byType(PlatformDropZone),
    );
    dropZone.onFilesDropped([
      (
        name: 'Anixart_Bookmarks_04.12.2026.csv',
        bytes: Uint8List.fromList(utf8.encode('1,Title')),
        path: null,
      ),
    ]);
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Начать импорт'));
    await tester.tap(find.text('Начать импорт'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Неподдерживаемый формат'), findsNothing);
    expect(
      adapter.lastPreviewRequest?.path,
      contains('/api/media/import/preview'),
    );
    expect(find.byType(ImportPreviewModal), findsOneWidget);
    final form = adapter.lastPreviewBody! as FormData;
    final fields = Map<String, String>.fromEntries(form.fields);
    expect(fields['customFolderStatus'], 'planned');
    expect(fields['createCustomLists'], 'true');

    expect(find.text('Предпросмотр импорта'), findsOneWidget);
    expect(find.textContaining('Гл. 374 из 374'), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(ImportPreviewModal)),
    );
    await container
        .read(app_i18n.i18nProvider.notifier)
        .setLocale(app_i18n.Locale.en);
    await tester.pumpAndSettle();

    expect(find.text('Import Preview'), findsOneWidget);
    expect(find.textContaining('Ch. 374 of 374'), findsOneWidget);

    await container
        .read(app_i18n.i18nProvider.notifier)
        .setLocale(app_i18n.Locale.ru);
  });

  testWidgets(
    'Steam preview displays accurate hours without double division and game-specific status labels',
    (tester) async {
      final adapter = _CapturingAdapter()
        ..previewItemsOverride = [
          {
            'title': 'It Takes Two Friend\'s Pass',
            'type': 'game',
            'status': 2,
            'currentProgress': 14,
            'playtimeMinutes': 818,
            'previewId': 'steam-1',
            'sourceProvider': 'steam',
            'sourceSiteName': 'Steam',
            'sourceListName': 'Пройдено',
            'isExistingInLibrary': false,
          },
          {
            'title': 'Dead by Daylight',
            'type': 'game',
            'status': 1,
            'currentProgress': 1440,
            'playtimeMinutes': 86400,
            'previewId': 'steam-2',
            'sourceProvider': 'steam',
            'sourceSiteName': 'Steam',
            'sourceListName': 'Играл',
            'isExistingInLibrary': false,
          },
          {
            'title': 'Short Demo',
            'type': 'game',
            'status': 0,
            'currentProgress': 0,
            'playtimeMinutes': 6,
            'previewId': 'steam-3',
            'sourceProvider': 'steam',
            'sourceSiteName': 'Steam',
            'sourceListName': 'Не запускались (0 ч.)',
            'isExistingInLibrary': false,
          },
        ];

      await _pumpSubject(tester, adapter: adapter);
      await tester.tap(find.text('Steam'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find
            .descendant(
              of: find.byType(TsundokuTextField),
              matching: find.byType(TextField),
            )
            .first,
        '76561198000000001',
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Начать импорт'));
      await tester.tap(find.text('Начать импорт'));
      await tester.pumpAndSettle();

      expect(find.byType(ImportPreviewModal), findsOneWidget);

      // Game-specific preset button & hint (never book-centric "Только прочитанное").
      expect(find.text('Только пройденное'), findsOneWidget);
      expect(
        find.text(
          'По умолчанию отмечено «Пройдено». Остальное добавьте вручную.',
        ),
        findsOneWidget,
      );
      expect(find.text('Только прочитанное'), findsNothing);
      expect(find.text('Читаю / Смотрю'), findsNothing);
      expect(find.text('Отложено / Жду'), findsNothing);

      // Game-specific group & row status labels: "Пройдено", "Играю", "В планах".
      expect(find.text('Пройдено'), findsWidgets);
      expect(find.text('Играю'), findsWidgets);
      expect(find.text('В планах'), findsWidgets);

      // Playtime formatted once from minutes -> hours (no double / 60).
      expect(find.text('14 ч.'), findsOneWidget);
      expect(find.text('1440 ч.'), findsOneWidget);
      expect(find.text('0.1 ч.'), findsOneWidget);
    },
  );

  testWidgets(
    'Mixed AniList preview shows per-row status labels according to each item mediaType',
    (tester) async {
      final adapter = _CapturingAdapter();

      await _pumpSubject(tester, adapter: adapter);
      await tester.enterText(
        find
            .descendant(
              of: find.byType(TsundokuTextField),
              matching: find.byType(TextField),
            )
            .first,
        'Mai-kun',
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Начать импорт'));
      await tester.tap(find.text('Начать импорт'));
      await tester.pumpAndSettle();

      expect(find.byType(ImportPreviewModal), findsOneWidget);
      // Mixed source shows "Только завершённое" preset, while rows show "Прочитано" (manga) and "Просмотрено" (tvshow).
      expect(find.text('Только завершённое'), findsOneWidget);
      expect(find.text('Прочитано'), findsWidgets);
      expect(find.text('Просмотрено'), findsWidgets);
    },
  );
}
