import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart' show MethodChannel, MethodCall;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/features/edit-media/images_module.dart';
import 'package:tsundoku_flutter/features/edit-media/module_card.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';

import '../../support/simulate_file_drop.dart';

class StubAdapter implements HttpClientAdapter {
  final uploads = <MultipartFile>[];
  final posted = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.uri.path;
    if (path == '/api/media/m1/covers' && options.method == 'POST') {
      if (options.data case FormData form) {
        uploads.add(form.files.single.value);
      } else {
        posted.add(options.data as Map<String, dynamic>);
      }
    }
    if (path.contains('/api/media/m1/covers/c1') &&
        options.method == 'DELETE') {
      return ResponseBody.fromString(
        jsonEncode(_detailPayload(covers: [], coverUrl: '')),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path.contains('/api/media/m1/covers/c1')) {
      return ResponseBody.fromString(
        jsonEncode(
          _detailPayload(
            covers: [
              {
                'id': 'c1',
                'thumbUrl': 'http://x/c1.jpg',
                'originalUrl': 'http://x/c1.jpg',
                'sourceUrl': null,
                'addedAt': '2024-01-01T00:00:00Z',
              },
              {
                'id': 'c2',
                'thumbUrl': 'http://x/c2.jpg',
                'originalUrl': 'http://x/c2.jpg',
                'sourceUrl': null,
                'addedAt': '2024-01-02T00:00:00Z',
              },
            ],
            coverUrl: 'http://x/c1.jpg',
          ),
        ),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path.contains('/api/media/m1/covers')) {
      return ResponseBody.fromString(
        jsonEncode(
          _detailPayload(
            covers: [
              {
                'id': 'c2',
                'thumbUrl': 'http://x/c2.jpg',
                'originalUrl': 'http://x/c2.jpg',
                'addedAt': '2024-01-02T00:00:00Z',
              },
            ],
            coverUrl: 'http://x/c2.jpg',
          ),
        ),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path.contains('/api/media/m1/covers/c1') &&
        options.method == 'DELETE') {
      return ResponseBody.fromString(
        jsonEncode(_detailPayload(covers: [], coverUrl: '')),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path.contains('/api/media/m1/covers/c1')) {
      return ResponseBody.fromString(
        jsonEncode(
          _detailPayload(
            covers: [
              {
                'id': 'c1',
                'thumbUrl': 'http://x/c1.jpg',
                'originalUrl': 'http://x/c1.jpg',
                'addedAt': '2024-01-01T00:00:00Z',
              },
              {
                'id': 'c2',
                'thumbUrl': 'http://x/c2.jpg',
                'originalUrl': 'http://x/c2.jpg',
                'addedAt': '2024-01-02T00:00:00Z',
              },
            ],
            coverUrl: 'http://x/c1.jpg',
          ),
        ),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    return ResponseBody.fromString(
      jsonEncode(<String, Object?>{}),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Map<String, Object?> _detailPayload({
  required List<Object?> covers,
  required String coverUrl,
}) => <String, Object?>{
  'id': 'm1',
  'type': 'book',
  'title': 'Book',
  'status': 1,
  'createdAt': '2024-01-01T00:00:00Z',
  'coverUrl': coverUrl,
  'covers': covers,
};

void main() {
  Widget wrap(Widget child, [Dio? dio]) => ProviderScope(
    overrides: dio == null
        ? const []
        : [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
    child: MaterialApp(
      theme: buildTsundokuTheme(),
      home: Material(
        child: SingleChildScrollView(child: SizedBox(width: 500, child: child)),
      ),
    ),
  );

  testWidgets('новая запись: поле coverUrl + createModeHint', (tester) async {
    String? entered;
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    dio.httpClientAdapter = StubAdapter();
    await tester.pumpWidget(
      wrap(
        ImagesModule(
          mediaId: null,
          coverUrl: '',
          onCoverUrlChange: (value) => entered = value,
          title: 'Book',
          covers: const [],
          onCoversChange: (_) {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(ModuleCard), findsOneWidget);
    expect(find.byIcon(LucideIcons.image), findsOneWidget);
    expect(find.text('Обложка'), findsOneWidget);
    expect(
      find.textContaining('станут доступны после создания записи'),
      findsOneWidget,
    );
    expect(find.text('URL'), findsNothing); // create-режим без менеджмента
    const url = 'https://example.test/cover.jpg';
    await tester.enterText(find.byType(TextField), url);
    await tester.pump();
    expect(entered, url);
  });

  testWidgets('существующая запись: URL-поле, чекбокс, дроп-зона', (
    tester,
  ) async {
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    dio.httpClientAdapter = StubAdapter();
    await tester.pumpWidget(
      wrap(
        ImagesModule(
          mediaId: 'm1',
          coverUrl: 'http://x/c1.jpg',
          onCoverUrlChange: (_) {},
          title: 'Book',
          covers: const [
            MediaCoverItem(
              id: 'c1',
              thumbUrl: 'http://x/c1.jpg',
              originalUrl: 'http://x/c1.jpg',
              source: null,
              sourceUrl: null,
              addedAt: '2024-01-01T00:00:00Z',
            ),
          ],
          onCoversChange: (_) {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('URL'), findsOneWidget);
    expect(find.text('Сделать активной'), findsOneWidget);
    expect(find.textContaining('перетащите изображения сюда'), findsOneWidget);
    // Кнопка добавления disabled при пустом urlDraft.
    expect(find.text('Добавить обложку'), findsOneWidget);
  });

  testWidgets(
    'image picker cancellation, selection and dropped image use the displayed title',
    (tester) async {
      final adapter = StubAdapter();
      final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:5150'))
        ..httpClientAdapter = adapter;
      final changed = <String>[];
      final bytes = Uint8List.fromList([137, 80, 78, 71]);
      final messenger = tester.binding.defaultBinaryMessenger;
      const channel = MethodChannel('miguelruivo.flutter.plugins.filepicker');
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (calls.length == 1) return null;
        return [
          {'name': 'selected.png', 'bytes': bytes, 'size': bytes.length},
        ];
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(
        wrap(
          ImagesModule(
            mediaId: 'm1',
            coverUrl: '',
            title: 'Book',
            covers: const [],
            onCoverUrlChange: (_) {},
            onCoversChange: (detail) => changed.add(detail.id),
          ),
          dio,
        ),
      );
      await tester.pumpAndSettle();
      final action = find.textContaining('перетащите изображения сюда');
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(calls, hasLength(1));
      expect(adapter.uploads, isEmpty);
      expect(changed, isEmpty);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(calls.last.arguments, containsPair('withData', true));
      expect(adapter.uploads.single.filename, 'selected.png');
      expect(changed, ['m1']);
      await simulateImageDrop(tester, action);
      expect(adapter.uploads.map((file) => file.filename), [
        'selected.png',
        'dropped.png',
      ]);
      expect(changed, ['m1', 'm1']);
      expect(calls, hasLength(2));
    },
  );

  testWidgets('добавление URL: сплит по строкам + POST + covers-change', (
    tester,
  ) async {
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    final adapter = StubAdapter();
    dio.httpClientAdapter = adapter;
    MediaDetail? updated;
    await tester.pumpWidget(
      wrap(
        ImagesModule(
          mediaId: 'm1',
          coverUrl: 'http://x/c1.jpg',
          onCoverUrlChange: (_) {},
          title: 'Book',
          covers: const [
            MediaCoverItem(
              id: 'c1',
              thumbUrl: 'http://x/c1.jpg',
              originalUrl: 'http://x/c1.jpg',
              source: null,
              sourceUrl: null,
              addedAt: '2024-01-01T00:00:00Z',
            ),
          ],
          onCoversChange: (next) => updated = next,
        ),
        dio,
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    // URL-поле — первый TextField (multiline).
    final activate = find.byType(CheckboxListTile);
    expect(tester.widget<CheckboxListTile>(activate).value, isTrue);
    await tester.tap(activate);
    await tester.pump();
    expect(tester.widget<CheckboxListTile>(activate).value, isFalse);
    await tester.enterText(
      find.byType(TextField).first,
      'http://x/a.jpg\nhttp://x/b.jpg',
    );
    await tester.pump();
    expect(find.text('Добавить обложку (2)'), findsOneWidget);
    await tester.tap(find.text('Добавить обложку (2)'), warnIfMissed: false);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(updated, isNotNull); // POST вернул обновлённый MediaDetail
    expect(adapter.posted.map((body) => body['url']), [
      'http://x/a.jpg',
      'http://x/b.jpg',
    ]);
    expect(adapter.posted.map((body) => body['setAsActive']), [false, false]);
    expect(updated!.covers, hasLength(1));
  });

  testWidgets('выбор активной обложки (тап по неактивной плитке)', (
    tester,
  ) async {
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    dio.httpClientAdapter = StubAdapter();
    MediaDetail? updated;
    await tester.pumpWidget(
      wrap(
        ImagesModule(
          mediaId: 'm1',
          coverUrl: 'http://x/c1.jpg',
          onCoverUrlChange: (_) {},
          title: 'Book',
          covers: const [
            MediaCoverItem(
              id: 'c1',
              thumbUrl: 'http://x/c1.jpg',
              originalUrl: 'http://x/c1.jpg',
              source: null,
              sourceUrl: null,
              addedAt: '2024-01-01T00:00:00Z',
            ),
            MediaCoverItem(
              id: 'c2',
              thumbUrl: 'http://x/c2.jpg',
              originalUrl: 'http://x/c2.jpg',
              source: null,
              sourceUrl: null,
              addedAt: '2024-01-02T00:00:00Z',
            ),
          ],
          onCoversChange: (next) => updated = next,
        ),
        dio,
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    // c1 активна (coverUrl == thumbUrl) — бейдж «Активная».
    expect(find.text('Активная'), findsOneWidget);
    // Тап по неактивной плитке (c2) — центр второй плитки.
    final secondTile = find.byType(ClipRRect).at(1);
    await tester.tap(secondTile, warnIfMissed: false);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(updated, isNotNull); // selectCover вернул обновлённый MediaDetail
  });

  testWidgets('удаление обложки', (tester) async {
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    dio.httpClientAdapter = StubAdapter();
    MediaDetail? updated;
    await tester.pumpWidget(
      wrap(
        ImagesModule(
          mediaId: 'm1',
          coverUrl: '',
          onCoverUrlChange: (_) {},
          title: 'Book',
          covers: const [
            MediaCoverItem(
              id: 'c1',
              thumbUrl: 'http://x/c1.jpg',
              originalUrl: 'http://x/c1.jpg',
              source: null,
              sourceUrl: null,
              addedAt: '2024-01-01T00:00:00Z',
            ),
          ],
          onCoversChange: (next) => updated = next,
        ),
        dio,
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    // coverUrl пуст → ни одна не активна; тап по delete-иконке.
    expect(find.text('Активная'), findsNothing);
    await tester.tap(find.byIcon(LucideIcons.trash2), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 100));
    expect(updated, isNotNull);
    expect(updated!.covers, isEmpty);
  });
}
