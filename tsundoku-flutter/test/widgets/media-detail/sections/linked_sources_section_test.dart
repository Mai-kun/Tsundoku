import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/server_session.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/linked_sources_section.dart';

class StubAdapter implements HttpClientAdapter {
  final FutureOr<ResponseBody> Function(RequestOptions options) handler;
  final List<RequestOptions> seen = <RequestOptions>[];
  StubAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    seen.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonBody(Object? json, [int status = 200]) =>
    ResponseBody.fromString(
      jsonEncode(json),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );

/// Тесты `LinkedSourcesSection.svelte`: загрузка, добавление (ссылка →
/// источник по сайту), сделать основным/удалить, чипы полей.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<ProviderContainer> pumpSources(
    WidgetTester tester, {
    double width = 1440,
    double scale = 1,
    VoidCallback? onChanged,
    VoidCallback? onOpenRelink,
    required Map<String, FutureOr<ResponseBody> Function(RequestOptions)>
    handlers,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    final adapter = StubAdapter((options) {
      for (final entry in handlers.entries) {
        if (options.path.contains(entry.key)) return entry.value(options);
      }
      return jsonBody([]);
    });
    dio.httpClientAdapter = adapter;
    final container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Material(
            child: SingleChildScrollView(
              child: LinkedSourcesSection(
                onChanged: onChanged,
                onOpenRelink: onOpenRelink,
                media: MediaDetail.fromJson({
                  'id': 'm1',
                  'type': 'manga',
                  'title': 'Frieren',
                  'status': 1,
                  'createdAt': '2024-01-01T00:00:00Z',
                }),
                mediaType: 'manga',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets(
    'edit and unlink notify the parent only after a successful mutation',
    (tester) async {
      var edits = 0;
      var changed = 0;
      final removed = <String>[];
      await pumpSources(
        tester,
        onChanged: () => changed++,
        onOpenRelink: () => edits++,
        handlers: {
          '/linked-sources': (request) {
            if (request.method == 'DELETE') {
              removed.add(request.uri.path);
              if (removed.length == 1) {
                return jsonBody({'detail': 'Unavailable'}, 503);
              }
              return jsonBody([]);
            }
            return jsonBody([
              {'source': 'anilist', 'externalId': '12'},
            ]);
          },
        },
      );
      await tester.tap(find.byIcon(LucideIcons.pencil));
      await tester.pumpAndSettle();
      expect(edits, 1);
      expect(changed, 0);
      final remove = find.byIcon(LucideIcons.trash2);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(remove, findsOneWidget);
      expect(changed, 0);
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(removed, List.filled(2, '/api/media/m1/linked-sources/anilist'));
      expect(remove, findsNothing);
      expect(changed, 1);
    },
  );

  testWidgets('source actions wrap and remain reachable at 320 dp', (
    tester,
  ) async {
    await pumpSources(
      tester,
      width: 320,
      scale: 2,
      handlers: {
        '/linked-sources': (_) => jsonBody([
          {
            'source': 'anilist',
            'externalId': '42',
            'providedFields': ['title', 'cover'],
          },
        ]),
      },
    );
    for (final icon in [
      LucideIcons.plus,
      LucideIcons.externalLink,
      LucideIcons.crown,
      LucideIcons.pencil,
      LucideIcons.trash2,
    ]) {
      final action = find.widgetWithIcon(IconButton, icon);
      expect(tester.getSize(action).shortestSide, greaterThanOrEqualTo(48));
    }
    await tester.tap(find.byIcon(LucideIcons.chevronDown));
    await tester.pumpAndSettle();
    expect(find.text('cover'), findsOneWidget);
    await tester.tap(find.byIcon(LucideIcons.plus));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('an old profile cannot populate a pending legacy fallback', (
    tester,
  ) async {
    final fallback = Completer<ResponseBody>();
    final container = await pumpSources(
      tester,
      handlers: {'/linked-sources': (_) => fallback.future},
    );
    container.read(serverSessionProvider.notifier).activate((
      profileId: 'other',
      url: 'http://127.0.0.1:5150',
      token: null,
    ));
    fallback.complete(
      jsonBody([
        {'source': 'previous', 'externalId': '12'},
      ]),
    );
    await tester.pumpAndSettle();
    expect(find.text('previous'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'legacy source rows keep defaults and PUT returns the new primary',
    (tester) async {
      var writes = 0;
      await pumpSources(
        tester,
        handlers: {
          '/linked-sources': (request) {
            if (request.method == 'PUT') writes++;
            return jsonBody([
              {
                'source': 'anilist',
                'externalId': '12',
                if (request.method == 'PUT') 'isPrimary': true,
              },
            ]);
          },
        },
      );
      expect(find.byIcon(LucideIcons.trash2), findsOneWidget);
      await tester.tap(find.byIcon(LucideIcons.crown));
      await tester.pumpAndSettle();
      expect(writes, 1);
      expect(find.byIcon(LucideIcons.trash2), findsNothing);
    },
  );

  testWidgets('пусто: приглашение «Привяжите MangaLib…»', (tester) async {
    await pumpSources(tester, handlers: {});
    expect(find.textContaining('Привяжите MangaLib'), findsOneWidget);
    expect(
      find.textContaining(RegExp('Внешние источники', caseSensitive: false)),
      findsOneWidget,
    );
  });

  testWidgets('загрузка: строки источников, crown у primary, чипы полей', (
    tester,
  ) async {
    await pumpSources(
      tester,
      handlers: {
        '/linked-sources': (options) => jsonBody([
          {
            'source': 'anilist',
            'externalId': '30002',
            'url': null,
            'isPrimary': true,
            'title': 'Frieren — AniList',
            'providedFields': ['title', 'cover', 'episodes'],
          },
          {
            'source': 'mangadex',
            'externalId': 'a1b2c3d4-12e5-4f6a-9b8c-1d2e3f4a5b6c',
            'isPrimary': false,
            'title': null,
            'providedFields': null,
          },
        ]),
      },
    );

    expect(find.text('anilist'), findsOneWidget);
    expect(find.text('mangadex'), findsOneWidget);
    for (final icon in [LucideIcons.crown, LucideIcons.pencil]) {
      final column = find.byIcon(icon);
      expect(
        tester.getCenter(column.first).dx,
        tester.getCenter(column.last).dx,
      );
    }
    expect(find.text('3'), findsOneWidget); // счётчик полей
    expect(
      find.byIcon(LucideIcons.crown),
      findsNWidgets(2),
    ); // primary + кнопка
  });

  testWidgets('manual provider selection submits the chosen bare id', (
    tester,
  ) async {
    final writes = <RequestOptions>[];
    await pumpSources(
      tester,
      handlers: {
        '/api/settings/sources': (_) => jsonBody([
          for (final name in ['AniList', 'MangaDex'])
            {
              'id': name.toLowerCase(),
              'name': name,
              'description': '',
              'mediaTypes': ['manga'],
              'requiresApiKey': false,
              'optionalApiKey': false,
              'isConfigured': true,
              'hasKey': false,
              'isEnabled': true,
              'isScraper': false,
            },
        ]),
        '/linked-sources': (request) {
          if (request.method == 'GET') return jsonBody([]);
          writes.add(request);
          return jsonBody([
            {'source': 'mangadex', 'externalId': 'entry-19'},
          ]);
        },
      },
    );
    await tester.tap(find.byTooltip('Добавить'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AniList'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('MangaDex'));
    await tester.pumpAndSettle();
    expect(writes, isEmpty);
    await tester.enterText(find.byType(TextField), '  entry-19  ');
    await tester.pump();
    await tester.tap(find.text('Привязать'));
    await tester.pumpAndSettle();
    expect(writes.single.method, 'POST');
    final body = writes.single.data as Map;
    expect(body['source'], 'mangadex');
    expect(body['externalId'], 'entry-19');
    expect(find.text('mangadex'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('добавление: вставленная ссылка mangadex → source по сайту', (
    tester,
  ) async {
    final bodies = <Map<String, Object?>>[];
    await pumpSources(
      tester,
      handlers: {
        '/api/settings/sources': (options) => jsonBody([
          {
            'id': 'mangadex',
            'name': 'MangaDex',
            'description': '',
            'mediaTypes': ['manga'],
            'requiresApiKey': false,
            'optionalApiKey': false,
            'isConfigured': true,
            'hasKey': false,
            'maskedKey': null,
            'isEnabled': true,
            'isScraper': false,
            'isProxied': null,
          },
        ]),
        '/linked-sources': (options) {
          if (options.method == 'POST') {
            // dio-трансформер мог оставить тело Map'ой (stub-адаптер до сериализации).
            final raw = options.data;
            bodies.add(
              raw is String
                  ? jsonDecode(raw) as Map<String, Object?>
                  : Map<String, Object?>.from(raw as Map),
            );
            return jsonBody([
              {
                'source': 'mangadex',
                'externalId': 'a1b2c3d4-12e5-4f6a-9b8c-1d2e3f4a5b6c',
                'isPrimary': false,
                'title': null,
                'providedFields': null,
              },
            ]);
          }
          return jsonBody([]);
        },
      },
    );

    // Открыть форму.
    await tester.tap(find.byTooltip('Добавить'));
    await tester.pumpAndSettle();

    // Ввести ссылку mangadex в поле ID.
    await tester.enterText(
      find.byType(TextField),
      'https://mangadex.org/title/a1b2c3d4-12e5-4f6a-9b8c-1d2e3f4a5b6c/frieren',
    );
    await tester.pump();
    await tester.tap(find.text('Привязать'));
    await tester.pumpAndSettle();

    // POST-тело: source mangadex (по сайту ссылки) + голый id.
    expect(bodies, isNotEmpty);
    expect(bodies.first['source'], 'mangadex');
    expect(bodies.first['externalId'], 'a1b2c3d4-12e5-4f6a-9b8c-1d2e3f4a5b6c');
  });
}
