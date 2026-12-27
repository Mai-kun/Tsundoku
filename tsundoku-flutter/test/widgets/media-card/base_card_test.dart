import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart' show kSecondaryButton, PointerDeviceKind;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/entities/media/ui/media_poster.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart' show tProvider;
import 'package:tsundoku_flutter/shared/api/server_connections.dart';
import 'package:tsundoku_flutter/shared/platform/platform.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/context_menu.dart';
import 'package:tsundoku_flutter/shared/ui/context_menu_controller.dart';
import 'package:tsundoku_flutter/shared/ui/toast.dart';
import 'package:tsundoku_flutter/widgets/media-card/base_card.dart';
import 'package:tsundoku_flutter/widgets/media-card/card_types.dart';
import 'package:tsundoku_flutter/widgets/media-card/franchise_group_card.dart';

class _CardConnections extends ServerConnectionsController {
  @override
  ServerConnectionsState build() => const ServerConnectionsState();

  void useLocalProfile() {
    state = const ServerConnectionsState(
      profiles: [
        ServerProfile(
          id: 'local',
          name: 'Local',
          url: 'http://127.0.0.1:5150',
          isLocalAuto: true,
        ),
      ],
      activeProfileId: 'local',
      isInitialized: true,
    );
  }
}

class _CardPlatform extends Fake implements PlatformService {
  var failCopy = false;
  final copied = <String>[];
  final opened = <String>[];
  final images = <Uint8List>[];
  final files = <String, Uint8List>{};

  @override
  Future<void> copyText(String text) async {
    if (failCopy) throw StateError('Clipboard unavailable');
    copied.add(text);
  }

  @override
  Future<void> copyImagePng(Uint8List pngBytes) async => images.add(pngBytes);

  @override
  Future<void> openExternalUrl(String url) async => opened.add(url);

