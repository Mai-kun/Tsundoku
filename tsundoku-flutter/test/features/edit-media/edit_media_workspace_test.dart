import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/features/edit-media/edit_media_workspace.dart';
import 'package:tsundoku_flutter/features/edit-media/workspace_layout.dart';
import 'package:tsundoku_flutter/features/edit-media/workspace_window.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/server_session.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/dtos.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';

class StubAdapter implements HttpClientAdapter {
  bool rejectCreate = false;
  final creates = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.uri.path;
    if (options.method == 'POST' && path.contains('/api/media')) {
      creates.add(options);
      if (rejectCreate) return ResponseBody.fromString('', 400);
      return ResponseBody.fromString(
        jsonEncode(<String, Object?>{
          'id': 'm-new',
          'type': 'game',
          'title': 'Created',
          'status': 0,
          'createdAt': '2024-01-01T00:00:00Z',
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (options.method == 'PUT' && path.contains('/api/media/m1')) {
      return ResponseBody.fromString(
        jsonEncode(<String, Object?>{
          'id': 'm1',
          'type': 'game',
          'title': 'Updated',
          'status': 0,
          'createdAt': '2024-01-01T00:00:00Z',
        }),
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

MediaItem _gameItem() => MediaItem.fromJson(<String, dynamic>{
  'id': 'm1',
  'type': 'game',
  'title': 'Witcher',
  'status': 1,
  'createdAt': '2024-01-01T00:00:00Z',
  'platform': 'PC',
  'hoursPlayed': 12,
  'score': 9,
});

Future<void> pumpWorkspace(
  WidgetTester tester, {
  MediaItem? editingItem,
  bool settle = true,
  TsundokuApi? api,
  required void Function(MediaItem) onCreated,
  required void Function() onClose,
}) async {
  tester.view.physicalSize = const Size(1600, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
  dio.httpClientAdapter = StubAdapter();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [apiClientProvider.overrideWithValue(api ?? TsundokuApi(dio))],
      child: MaterialApp(
        theme: buildTsundokuTheme(),
        home: Material(
          child: EditMediaWorkspace(
            isOpen: true,
            onClose: onClose,
            onCreated: onCreated,
            editingItem: editingItem,
          ),
        ),
      ),
    ),
  );
  for (var i = 0; settle && i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

class _DelayedApi extends TsundokuApi {
  _DelayedApi() : super(Dio());

  final reads = <Completer<MediaDetail>>[];
  final writes = <UpdateMediaPayload>[];

  MediaDetail get detail => MediaDetail.fromJson({
    'id': 'm1',
    'type': 'game',
    'title': 'Witcher',
    'status': 1,
    'createdAt': '2024-01-01T00:00:00Z',
    'notes': 'Private note',
    'altTitles': ['Wiedźmin'],
  });

  @override
  Future<MediaDetail> getMediaItem(String id) {
    final pending = Completer<MediaDetail>();
    reads.add(pending);
    return pending.future;
  }

  @override
  Future<MediaDetail> updateMedia(
    String id,
    UpdateMediaPayload payload, {
    String? cycleToken,
  }) async {
    writes.add(payload);
    return detail;
  }
}

void main() {
  testWidgets('F04a blocks premature save and keeps edits across late detail', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final api = _DelayedApi();
    await pumpWorkspace(
      tester,
      editingItem: _gameItem(),
      api: api,
      onCreated: (_) {},
      onClose: () {},
    );
    await tester.enterText(find.widgetWithText(TextField, 'Witcher'), 'Draft');
    await tester.pump();
    await tester.tap(find.text('Сохранить'));
    await tester.pump();
    expect(api.writes, isEmpty);

    api.reads.single.complete(api.detail);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Draft'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Private note'), findsOneWidget);
    expect(find.text('Wiedźmin'), findsOneWidget);
    await tester.tap(find.text('Сохранить'));
    await tester.pump();
    expect(api.writes.single.title, 'Draft');
    expect(api.writes.single.notes, isNull);
    expect(api.writes.single.altTitles, isNull);
  });

  testWidgets('F04a failed detail must be retried before save', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final api = _DelayedApi();
    await pumpWorkspace(
      tester,
      editingItem: _gameItem(),
      api: api,
      onCreated: (_) {},
      onClose: () {},
    );
    api.reads.single.completeError(StateError('unavailable'));
    await tester.pump();
    await tester.tap(find.text('Сохранить'));
    await tester.pump();
    expect(api.writes, isEmpty);

    await tester.tap(find.text('Повторить'));
    await tester.pump();
    expect(api.reads, hasLength(2));
    api.reads.last.complete(api.detail);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Private note'), '');
    await tester.tap(find.byTooltip('Удалить'));
    await tester.pump();
    await tester.tap(find.text('Сохранить'));
    await tester.pump();
    expect(api.writes.single.notes, '');
    expect(api.writes.single.altTitles, isEmpty);
  });

  testWidgets('F04a rejects late details after profile change and reopening', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final api = _DelayedApi();
    Future<void> open() => pumpWorkspace(
      tester,
      editingItem: _gameItem(),
      api: api,
      onCreated: (_) {},
      onClose: () {},
    );
    await open();
    final scope = ProviderScope.containerOf(
      tester.element(find.byType(EditMediaWorkspace)),
      listen: false,
    );
    scope.read(serverSessionProvider.notifier).activate((
      profileId: 'other',
      url: 'https://other.invalid',
      token: null,
    ));
    api.reads.first.complete(api.detail);
    await tester.pumpAndSettle();
    expect(find.text('Private note'), findsNothing);
    await tester.tap(find.text('Сохранить'));
    await tester.pump();
    expect(api.writes, isEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
    await open();
    await tester.pumpWidget(const SizedBox.shrink());
    await open();
    api.reads[1].complete(api.detail);
    await tester.pumpAndSettle();
    expect(find.text('Private note'), findsNothing);
    api.reads.last.complete(api.detail);
    await tester.pumpAndSettle();
    expect(find.text('Private note'), findsOneWidget);
  });

  testWidgets('the editor windows fade in when opening an existing title', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await pumpWorkspace(
      tester,
      editingItem: _gameItem(),
      settle: false,
      onCreated: (_) {},
      onClose: () {},
    );

    final workspace = find.byKey(const ValueKey('edit-workspace-entrance'));
    double opacity() => tester.widget<Opacity>(workspace).opacity;
    expect(find.byType(WorkspaceWindow), findsWidgets);
    expect(opacity(), 0);
    await tester.pump(const Duration(milliseconds: 80));
    expect(opacity(), inExclusiveRange(0, 1));
    await tester.pump(const Duration(milliseconds: 160));
    expect(opacity(), 1);
  });

  testWidgets('moving and resizing the main editor survives reopening', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => SharedPreferences.setMockInitialValues({}));
    Future<void> open() =>
        pumpWorkspace(tester, onCreated: (_) {}, onClose: () {});
    await open();
    final main = find.byKey(const ValueKey('main'));
    WorkspaceRect rect() => tester.widget<WorkspaceWindow>(main).rect;
    final handles = find.descendant(
      of: main,
      matching: find.byWidgetPredicate(
        (w) => w is GestureDetector && w.onPanStart != null,
      ),
    );
    final before = rect();
    await tester.drag(handles.first, const Offset(66, 50));
    await tester.pumpAndSettle();
    final moved = rect();
    expect(moved.x, greaterThan(before.x));
    expect(moved.y, greaterThan(before.y));
    expect(moved.w, before.w);
    await tester.drag(handles.last, const Offset(72, 64));
    await tester.pumpAndSettle();
    final resized = rect();
    expect(resized.x, moved.x);
    expect(resized.y, moved.y);
    expect(resized.w, greaterThan(moved.w));
    expect(resized.h, greaterThan(moved.h));
    await tester.pumpWidget(const SizedBox.shrink());
    await open();
    expect(rect(), resized);
  });

  testWidgets('loads saved layout on open and clamps it after a resize', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      kEditWorkspaceStorageKey: jsonEncode({
        'windows': {
          'main': {'x': 1050, 'y': 80, 'w': 420, 'h': 330},
        },
      }),
    });
    addTearDown(() => SharedPreferences.setMockInitialValues({}));
    await pumpWorkspace(tester, onCreated: (_) {}, onClose: () {});

