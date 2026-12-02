import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/features/import-media/import_panel.dart';
import 'package:tsundoku_flutter/features/import-media/import_preview_modal.dart';
import 'package:tsundoku_flutter/features/import-media/mangalib_auth.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';

class _CapturingAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];
  final List<Object?> bodies = [];
  bool mangalibConnected = false;
  int? mangalibUserId;
  String? mangalibMaskedKey;
  DioException Function(RequestOptions)? importError;
  List<Map<String, dynamic>>? previewItemsOverride;

  RequestOptions? get lastPreviewRequest =>
      requests.where((r) => r.path.contains('/api/media/import/preview')).lastOrNull;

  Object? get lastPreviewBody {
    final idx =
        requests.lastIndexWhere((r) => r.path.contains('/api/media/import/preview'));
    return idx != -1 ? bodies[idx] : null;
  }

  RequestOptions? get lastCommitRequest =>
      requests.where((r) => r.path.contains('/api/media/import/commit')).lastOrNull;

  Object? get lastCommitBody {
    final idx =
        requests.lastIndexWhere((r) => r.path.contains('/api/media/import/commit'));
    return idx != -1 ? bodies[idx] : null;
  }

  @override
  Future<ResponseBody> fetch(
      RequestOptions options,
      Stream<Uint8List>? requestStream,
      Future<void>? cancelFuture) async {
    requests.add(options);
    bodies.add(options.data);

    final path = options.uri.path;
    if (path.contains('/api/lists')) {
      return ResponseBody.fromString(
        jsonEncode([
          {'id': 'l1', 'name': 'Избранное', 'itemCount': 5},
          {'id': 'l2', 'name': 'Очередь', 'itemCount': 10},
        ]),
        200,
        headers: {Headers.contentTypeHeader: ['application/json']},
      );
    }
    if (path.contains('/api/settings/sources/mangalib/key')) {
      return ResponseBody.fromString(
        jsonEncode({
          'success': true,
          'hasKey': mangalibConnected,
          'maskedKey': mangalibMaskedKey,
          'userId': mangalibUserId,
        }),
        200,
        headers: {Headers.contentTypeHeader: ['application/json']},
      );
    }
    if (path.contains('/api/sources') || path.contains('/api/settings/sources')) {
      return ResponseBody.fromString(
        jsonEncode([
          {'id': 'steam', 'name': 'Steam', 'hasKey': true},
          {'id': 'mangalib', 'name': 'MangaLib', 'hasKey': mangalibConnected},
        ]),
        200,
        headers: {Headers.contentTypeHeader: ['application/json']},
      );
    }
    if (path.contains('/api/media/import/preview')) {
      if (importError != null) {
        throw importError!(options);
      }
      final provider = (options.data is Map)
          ? (options.data['provider']?.toString() ?? 'anilist')
          : 'anilist';
      final items = previewItemsOverride ??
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
              'sourceSiteName':
                  provider == 'mangalib' ? 'MangaLib' : 'AniList',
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
              'sourceSiteName':
                  provider == 'mangalib' ? 'AnimeLib' : 'AniList',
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
              'sourceSiteName':
                  provider == 'mangalib' ? 'RanobeLib' : 'AniList',
              'sourceListName': 'Читаю',
              'isExistingInLibrary': true,
            },
          ];
      final existingCount =
          items.where((i) => i['isExistingInLibrary'] == true).length;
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
          'items': items,
          'totalCount': items.length,
          'newCount': items.length - existingCount,
          'existingCount': existingCount,
          'countsByList': countsByList,
          'countsBySite': countsBySite,
        }),
        200,
        headers: {Headers.contentTypeHeader: ['application/json']},
      );
    }
    if (path.contains('/api/media/import/commit')) {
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
        headers: {Headers.contentTypeHeader: ['application/json']},
      );
    }

    return ResponseBody.fromString(
      jsonEncode(<String, dynamic>{}),
      200,
      headers: {Headers.contentTypeHeader: ['application/json']},
    );
  }

  @override
  void close({bool force = false}) {}
}