  @override
  Future<void> saveFile({
    required String suggestedName,
    required Uint8List bytes,
    bool atomic = false,
  }) async {
    files[suggestedName] = bytes;
  }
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

MediaItem bookItem({bool blurred = false}) => MediaItem.fromJson({
  'id': 'm1',
  'type': 'book',
  'title': 'Норагами',
  'status': 2,
  'score': 8,
  'isCoverBlurred': blurred,
  'createdAt': '2024-01-01T00:00:00Z',
});

/// Widget-тесты `BaseCard.svelte`: тап/клавиатура → onOpen, hover-панель,
/// префетч на hover, контекст-меню, удаление удержанием, deleteError-alert.
void main() {
  late ProviderContainer container;
  late StubAdapter adapter;
  late _CardConnections connections;
  late bool legacyBlurEndpoint;
  bool? sourceBlur;
  var openCount = 0;
  MediaItem? openedItem;
  final statusCalls = <MediaStatus>[];
  var deleteCount = 0;
  Object? deleteError;
  final cover = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk'
    '+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  );

  Future<void> pumpCard(
    WidgetTester tester, {
    bool showMenu = false,
    bool blurred = false,
    Widget? hover,
    ValueChanged<MediaItem>? onEdit,
    MediaItem? item,
    ValueChanged<String>? onGroupCreated,
  }) async {
    final card = Center(
      child: SizedBox(
        width: 300,
        height: 450,
        child: BaseCard(
          props: MediaCardProps(
            item: item ?? bookItem(blurred: blurred),
            showProgress: true,
            onOpen: (i) {
              openCount += 1;
              openedItem = i;
            },
            onStatusChange: (i, s) => statusCalls.add(s),
            onEdit: onEdit,
            onGroupCreated: onGroupCreated,
            onDelete: (i) async {
              deleteCount += 1;
              if (deleteError != null) throw deleteError!;
            },
          ),
          hover: hover ?? const SizedBox(key: Key('hover-layer')),
          children: const SizedBox(key: Key('passive')),
        ),
      ),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: showMenu ? Stack(children: [card, const ContextMenu()]) : card,
        ),
      ),
    );
    await tester.pump();
  }

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    legacyBlurEndpoint = false;
    sourceBlur = true;
    adapter = StubAdapter((options) {
      if (options.path == '/api/media') return jsonBody([bookItem().toJson()]);
      if (options.path == '/api/media/m1') return jsonBody(bookItem().toJson());
      if (options.path == '/media-assets/m1/original.webp') {
        return ResponseBody.fromBytes(cover, 200);
      }
      if (options.path == '/api/media/m1/cover-blur') {
        if (legacyBlurEndpoint) return ResponseBody.fromString('', 404);
        final blurred = (options.data as Map)['isCoverBlurred'];
        return jsonBody({
          'isCoverBlurred': blurred ?? sourceBlur,
          'coverBlurOverride': blurred,
        });
      }
      return jsonBody(<String, Object?>{});
    });
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    dio.httpClientAdapter = adapter;
    final api = TsundokuApi(dio);
    connections = _CardConnections();
    container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(api),
        serverConnectionsProvider.overrideWith(() => connections),
      ],
    );
    addTearDown(container.dispose);
    openCount = 0;
    openedItem = null;
    statusCalls.clear();
    deleteCount = 0;
    deleteError = null;
  });

  testWidgets('keeps the caption below a separately clipped poster', (
    tester,
  ) async {
    await pumpCard(tester);

    final poster = tester.getRect(find.byType(MediaPoster));
    final footerContent = tester.getRect(find.byKey(const Key('passive')));
    final card = tester.getRect(find.byType(BaseCard));

    expect(footerContent.top - poster.bottom, 4);
    expect(card.bottom, greaterThanOrEqualTo(footerContent.bottom));
    final clip = find.ancestor(
      of: find.byType(MediaPoster),
      matching: find.byType(ClipRRect),
    );
    expect(tester.widget<ClipRRect>(clip.first).clipBehavior, Clip.antiAlias);
  });

  testWidgets('рендерит пассивный слой, timeHint-чип, бейджи статуса/оценки', (
    tester,
  ) async {
    final item = bookItem();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Center(
            child: SizedBox(
              width: 300,
              height: 450,
              child: BaseCard(
                props: MediaCardProps(
                  item: item,
                  timeHint: const CardTimeHint(
                    label: 'осталось ~2 ч',
                    canFinishNow: true,
                  ),
                ),
                hover: null,
                children: const SizedBox(key: Key('passive')),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('passive')), findsOneWidget);
    expect(find.text('осталось ~2 ч'), findsOneWidget);
    // Бейджи из MediaPoster: статус-иконка planned bookmark + score 8.
    expect(find.byIcon(LucideIcons.check), findsOneWidget);
    expect(find.text('8'), findsOneWidget);
  });

  testWidgets('тап → onOpen(item)', (tester) async {
    await pumpCard(tester);
    await tester.tap(find.byType(BaseCard));
    expect(openCount, 1);
    expect(openedItem?.id, 'm1');
  });

  testWidgets('hover reveals controls and keeps the caption in place', (
    tester,
  ) async {
    await pumpCard(tester);
    final passive = find.byKey(const Key('passive'));
    final hover = find.byKey(const Key('hover-layer'));
    final original = tester.getRect(passive);
    double visibility() => tester
        .widget<AnimatedOpacity>(
          find.ancestor(of: hover, matching: find.byType(AnimatedOpacity)),
        )
        .opacity;
    expect(visibility(), 0);
    final center = tester.getCenter(find.byType(BaseCard));
    final gesture = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      pointer: 7,
    );
    await gesture.addPointer(location: center);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(center);
    await tester.pumpAndSettle();

    expect(visibility(), 1);
    expect(tester.getRect(passive), original);
    expect(
      find.ancestor(of: passive, matching: find.byType(AnimatedOpacity)),
      findsNothing,
    );
    expect(tester.getBottomLeft(hover).dy, lessThan(original.top));
    await gesture.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(visibility(), 0);
    expect(tester.getRect(passive), original);
  });

  testWidgets('hover → hover-префетч детали через 150ms', (tester) async {
    await pumpCard(tester);
    final center = tester.getCenter(find.byType(BaseCard));
    final gesture = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      pointer: 7,
    );
    await gesture.addPointer(location: center);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(center);
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pumpAndSettle();

    expect(
      adapter.seen.any((o) => o.path.contains('/api/media/m1')),
      isTrue,
      reason: 'hover запускает schedulePrefetchMediaDetail(item.id)',
    );
  });

  testWidgets(
    'правый клик без локального сервера скрывает действия проводника',
    (tester) async {
      await pumpCard(tester);
      await tester.tap(find.byType(BaseCard), buttons: kSecondaryButton);
      await tester.pump();

      final state = container.read(contextMenuStoreProvider);
      expect(state.isOpen, isTrue);
      final ids = state.items.map((i) => i.id).toList();
      expect(
        ids,
        containsAll([
          'edit',
          'status',
          'add-to-list',
          'copy-title',
          'separator-poster',
          'separator1',
          'delete',
        ]),
      );
      expect(ids, isNot(contains('open-title-folder')));
      // delete: danger + holdToDelete (hold = подтверждение).
      final delete = state.items.firstWhere((i) => i.id == 'delete');
      expect(delete.kind, 'danger');
      expect(delete.holdToDelete, isTrue);
      // status-подменю: 4 пункта (onHold в меню отсутствует — 1-в-1).
      final statusItem = state.items.firstWhere((i) => i.id == 'status');
      expect(statusItem.children, hasLength(4));
    },
  );

  testWidgets('local reveal actions request only relative synthetic paths', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    container.read(serverConnectionsProvider);
    connections.useLocalProfile();
    await pumpCard(
      tester,
      showMenu: true,
      item: bookItem().copyWithFields(coverUrl: '/media-assets/m1/thumb.webp'),
    );
    for (final id in ['reveal-poster', 'open-title-folder']) {
      await tester.tap(find.byType(BaseCard), buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      final menu = container.read(contextMenuStoreProvider);
      final command = find.text(
        menu.items.singleWhere((i) => i.id == id).label!,
      );
      await tester.ensureVisible(command);
      await tester.tap(command);
      await tester.pumpAndSettle();
    }
    final posts = adapter.seen.where((request) => request.method == 'POST');
    expect(
      posts.map((r) => r.path),
      everyElement('/api/system/reveal-in-explorer'),
    );
    expect(posts.map((r) => r.data), [
      {'path': 'media/m1/thumb.webp'},
      {'path': 'media/m1'},
    ]);
  });

  testWidgets('cancel grouping from a card without mutating its membership', (
    tester,
  ) async {
    final created = <String>[];
    await pumpCard(tester, showMenu: true, onGroupCreated: created.add);
    await tester.tap(find.byType(BaseCard), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    final menu = container.read(contextMenuStoreProvider);
    final group = menu.items.singleWhere((item) => item.id == 'group-titles');
    await tester.tap(find.text(group.label!));
    await tester.pumpAndSettle();
    expect(adapter.seen.any((request) => request.path == '/api/media'), isTrue);
    final close = find.byTooltip(container.read(tProvider).common.close);
    expect(close.hitTestable(), findsOneWidget);
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(created, isEmpty);
    expect(close, findsNothing);
    expect(adapter.seen.where((request) => request.method != 'GET'), isEmpty);
  });

  testWidgets('card menu sends original artwork and links to a fake platform', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = _CardPlatform();
    final previous = platformService;
    addTearDown(() => platformService = previous);
    platformService = service;
    const url = '/media-assets/m1/thumb.webp';
    await pumpCard(
      tester,
      showMenu: true,
      item: bookItem().copyWithFields(
        coverUrl: url,
        externalId: '37',
        externalSource: 'anilist',
      ),
    );
    for (final id in [
      'copy-title',
      'copy-cover-url',
      'copy-image',
      'save-poster',
      'open-on-source',
      'add-to-list',
    ]) {
      await tester.tap(find.byType(BaseCard), buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      final menu = container.read(contextMenuStoreProvider);
      final action = menu.items.singleWhere((item) => item.id == id);
      final command = find.text(action.label!);
      await tester.ensureVisible(command);
      await tester.tap(command);
      await tester.pumpAndSettle();
      expect(container.read(contextMenuStoreProvider).isOpen, isFalse);
    }
    expect(service.copied, ['Норагами', 'http://127.0.0.1:5150$url']);
    expect(service.opened, ['https://anilist.co/manga/37']);
    expect(service.files['cover.webp'], orderedEquals(cover));
    expect(service.images.single, orderedEquals(cover));
    expect(container.read(activeListPickerMediaIdProvider), 'm1');
    expect(openCount, 0);
    expect(adapter.seen.where((request) => request.method != 'GET'), isEmpty);
  });

  for (final id in ['copy-title', 'copy-cover-url']) {
    testWidgets('card reports failed $id and permits retry', (tester) async {
      final service = _CardPlatform()..failCopy = true;
      final previous = platformService;
      addTearDown(() => platformService = previous);
      platformService = service;
      const coverUrl = '/media-assets/m1/thumb.webp';
      await pumpCard(
        tester,
        showMenu: true,
        item: bookItem().copyWithFields(coverUrl: coverUrl),
      );
      Future<void> copy() async {
        await tester.tap(find.byType(BaseCard), buttons: kSecondaryButton);
        await tester.pumpAndSettle();
        final menu = container.read(contextMenuStoreProvider);
        final action = menu.items.singleWhere((item) => item.id == id);
        final command = find.text(action.label!);
        await tester.ensureVisible(command);
        await tester.tap(command);
        await tester.pumpAndSettle();
        expect(container.read(contextMenuStoreProvider).isOpen, isFalse);
      }

      await copy();
      expect(service.copied, isEmpty);
      expect(container.read(toastStoreProvider).single.type, ToastType.error);
      service.failCopy = false;
      await copy();
      final expected = id == 'copy-title'
          ? bookItem().title
          : 'http://127.0.0.1:5150$coverUrl';
      expect(service.copied.single, expected);
      final messages = container.read(toastStoreProvider);
      expect(messages.map((m) => m.type), [ToastType.error, ToastType.success]);
      final t = container.read(tProvider);
      expect(messages.first.title, t.toast.actionFailed);
      expect(messages.last.title, t.card.copiedToast);
      expect(openCount, 0);
      expect(adapter.seen.where((request) => request.method != 'GET'), isEmpty);
    });
  }

  testWidgets('right-click edit passes the chosen media without opening it', (
    tester,
  ) async {
    final edited = <String>[];
    await pumpCard(
      tester,
      showMenu: true,
      onEdit: (item) => edited.add(item.id),
    );
    await tester.tap(find.byType(BaseCard), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    final menu = container.read(contextMenuStoreProvider);
    final edit = menu.items.singleWhere((item) => item.id == 'edit');
    await tester.tap(find.text(edit.label!));
    await tester.pumpAndSettle();
    expect(edited, ['m1']);
    expect(openCount, 0);
    expect(container.read(contextMenuStoreProvider).isOpen, isFalse);
    expect(adapter.seen.where((request) => request.method != 'GET'), isEmpty);
  });

  testWidgets('статус-пункт подменю → onStatusChange(item, completed)', (
    tester,
  ) async {
    var commits = 0;
    final item = bookItem().copyWithFields(status: MediaStatus.inProgress);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Stack(
            children: [
              Center(
                child: BaseCard(
                  props: MediaCardProps(
                    item: item,
                    onProgressCommitted: () => commits++,
                    onStatusChange: (i, s) => statusCalls.add(s),
                  ),
                  children: const SizedBox(),
                ),
              ),
              const ContextMenu(),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byType(BaseCard), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    final state = container.read(contextMenuStoreProvider);
    final statusItem = state.items.firstWhere((i) => i.id == 'status');
    final completed = statusItem.children!.firstWhere(
      (c) => c.id == 'status-completed',
    );
    await tester.tap(find.text(statusItem.label!));
    await tester.pumpAndSettle();
    await tester.tap(find.text(completed.label!));
    // The optimistic callback is synchronous. Dio schedules the adapter and
    // the success callback on subsequent turns of the fake event loop.
    await tester.pumpAndSettle();
    expect(commits, 1);
    expect(statusCalls, [MediaStatus.completed]);
    final update = adapter.seen.singleWhere((r) => r.method == 'PUT');
    expect(update.path, '/api/media/m1/status');
    expect(update.data, {'status': MediaStatus.completed.value});
  });

  testWidgets('right-click rates and clears a title without opening it', (
    tester,
  ) async {
    await pumpCard(tester, showMenu: true);
    final card = find.byType(BaseCard);

    await tester.tap(card, buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Оценка'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10'));
    await tester.pumpAndSettle();
    expect(find.text('10'), findsOneWidget);
    expect(openCount, 0);

    await tester.tap(card, buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Оценка'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сбросить'));
    await tester.pumpAndSettle();
    expect(find.text('10'), findsNothing);
    expect(openCount, 0);
    final writes = adapter.seen.where(
      (request) => request.method == 'PUT' && request.path == '/api/media/m1',
    );
    expect(writes.first.data, containsPair('score', 10));
    expect(writes.last.data, containsPair('clearScore', true));
  });

  testWidgets('right-click hides and shows the cover on the same card', (
    tester,
  ) async {
    await pumpCard(tester, showMenu: true);
    final card = find.byType(BaseCard);
    final poster = find.byType(MediaPoster);

    await tester.tap(card, buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Скрыть обложку (Блюр)'));
    await tester.pumpAndSettle();
    expect(tester.widget<MediaPoster>(poster).blurred, isTrue);

    await tester.tap(card, buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Показать обложку'));
    await tester.pumpAndSettle();
    expect(tester.widget<MediaPoster>(poster).blurred, isFalse);
    final writes = adapter.seen.where(
      (request) =>
          request.method == 'PATCH' &&
          request.path == '/api/media/m1/cover-blur',
    );
    expect(writes.map((request) => request.data), [
      {'isCoverBlurred': true},
      {'isCoverBlurred': false},
    ]);
    expect(writes.first.contentType, Headers.jsonContentType);
  });

  testWidgets('hover reveals the blur control and tapping it shows the cover', (
    tester,
  ) async {
    await pumpCard(tester, blurred: true);
    final poster = find.byType(MediaPoster);
    final control = find.byIcon(LucideIcons.eyeOff).hitTestable();
    expect(tester.widget<MediaPoster>(poster).blurred, isTrue);
    expect(control, findsNothing);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(poster));
    await tester.pumpAndSettle();
    expect(control, findsOneWidget);
    final button = tester.getRect(find.byTooltip('Показать обложку'));
    final cover = tester.getRect(poster);
    expect(button.top - cover.top, 4);
    expect(cover.right - button.right, 4);

    await mouse.moveTo(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(control, findsNothing);
    await mouse.moveTo(tester.getCenter(poster));
    await tester.pumpAndSettle();
    await tester.tap(control);
    await tester.pumpAndSettle();

    expect(tester.widget<MediaPoster>(poster).blurred, isFalse);
    expect(control, findsNothing);
    expect(openCount, 0);
    expect(
      adapter.seen.singleWhere((request) => request.method == 'PATCH').data,
      {'isCoverBlurred': false},
    );
    await mouse.removePointer();
  });

  testWidgets('restoring source blur sends null and uses the returned state', (
    tester,
  ) async {
    await pumpCard(tester, showMenu: true);
    for (final expected in [true, false]) {
      sourceBlur = expected;
      await tester.longPress(find.byType(BaseCard));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Как у источника'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<MediaPoster>(find.byType(MediaPoster)).blurred,
        expected,
      );
      final request = adapter.seen.lastWhere((r) => r.method == 'PATCH');
      expect(request.path, '/api/media/m1/cover-blur');
      expect(request.data, {'isCoverBlurred': null});
    }
    expect(openCount, 0);
  });

  testWidgets('a missing effective blur flag leaves a hidden cover hidden', (
    tester,
  ) async {
    sourceBlur = null;
    await pumpCard(tester, showMenu: true, blurred: true);
    await tester.tap(find.byType(BaseCard), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Как у источника'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<MediaPoster>(find.byType(MediaPoster)).blurred,
      isTrue,
    );
    expect(container.read(toastStoreProvider).single.type, ToastType.error);
  });

  testWidgets('franchise restore targets the member supplying the poster', (
    tester,
  ) async {
    final group = MediaItem.fromJson({
      ...bookItem().toJson(),
      'id': 'group',
      'franchiseId': 'group',
      'isGroup': true,
      'memberCount': 3,
      'coverMediaId': 'm1',
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: Stack(
            children: [
              Center(
                child: SizedBox(
                  width: 250,
                  child: FranchiseGroupCard(
                    props: MediaCardProps(
                      item: group,
                      onOpen: (_) => openCount++,
                    ),
                  ),
                ),
              ),
              const ContextMenu(),
            ],
          ),
        ),
      ),
    );
    final card = find.byType(FranchiseGroupCard);
    final ink = find.descendant(of: card, matching: find.byType(InkWell));
    tester.widget<InkWell>(ink.first).focusNode!.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Как у источника'));
    await tester.pumpAndSettle();
    final request = adapter.seen.singleWhere((r) => r.method == 'PATCH');
    expect(request.path, '/api/media/m1/cover-blur');
    expect(request.data, {'isCoverBlurred': null});
    expect(find.byTooltip('Показать обложку'), findsOneWidget);
    expect(openCount, 0);
  });

  testWidgets('explains an older server and restores the original cover', (
    tester,
  ) async {
    legacyBlurEndpoint = true;
    await pumpCard(tester, showMenu: true);
    await tester.tap(find.byType(BaseCard), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Скрыть обложку (Блюр)'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<MediaPoster>(find.byType(MediaPoster)).blurred,
      isFalse,
    );
    expect(
      container.read(toastStoreProvider).single.description,
      'Обновите подключённый сервер Tsundoku, чтобы включить размытие обложек.',
    );
  });

  testWidgets('удаление карточки срабатывает после удержания пункта меню', (
    tester,
  ) async {
    await pumpCard(tester, showMenu: true);
    await tester.tap(find.byType(BaseCard), buttons: kSecondaryButton);
    await tester.pumpAndSettle();

    final delete = find.text('Удалить');
    await tester.tap(delete);
    expect(deleteCount, 0);
    await tester.pump(const Duration(milliseconds: 1600));
    final gesture = await tester.startGesture(tester.getCenter(delete));
    await tester.pump(const Duration(milliseconds: 1100));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(deleteCount, 1);
  });

  testWidgets(
    'ошибка удаления через контекст-меню → alert-оверлей с errorMessage',
    (tester) async {
      deleteError = Exception('boom');
      await pumpCard(tester, showMenu: true);

      await tester.tap(find.byType(BaseCard), buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      final hold = await tester.startGesture(
        tester.getCenter(find.text('Удалить')),
      );
      await tester.pump(const Duration(milliseconds: 1100));
      await hold.up();
      await tester.pumpAndSettle();
      expect(deleteCount, 1);
      expect(openCount, 0);

      // Alert-оверлей: без текста Exception — errors.unexpected.
      final texts = tester.widgetList<Text>(find.byType(Text)).toList();
      expect(
        texts.any(
          (t) => t.data != null && t.data != 'Норагами' && t.data != '8',
        ),
        isTrue,
        reason: 'alert содержит локализованное сообщение',
      );
    },
  );

  FocusNode cardFocus(WidgetTester tester) {
    final focusFinder = find
        .descendant(of: find.byType(BaseCard), matching: find.byType(Focus))
        .first;
    final innerContext = tester.element(
      find
          .descendant(of: focusFinder, matching: find.byType(GestureDetector))
          .first,
    );
    return Focus.of(innerContext);
  }

  testWidgets('card menu keys open at the edge and Escape restores focus', (
    tester,
  ) async {
    await pumpCard(tester, showMenu: true);
    final card = cardFocus(tester)..requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.f10);
    expect(container.read(contextMenuStoreProvider).isOpen, isFalse);

    for (final key in [
      LogicalKeyboardKey.f10,
      LogicalKeyboardKey.contextMenu,
    ]) {
      final shift = key == LogicalKeyboardKey.f10;
      if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(key);
      if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();

      final menu = container.read(contextMenuStoreProvider);
      expect(menu.isOpen, isTrue);
      expect(menu.items.map((item) => item.id), contains('copy-title'));
      expect(
        Offset(menu.x, menu.y),
        tester.getBottomLeft(find.byType(BaseCard)),
      );
      expect(card.hasFocus, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(container.read(contextMenuStoreProvider).isOpen, isFalse);
      expect(card.hasPrimaryFocus, isTrue);
      expect(openCount, 0);
    }

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(openCount, 1);
  });

  testWidgets('card menu shortcuts leave focused child buttons alone', (
    tester,
  ) async {
    final child = FocusNode();
    addTearDown(child.dispose);
    await pumpCard(
      tester,
      showMenu: true,
      hover: Material(
        child: TextButton(
          focusNode: child,
          onPressed: () {},
          child: const Text('Action'),
        ),
      ),
    );
    child.requestFocus();
    await tester.pumpAndSettle();
    expect(child.hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.contextMenu);
    expect(container.read(contextMenuStoreProvider).isOpen, isFalse);
  });

  testWidgets('Enter на фокусированной карточке → onOpen', (tester) async {
    await pumpCard(tester);
    cardFocus(tester).requestFocus();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(openCount, 1);
  });

  testWidgets(
    'needsReview-бейдж в правом верхнем углу не перекрывает название/автора внизу',
    (tester) async {
      final item = bookItem().copyWithFields(
        syncStatus: SyncStatus.needsReview,
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Center(
              child: SizedBox(
                width: 240,
                height: 360,
                child: BaseCard(
                  props: MediaCardProps(item: item),
                  children: const Text('Врата Штейна'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final badgeRect = tester.getRect(find.text('Уточнить'));
      final titleRect = tester.getRect(find.text('Врата Штейна'));
      final cardRect = tester.getRect(find.byType(BaseCard));
      expect(badgeRect.top, lessThan(cardRect.top + 40));
      expect(badgeRect.right, greaterThan(cardRect.center.dx));
      expect(badgeRect.bottom, lessThan(titleRect.top));
    },
  );
}