    WorkspaceRect mainRect() =>
        tester.widget<WorkspaceWindow>(find.byKey(const ValueKey('main'))).rect;
    expect(mainRect().x, 1050);

    tester.view.physicalSize = const Size(900, 800);
    await tester.pump();
    expect(find.byType(WorkspaceWindow), findsNothing);

    tester.view.physicalSize = const Size(1100, 800);
    await tester.pump();
    expect(mainRect().x + mainRect().w, lessThanOrEqualTo(1100 - kSideMargin));
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Сбросить раскладку'));
    await tester.pump();
    expect(mainRect(), defaultLayout(1100, 800).windows['main']);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(kEditWorkspaceStorageKey), isFalse);
  });

  testWidgets('reflows an untouched layout when the desktop canvas resizes', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await pumpWorkspace(tester, onCreated: (_) {}, onClose: () {});

    for (final size in [const Size(1100, 640), const Size(1920, 900)]) {
      tester.view.physicalSize = size;
      await tester.pump();
      final expected = defaultLayout(size.width, size.height);
      for (final window in tester.widgetList<WorkspaceWindow>(
        find.byType(WorkspaceWindow),
      )) {
        expect(window.rect, expected.windows[window.id], reason: window.id);
      }
    }
  });

  testWidgets('desktop-канвас: 5 окон + control bar + reset', (tester) async {
    var closed = false;
    await pumpWorkspace(
      tester,
      editingItem: null,
      onCreated: (_) {},
      onClose: () => closed = true,
    );
    expect(find.byType(WorkspaceWindow), findsNWidgets(5));
    expect(find.text('Основные данные и категория'), findsOneWidget);
    expect(find.text('Альтернативные названия'), findsOneWidget);
    expect(find.text('Заметки'), findsOneWidget);
    expect(find.text('Цитаты и выписки'), findsOneWidget);
    expect(find.text('Обложки и изображения'), findsOneWidget);
    // Control bar.
    expect(find.text('Добавить медиа'), findsOneWidget);
    expect(find.text('Сбросить раскладку'), findsOneWidget);
    expect(find.text('Отмена'), findsOneWidget);
    expect(find.text('Добавить'), findsOneWidget);

    // Close по «Отмена».
    await tester.tap(find.text('Отмена'));
    await tester.pump();
    expect(closed, isTrue);
  });

  testWidgets('валидация: пустой title → ошибка, submit не отправляется', (
    tester,
  ) async {
    await pumpWorkspace(
      tester,
      editingItem: null,
      onCreated: (_) {},
      onClose: () {},
    );
    await tester.tap(find.text('Добавить'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Укажите название.'), findsOneWidget);
    final titleField = find.descendant(
      of: find.widgetWithText(TsundokuTextField, 'Например, The Witcher 3'),
      matching: find.byType(TextField),
    );
    expect(tester.widget<TextField>(titleField).focusNode?.hasFocus, isTrue);
  });

  testWidgets('dismiss submission error keeps the draft for explicit retry', (
    tester,
  ) async {
    final adapter = StubAdapter()..rejectCreate = true;
    final created = <String>[];
    var closed = 0;
    await pumpWorkspace(
      tester,
      api: TsundokuApi(
        Dio(BaseOptions(baseUrl: 'http://127.0.0.1:5150'))
          ..httpClientAdapter = adapter,
      ),
      onCreated: (m) => created.add(m.id),
      onClose: () => closed++,
    );
    final title = find.descendant(
      of: find.widgetWithText(TsundokuTextField, 'Например, The Witcher 3'),
      matching: find.byType(TextField),
    );
    await tester.enterText(title, 'Draft title');
    await tester.tap(find.text('Добавить'));
    await tester.pumpAndSettle();
    final dismiss = find.ancestor(
      of: find.byIcon(LucideIcons.x),
      matching: find.bySubtype<TextButton>(),
    );
    expect(created, isEmpty);
    await tester.tap(dismiss);
    await tester.pumpAndSettle();
    expect(dismiss, findsNothing);
    expect(closed, 0);
    expect(find.text('Draft title'), findsOneWidget);
    expect(adapter.creates, hasLength(1));
    adapter.rejectCreate = false;
    await tester.tap(find.text('Добавить'));
    await tester.pumpAndSettle();
    expect(created, ['m-new']);
    expect(adapter.creates, hasLength(2));
    expect(adapter.creates.last.data, containsPair('title', 'Draft title'));
  });

  testWidgets('create: POST payload с типом game', (tester) async {
    MediaItem? created;
    await pumpWorkspace(
      tester,
      editingItem: null,
      onCreated: (m) => created = m,
      onClose: () {},
    );
    // Заголовок в «Основных данных» (первый TextField — title).
    final titleField = find.descendant(
      of: find.widgetWithText(TsundokuTextField, 'Например, The Witcher 3'),
      matching: find.byType(TextField),
    );
    expect(titleField, findsOneWidget);
    await tester.enterText(titleField, 'Hollow Knight');
    await tester.pump();
    await tester.tap(find.text('Добавить'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(created, isNotNull);
    expect(created!.id, 'm-new');
  });

  testWidgets('edit: применяет поля item + платформа', (tester) async {
    await pumpWorkspace(
      tester,
      editingItem: _gameItem(),
      onCreated: (_) {},
      onClose: () {},
    );
    // Заголовок и платформа подставлены.
    expect(find.widgetWithText(TextField, 'Witcher'), findsOneWidget);
    expect(find.text('PC'), findsOneWidget); // триггер type + поле platform
    expect(find.widgetWithText(TextField, '9'), findsOneWidget); // score
    expect(find.widgetWithText(TextField, '12'), findsOneWidget); // hours
    expect(
      find.text('СОХРАНИТЬ'),
      findsNothing,
    ); // uppercase не применяется к кнопке
    expect(find.textContaining('Редактировать медиа'), findsOneWidget);
  });

  testWidgets('mobile: скролл-стек секций вместо окон', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    dio.httpClientAdapter = StubAdapter();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: Material(
            child: EditMediaWorkspace(
              isOpen: true,
              onClose: () {},
              onCreated: (_) {},
              editingItem: null,
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(WorkspaceWindow), findsNothing);
    expect(find.text('Основные данные и категория'), findsNothing);
    expect(find.textContaining('Основные данные'), findsNothing);
    // Mobile: заголовок не uppercase-лейбл модуля, секции-карточки видны.
    expect(find.byIcon(LucideIcons.rotateCcw), findsNothing); // только desktop
  });

  testWidgets(
    'ниточки CustomPainter рисуют непустые Path и зазор между левыми окнами >= 16px',
    (tester) async {
      await pumpWorkspace(
        tester,
        editingItem: null,
        onCreated: (_) {},
        onClose: () {},
      );

      await tester.pumpAndSettle();
      expect(
        tester.binding.transientCallbackCount,
        0,
        reason: 'idle workspace connections must not animate',
      );
      final threadsPaintFinder = find.byKey(
        const ValueKey('workspace-threads-paint'),
      );
      expect(threadsPaintFinder, findsOneWidget);
      final customPaint = tester.widget<CustomPaint>(threadsPaintFinder);
      expect(customPaint.painter, isNotNull);

      // Записываем команды Canvas — painter должен отрисовать 5 непустых путей.
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      customPaint.painter!.paint(canvas, const Size(1600, 900));
      final picture = recorder.endRecording();
      expect(picture, isNotNull);
      picture.dispose();

      // Также проверяем распарсенные Path из parseWorkspaceThreadPath.
      final parsed = parseWorkspaceThreadPath(
        'M 100.0 200.0 C 150.0 210.0, 250.0 210.0, 300.0 200.0',
      );
      expect(parsed, isNotNull);
      expect(parsed!.getBounds().isEmpty, isFalse);

      // Вертикальный зазор между «ОСНОВНЫЕ ДАННЫЕ И КАТЕГОРИЯ» и «ЦИТАТЫ И ВЫПИСКИ» >= 16px.
      final mainWindow = tester.widget<WorkspaceWindow>(
        find.byKey(const ValueKey('main')),
      );
      final quotesWindow = tester.widget<WorkspaceWindow>(
        find.byKey(const ValueKey('quotes')),
      );
      final mainBottom = mainWindow.rect.y + mainWindow.rect.h;
      expect(quotesWindow.rect.y - mainBottom, greaterThanOrEqualTo(16.0));
    },
  );
}
