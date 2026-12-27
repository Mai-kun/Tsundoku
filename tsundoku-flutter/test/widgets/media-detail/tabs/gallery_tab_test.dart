import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/types/index.dart';
import 'package:tsundoku_flutter/shared/ui/confirm_modal.dart';
import 'package:tsundoku_flutter/shared/ui/context_menu_controller.dart';
import 'package:tsundoku_flutter/shared/ui/lightbox.dart';
import 'package:tsundoku_flutter/shared/ui/toast.dart';
import 'package:tsundoku_flutter/widgets/media-detail/tabs/gallery_tab.dart';

import '../detail_file_fixture.dart';

class StubAdapter implements HttpClientAdapter {
  final ResponseBody Function(RequestOptions options) handler;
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

/// Тесты `GalleryTab.svelte`: пустая галерея, карточки + удаление через
/// confirm.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  List<MediaGalleryItem> gallery() => [
    MediaGalleryItem.fromJson({
      'id': 'g1',
      'thumbUrl': 'http://127.0.0.1:5150/api/media/m1/gallery/g1/thumb.webp',
      'originalUrl': '/api/media/m1/gallery/g1/image.webp',
      'title': 'Screenshot 1',
      'addedAt': '2024-01-01T00:00:00Z',
    }),
  ];

  Future<ProviderContainer> pumpGallery(
    WidgetTester tester, {
    required List<MediaGalleryItem> gallery,
    double width = 1440,
    VoidCallback? onChanged,
    List<String>? requests,
    List<FormData>? uploads,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    final adapter = StubAdapter((options) {
      requests?.add('${options.method} ${options.path}');
      if (options.method == 'POST' && options.path == '/api/media/m1/gallery') {
        uploads?.add(options.data as FormData);
        return jsonBody({
          'id': 'g2',
          'title': 'New image',
          'thumbUrl': '/gallery/g2/thumb.webp',
          'originalUrl': '/gallery/g2/image.webp',
          'addedAt': '2024-01-02T00:00:00Z',
        });
      }
      if (options.path.endsWith('/set-as-cover')) {
        return jsonBody({
          'id': 'm1',
          'type': 'game',
          'title': 'Game',
          'status': 1,
          'createdAt': '2024-01-01T00:00:00Z',
        });
      }
      if (options.method == 'DELETE' && options.path.contains('/gallery/g1')) {
        return jsonBody(<String, Object?>{});
      }
      return jsonBody(<String, Object?>{});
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
          home: Material(
            child: Stack(
              children: [
                SingleChildScrollView(
                  child: GalleryTab(
                    mediaId: 'm1',
                    gallery: gallery,
                    onChanged: onChanged,
                  ),
                ),
                const ConfirmModal(),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    return container;
  }

  testWidgets('пусто: «Галерея пуста…» + Image-иконка', (tester) async {
    await pumpGallery(tester, gallery: []);

    expect(find.textContaining('Галерея пуста'), findsOneWidget);
    expect(find.byIcon(LucideIcons.image), findsOneWidget);
    expect(find.textContaining('Загрузить картинку'), findsOneWidget);
    expect(find.textContaining('Ctrl+V'), findsNWidgets(2)); // hint + empty
  });

  testWidgets('gallery picker and paste upload only outside the lightbox', (
    tester,
  ) async {
    final platform = DetailFileFixture();
    final uploads = <FormData>[];
    final requests = <String>[];
    var changes = 0;
    final container = await pumpGallery(
      tester,
      gallery: gallery(),
      uploads: uploads,
      requests: requests,
      onChanged: () => changes++,
    );
    Future<void> paste() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
    }

    final upload = find.widgetWithText(OutlinedButton, 'Загрузить картинку');
    await tester.tap(upload);
    await tester.pumpAndSettle();
    expect(platform.picks, 1);
    expect(requests, isEmpty);
    platform.nextName = 'review.png';
    await tester.tap(upload);
    await tester.pumpAndSettle();
    expect(uploads.single.files.single.value.filename, 'review.png');
    expect(uploads.single.files.single.value.length, 3);
    await paste();
    expect(platform.pastes, 1);
    expect(uploads.last.files.single.value.filename, endsWith('.jpg'));
    expect(uploads.last.files.single.value.length, 2);
    expect(changes, 2);

    await tester.tap(find.byType(Image));
    await tester.pumpAndSettle();
    expect(container.read(lightboxProvider).url, gallery().single.originalUrl);
    await paste();
    expect(platform.pastes, 1);
    expect(requests, List.filled(2, 'POST /api/media/m1/gallery'));
    expect(changes, 2);
  });

  testWidgets('touch actions set a cover without opening the lightbox', (
    tester,
  ) async {
    var changes = 0;
    final requests = <String>[];
    final container = await pumpGallery(
      tester,
      gallery: gallery(),
      width: 320,
      onChanged: () => changes++,
      requests: requests,
    );
    await tester.tap(find.byTooltip('Действия со скриншотом'));
    await tester.pump();
    expect(container.read(lightboxProvider).isOpen, isFalse);
    final menu = container.read(contextMenuStoreProvider);
    expect(menu.isOpen, isTrue);
    menu.items.singleWhere((item) => item.id == 'set-cover').action!();
    await tester.pumpAndSettle();
    expect(requests, ['POST /api/media/m1/gallery/g1/set-as-cover']);
    expect(changes, 1);
  });

  testWidgets('touch delete remains behind confirmation', (tester) async {
    final container = await pumpGallery(tester, gallery: gallery());
    expect(find.byType(Image), findsOneWidget);
    expect(find.byIcon(LucideIcons.trash2), findsNothing);
    await tester.tap(find.byIcon(LucideIcons.ellipsis));
    final menu = container.read(contextMenuStoreProvider);
    menu.items.singleWhere((item) => item.id == 'delete').action!();
    await tester.pumpAndSettle();

    expect(find.textContaining('Удалить этот скриншот'), findsOneWidget);
    await tester.tap(find.text('Удалить'));
    await tester.pumpAndSettle();

    expect(
      container
          .read(toastStoreProvider)
          .any((t) => t.title == 'Скриншот удалён'),
      isTrue,
    );
  });
}
