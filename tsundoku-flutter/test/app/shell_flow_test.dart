import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/app/app.dart';
import 'package:tsundoku_flutter/app/navigation_history.dart';
import 'package:tsundoku_flutter/features/drop-reason/drop_reason_prompt.dart';
import 'package:tsundoku_flutter/features/lists/create_list_modal.dart';
import 'package:tsundoku_flutter/features/lists/list_picker.dart';
import 'package:tsundoku_flutter/features/settings/first_run_storage_modal.dart';
import 'package:tsundoku_flutter/main.dart' show AppClientLogHook, TsundokuRoot;
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/jobs_client.dart';
import 'package:tsundoku_flutter/shared/api/server_connections.dart';
import 'package:tsundoku_flutter/shared/api/server_session.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart' as i18n;
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/confirm_dialog.dart';
import 'package:tsundoku_flutter/shared/ui/context_menu_controller.dart';
import 'package:tsundoku_flutter/shared/ui/modal.dart';
import 'package:tsundoku_flutter/shared/ui/popover_menu.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';
import 'package:tsundoku_flutter/views/home_view.dart';
import 'package:tsundoku_flutter/views/media_detail_view.dart';
import 'package:tsundoku_flutter/views/server_connect_view.dart';

const _book = {
  'id': 'gesture',
  'title': 'Back navigation test',
  'type': 'book',
  'status': 1,
  'createdAt': '2026-01-01T00:00:00Z',
  'updatedAt': '2026-01-01T00:00:00Z',
};

class _NoopJobs extends JobsClientController {
  @override
  void connect() {}
}

class _OfflineConnections extends ServerConnectionsController {
  @override
  Future<void> resolveStartup({String? cliUrl, String? webOrigin}) async {}

  void showSelection() {
    state = const ServerConnectionsState(
      isInitialized: true,
      needsServerSelection: true,
    );
  }
}

