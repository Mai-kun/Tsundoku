import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart'
    show TsundokuTheme;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/server_connections.dart';
import 'package:tsundoku_flutter/shared/types/index.dart';
import 'package:tsundoku_flutter/shared/ui/confirm_modal.dart';
import 'package:tsundoku_flutter/shared/ui/toast.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/detail_record_panel.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/media_files_section.dart';

import '../../../support/simulate_file_drop.dart';
import '../detail_file_fixture.dart';

class _LocalServer extends ServerConnectionsController {
  @override
  ServerConnectionsState build() => const ServerConnectionsState(
    profiles: [
      ServerProfile(
        id: 'local',
        name: 'Test',
        url: 'http://127.0.0.1:5150',
        isLocalAuto: true,
      ),
    ],
    activeProfileId: 'local',
    isInitialized: true,
  );
}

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

/// Тесты `MediaFilesSection.svelte`: рендер вложений, удаление через
/// confirm, пустое состояние, иконки по расширению.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  List<MediaAttachment> attachments() => [
    MediaAttachment.fromJson({
      'id': 'f1',
      'fileName': 'book.epub',
      'fileSizeBytes': 2048,
      'addedAt': '2024-01-01T00:00:00Z',
    }),
    MediaAttachment.fromJson({
      'id': 'f2',
      'fileName': 'scan.pdf',
      'fileSizeBytes': 1048576,
      'addedAt': '2024-01-02T00:00:00Z',
    }),
  ];

  Future<ProviderContainer> pumpFiles(
    WidgetTester tester, {
    required List<MediaAttachment> attachments,
    bool local = false,
    required StubAdapter Function(StubAdapter stub) stubBuilder,
  }) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    final adapter = stubBuilder(StubAdapter((o) => jsonBody([])));
    dio.httpClientAdapter = adapter;
    final container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(TsundokuApi(dio)),
        if (local) serverConnectionsProvider.overrideWith(_LocalServer.new),
      ],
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
                  child: MediaFilesSection(
                    mediaId: 'm1',
                    attachments: attachments,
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

  testWidgets('drag feedback leaves attachment content and count in place', (
    tester,
  ) async {
    Future<void> pump(bool dragging) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Material(
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 320,
                  child: DetailFilesPanel(
                    count: 2,
                    dragging: dragging,
                    child: const Text('A long attachment name.pdf'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pump(false);
    final content = find.text('A long attachment name.pdf');
    final shape = find.descendant(
      of: find.byType(DetailRecordPanel),
      matching: find.byType(AnimatedContainer),
    );
    BoxDecoration surface() =>
        tester.widget<AnimatedContainer>(shape).decoration! as BoxDecoration;
    final idle = surface();
    final body = tester.getRect(content);
    final count = tester.getRect(find.text('2'));
    await pump(true);
    expect(surface().border, isNull);
    expect(idle.border, isNull);
    expect(
      surface().color,
      TsundokuTheme.of(tester.element(content)).roles.selected,
    );
    expect(surface().color, isNot(idle.color));
    expect(tester.getRect(content), body);
    expect(tester.getRect(find.text('2')), count);
  });

  testWidgets('пусто: «Пока нет прикреплённых файлов»', (tester) async {
    await pumpFiles(tester, attachments: [], stubBuilder: (stub) => stub);
    expect(
      find.textContaining('Пока нет прикреплённых файлов'),
      findsOneWidget,
    );
    expect(
      find.textContaining(RegExp('Файлы и документы', caseSensitive: false)),
      findsOneWidget,
    );
  });

  testWidgets('вложения: имена, размеры (Б/МБ), иконки по расширению', (
    tester,
  ) async {
    await pumpFiles(
      tester,
      attachments: attachments(),
      stubBuilder: (stub) => stub,
    );

    expect(find.text('book.epub'), findsOneWidget);
    expect(find.text('scan.pdf'), findsOneWidget);
    expect(find.text('2.0 КБ'), findsOneWidget); // 2048 ≥ 1024
    expect(find.textContaining('1.0 МБ'), findsOneWidget);
    // Счётчик 2.
    expect(find.text('2'), findsOneWidget);
    // Иконки: BookOpen для epub, FileText для pdf.
    expect(find.byIcon(LucideIcons.bookOpen), findsOneWidget);
    expect(find.byIcon(LucideIcons.fileText), findsOneWidget);
  });

  testWidgets('attachment picker cancel then upload targets the title', (
    tester,
  ) async {
    final platform = DetailFileFixture();
    final adapter = StubAdapter((options) => jsonBody([]));
    final container = await pumpFiles(
      tester,
      attachments: attachments(),
      stubBuilder: (_) => adapter,
    );
    expect(find.byIcon(LucideIcons.eye), findsNothing);
    final attach = find.byTooltip('Прикрепить файл');
    await tester.tap(attach);
    await tester.pumpAndSettle();
    expect(platform.picks, 1);
    expect(adapter.seen, isEmpty);
    platform.nextName = 'story.epub';
    await tester.tap(attach);
    await tester.pumpAndSettle();
    final request = adapter.seen.single;
    expect(request.method, 'POST');
    expect(request.uri.path, '/api/media/m1/files');
    final file = (request.data as FormData).files.single;
    expect(file.key, 'file');
    expect(file.value.filename, 'story.epub');
    expect(file.value.length, 3);
    expect(container.read(toastStoreProvider).first.title, 'Файл прикреплён');
  });

  testWidgets('dropped attachment sends one file for the visible title', (
    tester,
  ) async {
    final platform = DetailFileFixture();
    final adapter = StubAdapter((options) => jsonBody([]));
    final container = await pumpFiles(
      tester,
      attachments: attachments(),
      stubBuilder: (_) => adapter,
    );
    await simulateImageDrop(tester, find.byType(DetailFilesPanel));
    expect(platform.picks, 0);
    expect(adapter.seen.single.method, 'POST');
    expect(adapter.seen.single.uri.path, '/api/media/m1/files');
    final upload = (adapter.seen.single.data as FormData).files.single;
    expect(upload.key, 'file');
    expect(upload.value.filename, 'dropped.png');
    expect(upload.value.length, 4);
    expect(container.read(toastStoreProvider).first.title, 'Файл прикреплён');
  });

  testWidgets('local open and download target different attachments', (
    tester,
  ) async {
    final platform = DetailFileFixture();
    final adapter = StubAdapter(
      (options) => options.method == 'GET'
          ? ResponseBody.fromBytes([13, 27, 8], 200)
          : jsonBody({}),
    );
    final container = await pumpFiles(
      tester,
      local: true,
      attachments: attachments(),
      stubBuilder: (_) => adapter,
    );
    await tester.tap(find.byIcon(LucideIcons.eye).first);
    await tester.pumpAndSettle();
    expect(adapter.seen.single.method, 'POST');
    expect(adapter.seen.single.uri.path, '/api/media/m1/files/f1/open');
    expect(
      container.read(toastStoreProvider).first.title,
      'Файл открыт в системной программе',
    );
    await tester.tap(find.byIcon(LucideIcons.download).last);
    await tester.pumpAndSettle();
    expect(adapter.seen, hasLength(2));
    expect(adapter.seen.last.method, 'GET');
    expect(adapter.seen.last.uri.path, '/api/media/m1/files/f2/download');
    expect(platform.savedName, 'scan.pdf');
    expect(platform.savedBytes, [13, 27, 8]);
  });

  testWidgets('удаление: confirm (danger) → DELETE → тост', (tester) async {
    late ProviderContainer container;
    container = await pumpFiles(
      tester,
      attachments: attachments(),
      stubBuilder: (stub) => StubAdapter((options) {
        if (options.method == 'DELETE' &&
            options.path.contains('/api/media/m1/files/f1')) {
          return jsonBody([
            {
              'id': 'f2',
              'fileName': 'scan.pdf',
              'fileSizeBytes': 1048576,
              'addedAt': '2024-01-02T00:00:00Z',
            },
          ]);
        }
        return jsonBody([]);
      }),
    );

    await tester.tap(find.bySemanticsLabel('Удалить файл').first);
    await tester.pumpAndSettle();

    // Confirm-модалка: danger-диалог.
    expect(find.textContaining('Удалить файл «book.epub»'), findsOneWidget);
    await tester.tap(find.text('Удалить')); // confirmLabel = common.delete
    await tester.pumpAndSettle();

    expect(
      container.read(toastStoreProvider).any((t) => t.title == 'Файл удалён'),
      isTrue,
    );
  });
}