Widget _buildSubject({
  VoidCallback? onImportCompleted,
  ValueChanged<String>? onNavigateToList,
  VoidCallback? onClose,
  bool showCloseButton = false,
  _CapturingAdapter? adapter,
}) {
  final dio = Dio()..httpClientAdapter = adapter ?? _CapturingAdapter();
  return ProviderScope(
    overrides: [
      apiClientProvider.overrideWithValue(TsundokuApi(dio)),
    ],
    child: MaterialApp(
      theme: buildTsundokuTheme(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: ImportPanel(
              onImportCompleted: onImportCompleted,
              onNavigateToList: onNavigateToList,
              onClose: onClose,
              showCloseButton: showCloseButton,
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _pumpSubject(
  WidgetTester tester, {
  VoidCallback? onImportCompleted,
  ValueChanged<String>? onNavigateToList,
  VoidCallback? onClose,
  bool showCloseButton = false,
  _CapturingAdapter? adapter,
}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_buildSubject(
    onImportCompleted: onImportCompleted,
    onNavigateToList: onNavigateToList,
    onClose: onClose,
    showCloseButton: showCloseButton,
    adapter: adapter,
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('renders all 9 providers in selector', (tester) async {
    await _pumpSubject(tester);

    expect(find.text('AniList'), findsOneWidget);
    expect(find.text('MangaLib'), findsOneWidget);
    expect(find.text('MyAnimeList'), findsOneWidget);
    expect(find.text('Shikimori'), findsOneWidget);
    expect(find.text('Letterboxd'), findsOneWidget);
    expect(find.text('Goodreads'), findsOneWidget);
    expect(find.text('Steam'), findsOneWidget);
    expect(find.text('Anixart'), findsOneWidget);
    expect(find.text('Свой файл'), findsOneWidget);
  });

  testWidgets('switches to Steam provider and shows Steam inputs',
      (tester) async {
    await _pumpSubject(tester);

    await tester.tap(find.text('Steam'));
    await tester.pumpAndSettle();

    expect(find.text('Steam профиль'), findsOneWidget);
    expect(find.text('Steam ID или ссылка на профиль'), findsOneWidget);
    expect(find.text('Steam Web API Key (опционально)'), findsOneWidget);
    expect(find.text('Пропускать игры с временем < 2 часов'), findsOneWidget);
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

    expect(find.text('Введите никнейм пользователя AniList.'), findsOneWidget);

    // Enter username
    await tester.enterText(
        find.descendant(
          of: find.byType(TsundokuTextField),
          matching: find.byType(TextField),
        ).first,
        'Mai-kun');
    await tester.pumpAndSettle();

    // Start preview
    await tester.ensureVisible(find.text('Начать импорт'));
    await tester.tap(find.text('Начать импорт'));
    await tester.pumpAndSettle();

    expect(adapter.lastPreviewRequest?.path,
        contains('/api/media/import/preview'));
    expect(
        adapter.lastPreviewRequest?.receiveTimeout, const Duration(minutes: 5));
    expect((adapter.lastPreviewBody as Map)['provider'], 'anilist');
    expect((adapter.lastPreviewBody as Map)['username'], 'Mai-kun');
    expect(importCompleted, isFalse);

    // ImportPreviewModal is open with summary & 2 new items checked (3rd is existing).
    expect(find.byType(ImportPreviewModal), findsOneWidget);
    expect(find.text('Предпросмотр импорта'), findsOneWidget);
    expect(find.text('Найдено: 3'), findsOneWidget);
    expect(find.text('Выбрано к импорту: 2'), findsOneWidget);
    expect(find.text('Уже в медиатеке: 1'), findsOneWidget);
    expect(find.text('Berserk'), findsOneWidget);
    expect(find.text('Steins;Gate'), findsOneWidget);
    expect(find.text('Уже в медиатеке'), findsOneWidget);

    // Uncheck Steins;Gate so only Berserk (1 item) gets committed
    await tester.tap(find.text('Steins;Gate'));
    await tester.pumpAndSettle();
    expect(find.text('Импортировать выбранные (1)'), findsOneWidget);

    await tester.tap(find.text('Импортировать выбранные (1)'));
    await tester.pumpAndSettle();

    expect(adapter.lastCommitRequest?.path,
        contains('/api/media/import/commit'));
    final committedItems =
        (adapter.lastCommitBody as Map)['items'] as List<dynamic>;
    expect(committedItems.length, 1);
    expect((committedItems.first as Map)['title'], 'Berserk');
    expect(importCompleted, isTrue);

    expect(find.text('Импорт завершён'), findsOneWidget);
    expect(find.text('1'), findsWidgets);
  });

  testWidgets('Steam profile sends correct preview payload', (tester) async {
    final adapter = _CapturingAdapter();

    await _pumpSubject(tester, adapter: adapter);

    await tester.tap(find.text('Steam'));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.descendant(
          of: find.byType(TsundokuTextField),
          matching: find.byType(TextField),
        ).first,
        '76561198000000001');
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Начать импорт'));
    await tester.tap(find.text('Начать импорт'));
    await tester.pumpAndSettle();

    expect(
        adapter.lastPreviewRequest?.path, contains('/api/media/import/preview'));
    expect(adapter.lastPreviewBody, {
      'provider': 'steam',
      'steamId': '76561198000000001',
      'minPlaytimeMinutes': 120,
    });
    expect(find.text('Предпросмотр импорта'), findsOneWidget);
  });

  testWidgets('toggles addToList and shows new list text field',
      (tester) async {
    await _pumpSubject(tester);

    expect(find.text('Название нового списка'), findsNothing);

    await tester.tap(find.text('Добавить импортированные тайтлы в список'));
    await tester.pumpAndSettle();

    expect(find.text('Название нового списка'), findsOneWidget);
  });

  testWidgets('switches across all providers and modes without errors',
      (tester) async {
    await _pumpSubject(tester);

    await tester.tap(find.text('Загрузить JSON-файл'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('По никнейму профиля'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('MangaLib'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Файл .json / .csv'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Мгновенный сборщик закладок'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Steam'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Файл'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    for (final label in [
      'MyAnimeList',
      'Shikimori',
      'Letterboxd',
      'Goodreads',
      'Anixart',
      'Свой файл',
    ]) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets(
      'MangaLib connected state always shows profile ID input prefilled with userId and previews SocialLib',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      userIdKey: '0',
    });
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
    expect(find.text('Обновить сессию'), findsOneWidget);
    expect(find.text('Ввести другой ID / ссылку'), findsNothing);

    // Profile input MUST always be visible immediately without clicking any reveal button
    expect(find.byType(TsundokuTextField), findsOneWidget);
    expect(find.text('ID пользователя или ссылка на профиль MangaLib'),
        findsOneWidget);
    final fieldWidget = tester.widget<TextField>(find.descendant(
      of: find.byType(TsundokuTextField),
      matching: find.byType(TextField),
    ));
    expect(fieldWidget.controller?.text, '987654');

    // Logical block order: mode -> session/ID input -> sites -> lists
    final modeY = tester.getTopLeft(find.text('Мгновенный сборщик закладок')).dy;
    final sessionY = tester.getTopLeft(find.text('Сессия SocialLib активна')).dy;
    final inputY = tester
        .getTopLeft(find.text('ID пользователя или ссылка на профиль MangaLib'))
        .dy;
    final sitesY = tester.getTopLeft(find.text('Сайты экосистемы SocialLib')).dy;
    final listsY = tester.getTopLeft(find.text('Какие списки импортировать')).dy;
    expect(modeY, lessThan(sessionY));
    expect(sessionY, lessThan(inputY));
    expect(inputY, lessThan(sitesY));
    expect(sitesY, lessThan(listsY));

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

    // Filter chips by list and site appear inside preview modal
    expect(find.text('Прочитано (2)'), findsOneWidget);
    expect(find.text('Читаю (1)'), findsOneWidget);
    expect(find.text('MangaLib (1)'), findsOneWidget);
    expect(find.text('AnimeLib (1)'), findsOneWidget);

    // Filter by AnimeLib site shows only Steins;Gate
    await tester.tap(find.text('AnimeLib (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Steins;Gate'), findsOneWidget);
    expect(find.text('Berserk'), findsNothing);

    // Search filters within preview modal
    await tester.tap(find.text('Все сайты'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.descendant(
          of: find.byType(ImportPreviewModal),
          matching: find.byType(TextField),
        ),
        'Berserk');
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(ListView),
        matching: find.text('Berserk'),
      ),
      findsOneWidget,
    );
    expect(find.text('Steins;Gate'), findsNothing);
  });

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
            message:
                'The request connection took longer than 0:00:15.000000. It was aborted. To get rid of this exception, try raising RequestOptions.receiveTimeout.',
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

    expect(find.textContaining('Сервер не успел завершить операцию'),
        findsOneWidget);
    expect(find.textContaining('DioException'), findsNothing);
    expect(find.textContaining('RequestOptions.receiveTimeout'), findsNothing);
  });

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
  });
}
