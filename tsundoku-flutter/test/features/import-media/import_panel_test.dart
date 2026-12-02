import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/features/import-media/import_panel.dart';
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

  RequestOptions? get lastImportRequest =>
      requests.where((r) => r.path.contains('/api/media/import')).lastOrNull;

  Object? get lastImportBody {
    final idx = requests.lastIndexWhere((r) => r.path.contains('/api/media/import'));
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
    if (path.contains('/api/media/import')) {
      if (importError != null) {
        throw importError!(options);
      }
      return ResponseBody.fromString(
        jsonEncode({
          'totalFound': 15,
          'importedCount': 12,
          'skippedDuplicates': 3,
          'targetListId': 'l1',
          'targetListName': 'Избранное',
          'skippedTitles': ['Duplicate Title 1', 'Duplicate Title 2'],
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

  testWidgets('validates empty username for AniList and performs import',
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

    // Click import again
    await tester.ensureVisible(find.text('Начать импорт'));
    await tester.ensureVisible(find.text('Начать импорт'));
    await tester.tap(find.text('Начать импорт'));
    await tester.pumpAndSettle();

    expect(adapter.lastImportRequest?.path,
        contains('/api/media/import/anilist-profile'));
    expect(adapter.lastImportBody, {
      'username': 'Mai-kun',
      'createList': false,
      'targetListId': null,
      'newListName': null,
      'skipDuplicates': true,
    });
    expect(importCompleted, isTrue);

    // Check results view
    expect(find.text('Импорт завершён'), findsOneWidget);
    expect(find.text('12'), findsOneWidget); // importedCount
    expect(find.text('3'), findsOneWidget); // skippedDuplicates
  });

  testWidgets('Steam profile import sends correct payload', (tester) async {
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
        adapter.lastImportRequest?.path, contains('/api/media/import/steam'));
    expect(adapter.lastImportBody, {
      'steamId': '76561198000000001',
      'profileUrl': null,
      'steamApiKey': null,
      'skipDuplicates': true,
      'targetListId': null,
      'newListName': null,
      'minPlaytimeMinutes': 120,
      'syncAchievements': true,
    });
  });

  testWidgets('toggles addToList and shows new list text field',
      (tester) async {
    await _pumpSubject(tester);

    expect(find.text('Название нового списка'), findsNothing);

    // Tap checkbox
    await tester.tap(find.text('Добавить импортированные тайтлы в список'));
    await tester.pumpAndSettle();

    expect(find.text('Название нового списка'), findsOneWidget);
  });

  testWidgets('switches across all providers and modes without errors',
      (tester) async {
    await _pumpSubject(tester);

    // AniList: switch profile -> file -> profile
    await tester.tap(find.text('Загрузить JSON-файл'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('По никнейму профиля'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // MangaLib: collector -> file -> collector
    await tester.tap(find.text('MangaLib'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Файл .json / .csv'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Мгновенный сборщик закладок'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Steam: profile -> file
    await tester.tap(find.text('Steam'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Файл'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Remaining file providers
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
      'MangaLib connected state shows clean status without "0" input and no sparkles',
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
    expect(find.text('0'), findsNothing);
    expect(find.byIcon(LucideIcons.sparkles), findsNothing);
    expect(find.byType(TsundokuTextField), findsNothing);
    expect(
      find.textContaining('Быстрый импорт закладок всей экосистемы SocialLib'),
      findsNothing,
    );
    expect(find.text('Обновить сессию'), findsOneWidget);
    expect(find.text('Ввести другой ID / ссылку'), findsOneWidget);

    // Clicking "Ввести другой ID / ссылку" reveals empty input with clear placeholder.
    await tester.tap(find.text('Ввести другой ID / ссылку'));
    await tester.pumpAndSettle();
    expect(find.byType(TsundokuTextField), findsOneWidget);
    expect(find.text('ID пользователя или ссылка на профиль MangaLib'),
        findsOneWidget);
    expect(
      find.text('Напр. 123456 или https://mangalib.me/ru/users/123456'),
      findsOneWidget,
    );

    // Import works using the connected session and real ID.
    await tester.ensureVisible(find.text('Начать импорт'));
    await tester.tap(find.text('Начать импорт'));
    await tester.pumpAndSettle();
    expect(
      adapter.lastImportRequest?.path,
      contains('/api/media/import/mangalib-profile'),
    );
    expect((adapter.lastImportBody as Map)['profileUrlOrId'], '987654');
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

    // Masked key shown when token is non-JWT (no ID: 0!)
    expect(find.text('Сессия SocialLib активна'), findsOneWidget);
    expect(find.text('· eyJ0••••••••abcd'), findsOneWidget);
    expect(find.textContaining('ID: 0'), findsNothing);

    await tester.ensureVisible(find.text('Начать импорт'));
    await tester.tap(find.text('Начать импорт'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Сервер не успел завершить операцию'),
        findsOneWidget);
    expect(find.textContaining('DioException'), findsNothing);
    expect(find.textContaining('RequestOptions.receiveTimeout'), findsNothing);
  });

  testWidgets(
      'MangaLib active session with masked token and null userId sends import without blocking and puts mode/session above sites',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final adapter = _CapturingAdapter()
      ..mangalibConnected = true
      ..mangalibUserId = null
      ..mangalibMaskedKey = 'eyJ0••••••••hbGc';
    var importCompleted = false;

    await _pumpSubject(
      tester,
      onImportCompleted: () => importCompleted = true,
      adapter: adapter,
    );

    await tester.tap(find.text('MangaLib'));
    await tester.pumpAndSettle();

    // Input is hidden while session is active and no error has occurred yet.
    expect(find.text('Сессия SocialLib активна'), findsOneWidget);
    expect(find.text('· eyJ0••••••••hbGc'), findsOneWidget);
    expect(find.byType(TsundokuTextField), findsNothing);

    // Logical block order: mode switcher & session card sit above sites & lists.
    final modeY = tester.getTopLeft(find.text('Мгновенный сборщик закладок')).dy;
    final sessionY = tester.getTopLeft(find.text('Сессия SocialLib активна')).dy;
    final sitesY = tester.getTopLeft(find.text('Сайты экосистемы SocialLib')).dy;
    final listsY = tester.getTopLeft(find.text('Какие списки импортировать')).dy;
    expect(modeY, lessThan(sessionY));
    expect(sessionY, lessThan(sitesY));
    expect(sitesY, lessThan(listsY));

    // Clicking "Начать импорт" must NOT fail with "Укажите ссылку..." and must POST to server.
    await tester.ensureVisible(find.text('Начать импорт'));
    await tester.tap(find.text('Начать импорт'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Укажите'), findsNothing);
    expect(
      adapter.lastImportRequest?.path,
      contains('/api/media/import/mangalib-profile'),
    );
    expect((adapter.lastImportBody as Map)['profileUrlOrId'], '');
    expect(importCompleted, isTrue);
    expect(find.text('Импорт завершён'), findsOneWidget);
  });

  testWidgets(
      'MangaLib reveals manual ID input automatically if server asks for userId',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final adapter = _CapturingAdapter()
      ..mangalibConnected = true
      ..mangalibUserId = null
      ..mangalibMaskedKey = 'eyJ0••••••••hbGc'
      ..importError = (opts) => DioException(
            requestOptions: opts,
            type: DioExceptionType.badResponse,
            response: Response<Map<String, dynamic>>(
              requestOptions: opts,
              statusCode: 400,
              data: <String, dynamic>{
                'detail':
                    'Укажите ссылку на профиль или числовой ID пользователя SocialLib.',
              },
            ),
          );

    await _pumpSubject(tester, adapter: adapter);

    await tester.tap(find.text('MangaLib'));
    await tester.pumpAndSettle();
    expect(find.byType(TsundokuTextField), findsNothing);

    await tester.ensureVisible(find.text('Начать импорт'));
    await tester.tap(find.text('Начать импорт'));
    await tester.pumpAndSettle();

    expect(
      find.text('Укажите ссылку на профиль или числовой ID пользователя SocialLib.'),
      findsOneWidget,
    );
    expect(find.byType(TsundokuTextField), findsOneWidget);
  });
}