class _ShellAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final data = switch (options.path) {
      '/api/media/gesture' => _book,
      // The settings controller rolls back a language edit if the PATCH
      // response is not a confirmed settings object.
      '/api/settings/unified' => options.data ?? <String, dynamic>{},
      '/api/settings/storage' => {
        'mode': 'default',
        'defaultDirectory': '/default',
        'portableDirectory': '/portable',
        'isFirstRunSetupRequired': false,
      },
      _ => <dynamic>[],
    };
    return ResponseBody.fromString(
      jsonEncode(data),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const _storage = StorageSettings(
  mode: StorageMode.defaultMode,
  defaultDirectory: r'D:\Users\Example\AppData\Tsundoku',
  portableDirectory: r'E:\Library\Portable',
  customPath: null,
  isFirstRunSetupRequired: true,
);

class _StorageApi extends TsundokuApi {
  _StorageApi(super.dio);

  int reads = 0;
  bool setupRequired = true;
  final first = Completer<StorageSettings>();

  @override
  Future<StorageSettings> getStorageSettings() async {
    if (++reads == 1) return first.future;
    if (!setupRequired) return super.getStorageSettings();
    return _storage;
  }
}

Future<ProviderContainer> _pumpShell(
  WidgetTester tester, {
  bool checkStorage = false,
}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:5150'))
    ..httpClientAdapter = _ShellAdapter();
  await tester.pumpWidget(
    TsundokuApp(
      providerOverrides: [
        apiClientProvider.overrideWithValue(
          checkStorage ? _StorageApi(dio) : TsundokuApi(dio),
        ),
        firstRunStorageEnabledProvider.overrideWithValue(checkStorage),
        jobsClientProvider.overrideWith(_NoopJobs.new),
      ],
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(
    tester.element(find.byType(HomeView)),
    listen: false,
  );
}

void main() {
  testWidgets('F17c startup and server selection share the device locale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final previous = AppClientLogHook.api;
    addTearDown(() => AppClientLogHook.api = previous);
    final connections = _OfflineConnections();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          serverConnectionsProvider.overrideWith(() => connections),
          apiClientProvider.overrideWithValue(
            TsundokuApi(Dio()..httpClientAdapter = _ShellAdapter()),
          ),
        ],
        child: const TsundokuRoot(),
      ),
    );
    await tester.pump();
    final loading = tester.element(find.byType(CircularProgressIndicator));
    expect(Localizations.localeOf(loading).languageCode, 'ru');
    connections.showSelection();
    await tester.pumpAndSettle();
    final selection = tester.element(find.byType(ServerConnectView));
    expect(Localizations.localeOf(selection).languageCode, 'ru');
    expect(
      MaterialLocalizations.of(selection).parseCompactDate('13.04.2026'),
      DateTime(2026, 4, 13),
    );
  });

  testWidgets('F01a a busy page modal consumes Back until it is removed', (
    tester,
  ) async {
    final host = GlobalKey<PageModalHostState>();
    var closeCount = 0;
    Widget subject(bool busy) => MaterialApp(
      home: PageModalHost(
        key: host,
        child: Stack(
          children: [
            TsundokuModal(
              isOpen: true,
              onClose: () => closeCount++,
              child: const Text('Editor'),
            ),
            TsundokuOverlayModal(
              isOpen: busy,
              modal: TsundokuModal(
                isOpen: busy,
                closable: false,
                onClose: () => closeCount++,
                child: const Text('Saving'),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pumpWidget(subject(true));
    await tester.pumpAndSettle();
    final context = tester.element(find.text('Saving'));
    expect(
      ModalRoute.of(context)!.popDisposition,
      RoutePopDisposition.doNotPop,
    );
    expect(host.currentState!.handleBack(), isTrue);
    expect(closeCount, 0);
    await tester.pumpWidget(subject(false));
    await tester.pumpAndSettle();
    expect(host.currentState!.handleBack(), isTrue);
    expect(closeCount, 1);
  });

  testWidgets('desktop detail uses the shell Back to return to the library', (
    tester,
  ) async {
    final container = await _pumpShell(tester);
    final labels = container.read(i18n.tProvider);
    tester
        .widget<HomeView>(find.byType(HomeView))
        .onOpen(MediaItem.fromJson(_book));
    await tester.pumpAndSettle();
    expect(find.byType(MediaDetailView), findsOneWidget);
    expect(find.text(labels.detail.backToLibrary), findsNothing);
    final history = find.byTooltip(labels.arrowsFlow.back);
    expect(history, findsOneWidget);
    await tester.tap(history);
    await tester.pumpAndSettle();
    expect(find.byType(HomeView), findsOneWidget);
    expect(container.read(navigationHistoryProvider).canGoForward, isTrue);
  });

  testWidgets('F01a nested detail overlays consume Back before the detail', (
    tester,
  ) async {
    final container = await _pumpShell(tester);
    final home = tester.widget<HomeView>(find.byType(HomeView));
    home.onOpen(MediaItem.fromJson(_book));
    await tester.pumpAndSettle();
    final actions = tester
        .widgetList<TsundokuPopoverMenu<String>>(
          find.byType(TsundokuPopoverMenu<String>),
        )
        .singleWhere((menu) => menu.id == 'detail-actions-more-gesture');
    actions.onSelect('lists');
    await tester.pumpAndSettle();
    tester.widget<ListPicker>(find.byType(ListPicker)).onCreateList!();
    await tester.pumpAndSettle();
    expect(find.byType(CreateListModal), findsOneWidget);

    final answer = container
        .read(confirmDialogProvider.notifier)
        .request(const ConfirmRequest(key: 'overlay', title: 'Confirm?'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(container.read(confirmDialogProvider).current, isNull);
    expect(await answer, isFalse);
    expect(find.byType(CreateListModal), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(CreateListModal), findsNothing);
    expect(find.byType(ListPicker), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ListPicker), findsNothing);
    expect(find.byType(MediaDetailView), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(HomeView), findsOneWidget);
  });

  testWidgets('F01a Back and Escape dismiss the anchored language menu', (
    tester,
  ) async {
    final container = await _pumpShell(tester);
    final route = ModalRoute.of(tester.element(find.byType(HomeView)))!;
    final trigger = find.byType(TsundokuPopoverMenu<i18n.Locale>);
    final menu = tester.widget<TsundokuPopoverMenu<i18n.Locale>>(trigger);
    final other = find.text(
      menu.options.firstWhere((o) => o.value != menu.selected).label,
    );
    expect(route.popDisposition, RoutePopDisposition.bubble);
    await tester.tap(trigger);
    await tester.pumpAndSettle();
    expect(other, findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(other, findsNothing);
    expect(route.popDisposition, RoutePopDisposition.bubble);

    final home = tester.widget<HomeView>(find.byType(HomeView));
    home.onOpen(MediaItem.fromJson(_book));
    await tester.pumpAndSettle();
    for (final escape in [true, false]) {
      await tester.tap(trigger);
      await tester.pumpAndSettle();
      expect(other, findsOneWidget);
      if (escape) {
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      } else {
        await tester.binding.handlePopRoute();
      }
      await tester.pumpAndSettle();
      expect(other, findsNothing);
      expect(find.byType(MediaDetailView), findsOneWidget);
      expect(container.read(navigationHistoryProvider).canGoBack, isTrue);
    }
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(HomeView), findsOneWidget);
    expect(container.read(navigationHistoryProvider).canGoForward, isTrue);
  });

  testWidgets('F01a a popover belongs to its dialog and restores focus', (
    tester,
  ) async {
    await _pumpShell(tester);
    final home = tester.element(find.byType(HomeView));
    final focus = FocusNode();
    addTearDown(focus.dispose);
    final dialog = showDialog<void>(
      context: home,
      builder: (_) => Dialog(
        child: TsundokuPopoverMenu<int>(
          id: 'nested',
          options: const [PopoverOption(value: 1, label: 'Option')],
          selected: 1,
          onSelect: (_) {},
          label: 'Choice',
          trigger: (_, _) => Focus(focusNode: focus, child: const Text('Open')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    focus.requestFocus();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Option'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Option'), findsNothing);
    expect(find.text('Open'), findsOneWidget);
    expect(focus.hasFocus, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsNothing);
    await dialog;
    expect(ModalRoute.of(home)!.popDisposition, RoutePopDisposition.bubble);
  });

  testWidgets('F01a system back leaves the underlying list picker open', (
    tester,
  ) async {
    final container = await _pumpShell(tester);
    container.read(activeListPickerMediaIdProvider.notifier).set('gesture');
    await tester.pumpAndSettle();
    tester.widget<ListPicker>(find.byType(ListPicker)).onCreateList!();
    await tester.pumpAndSettle();
    expect(find.byType(CreateListModal), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(CreateListModal), findsNothing);
    expect(find.byType(ListPicker), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ListPicker), findsNothing);
  });

  testWidgets('F01a system back closes one layer before restoring the list', (
    tester,
  ) async {
    final container = await _pumpShell(tester);
    final home = tester.widget<HomeView>(find.byType(HomeView));
    home.onOpen(MediaItem.fromJson(_book));
    await tester.pumpAndSettle();
    expect(find.byType(MediaDetailView), findsOneWidget);

    container
        .read(dropPromptStateProvider.notifier)
        .open(const DropPromptTarget(id: 'gesture', title: 'Book'));
    await tester.pumpAndSettle();
    final answer = container
        .read(confirmDialogProvider.notifier)
        .request(const ConfirmRequest(key: 'go-back', title: 'Confirm?'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(container.read(confirmDialogProvider).current, isNull);
    expect(await answer, isFalse);
    expect(container.read(dropPromptStateProvider), isNotNull);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(container.read(dropPromptStateProvider), isNull);
    expect(find.byType(MediaDetailView), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(MediaDetailView), findsNothing);
    expect(find.byType(HomeView), findsOneWidget);
    expect(container.read(navigationHistoryProvider).canGoForward, isTrue);
    final context = tester.element(find.byType(HomeView));
    expect(ModalRoute.of(context)!.popDisposition, RoutePopDisposition.bubble);
  });

  testWidgets('F18c startup retries once and reuses the reported paths', (
    tester,
  ) async {
    final container = await _pumpShell(tester, checkStorage: true);
    final api = container.read(apiClientProvider) as _StorageApi;
    api.first.completeError(StateError('simulated outage'));
    await tester.pumpAndSettle();
    expect(find.byType(HomeView), findsOneWidget);
    expect(find.byType(FirstRunStorageModal), findsNothing);
    expect(api.reads, 1);
    await tester.tap(find.byKey(const ValueKey('retry-storage-check')));
    await tester.pumpAndSettle();
    expect(find.text(_storage.defaultDirectory), findsOneWidget);
    expect(find.text(_storage.portableDirectory), findsOneWidget);
    expect(api.reads, 2);
    final context = tester.element(find.byType(FirstRunStorageModal));
    expect(
      ModalRoute.of(context)!.popDisposition,
      RoutePopDisposition.doNotPop,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(FirstRunStorageModal), findsOneWidget);
  });

  testWidgets('F18c ignores paths returned by a previous session', (
    tester,
  ) async {
    final container = await _pumpShell(tester, checkStorage: true);
    final api = container.read(apiClientProvider) as _StorageApi;
    api.setupRequired = false;
    container.read(serverSessionProvider.notifier).activate((
      profileId: 'other',
      url: 'http://127.0.0.1:5101',
      token: null,
    ));
    await tester.pumpAndSettle();
    api.first.complete(_storage);
    await tester.pumpAndSettle();
    expect(api.reads, 2);
    expect(find.byType(FirstRunStorageModal), findsNothing);
    expect(find.text(_storage.defaultDirectory), findsNothing);
  });

  testWidgets('F17c date picker uses the selected language and date order', (
    tester,
  ) async {
    final container = await _pumpShell(tester);
    final language = container.read(i18n.i18nProvider.notifier);
    final date = DateTime(2026, 4, 13);
    for (final (locale, input) in [
      (i18n.Locale.ru, '13.04.2026'),
      (i18n.Locale.en, '04/13/2026'),
    ]) {
      await language.setLocale(locale);
      await tester.pump(unifiedSyncDebounce);
      await tester.pumpAndSettle();
      expect(container.read(i18n.i18nProvider), locale);
      final result = showDatePicker(
        context: tester.element(find.byType(HomeView)),
        initialDate: date,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(DatePickerDialog));
      expect(Localizations.localeOf(context).languageCode, locale.wire);
      final labels = MaterialLocalizations.of(context);
      expect(find.text(labels.cancelButtonLabel), findsOneWidget);
      expect(labels.parseCompactDate(input), date);
      await tester.tap(find.text(labels.cancelButtonLabel));
      await tester.pumpAndSettle();
      expect(await result, isNull);
    }
    await language.setLocale(i18n.Locale.ru);
    await tester.pump(unifiedSyncDebounce);
    await tester.pumpAndSettle();
  });
}
