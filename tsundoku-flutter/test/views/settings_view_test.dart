import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/features/settings/tabs/appearance_tab.dart';
import 'package:tsundoku_flutter/features/settings/tabs/backup_tab.dart';
import 'package:tsundoku_flutter/features/settings/tabs/import_tab.dart';
import 'package:tsundoku_flutter/features/settings/tabs/reading_tab.dart';
import 'package:tsundoku_flutter/features/settings/tabs/search_tab.dart';
import 'package:tsundoku_flutter/features/settings/tabs/sources_tab.dart';
import 'package:tsundoku_flutter/features/settings/tabs/storage_tab.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/appearance.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/ui/selection_tile.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/views/settings_view.dart';

class _CapturingAdapter implements HttpClientAdapter {
  final paths = <String>[];
  bool includeProvider = false;
  Completer<ResponseBody>? offlineDatabases;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.path;
    paths.add(path);

    if (path.contains('/api/settings/sources')) {
      return ResponseBody.fromString(
        jsonEncode([
          if (includeProvider)
            {
              'id': 'anilist',
              'name': 'AniList',
              'description': 'Test provider',
              'mediaTypes': ['anime'],
              'requiresApiKey': false,
              'optionalApiKey': false,
              'isConfigured': true,
              'hasKey': false,
              'isEnabled': true,
              'isScraper': false,
              'isProxied': false,
            },
        ]),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path.contains('/api/settings/offline-databases')) {
      if (offlineDatabases case final pending?) return pending.future;
      return ResponseBody.fromString(
        jsonEncode({
          'isEnabled': false,
          'databases': [],
          'lastScannedAt': null,
          'isIndexing': false,
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path.contains('/api/settings/proxy')) {
      return ResponseBody.fromString(
        jsonEncode({
          'enabled': false,
          'proxyUrl': '',
          'hasPassword': false,
          'username': null,
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path.contains('/api/settings/category-order')) {
      return ResponseBody.fromString(
        '[]',
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path.contains('/api/settings/navigation-categories')) {
      return ResponseBody.fromString(
        '[]',
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path.contains('/api/settings/source-priority')) {
      return ResponseBody.fromString(
        '{}',
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }

    return ResponseBody.fromString(
      '{}',
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Widget _buildTestSubject({
  SettingsTab initialTab = SettingsTab.sources,
  _CapturingAdapter? adapter,
  VoidCallback? onImportCompleted,
  ValueChanged<String>? onNavigateToList,
  void Function(String sourceId, String? type)? onTestSearch,
  Widget Function(
    BuildContext context,
    SettingsTab activeTab,
    VoidCallback onImportCompleted,
    ValueChanged<String>? onNavigateToList,
    void Function(String sourceId, String? type)? onTestSearch,
  )?
  panelBuilder,
}) {
  final dio = Dio()..httpClientAdapter = adapter ?? _CapturingAdapter();

  return ProviderScope(
    overrides: [
      tProvider.overrideWithValue(translationsFor(Locale.ru)),
      apiClientProvider.overrideWithValue(TsundokuApi(dio)),
    ],
    child: MaterialApp(
      theme: buildTsundokuTheme(),
      home: Scaffold(
        body: SettingsView(
          initialTab: initialTab,
          onImportCompleted: onImportCompleted,
          onNavigateToList: onNavigateToList,
          onTestSearch: onTestSearch,
          panelBuilder: panelBuilder,
        ),
      ),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('missing proxy opens its settings without changing routing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 620);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final pending = Completer<ResponseBody>();
    final adapter = _CapturingAdapter()
      ..includeProvider = true
      ..offlineDatabases = pending;
    final proxy = translationsFor(Locale.ru).settingsModal.sources.proxy;
    await tester.pumpWidget(_buildTestSubject(adapter: adapter));
    await tester.pumpAndSettle();
    final shortcut = find.text(proxy.perSourceToggle);
    await tester.ensureVisible(shortcut);
    await tester.tap(shortcut);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    pending.complete(
      ResponseBody.fromString(
        jsonEncode({
          'totalIndexedTitles': 10,
          'offlineDirectoryPath': '/offline',
          'pendingDumps': [],
          'databases': [
            for (var index = 0; index < 10; index++)
              {
                'name': 'Fixture $index',
                'fileName': 'fixture-$index.db',
                'type': 'manga',
                'totalTitles': 1,
                'fileSizeBytes': 4096,
                'lastModified': '2026-01-01T00:00:00Z',
                'isActive': true,
              },
          ],
        }),
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Fixture 9'), findsOneWidget);
    expect(
      tester.state<SettingsViewState>(find.byType(SettingsView)).activeTab,
      SettingsTab.network,
    );
    expect(find.text(proxy.urlLabel).hitTestable(), findsOneWidget);
    expect(adapter.paths.where((p) => p.contains('/proxy/sources/')), isEmpty);
  });

  testWidgets('renders default initial tab (sources) in desktop mode', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_buildTestSubject());
    await tester.pumpAndSettle();

    final labelOffsets = <double>{};
    for (final section in [
      'Общие',
      'Источники и поиск',
      'Библиотека и данные',
      'Серверы и доступ',
      'Приложение',
    ]) {
      final label = find.descendant(
        of: find.byType(TextButton),
        matching: find.text(section),
      );
      expect(label, findsOneWidget);
      labelOffsets.add(tester.getTopLeft(label).dx);
    }
    expect(labelOffsets, hasLength(1));
    expect(find.text('Провайдеры'), findsOneWidget);
    expect(find.text('Сеть и офлайн-базы'), findsOneWidget);

    // Section content is real SourcesTab
    expect(find.byType(SourcesTab), findsOneWidget);
  });

  testWidgets('respects custom initialTab (e.g. appearance)', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _buildTestSubject(initialTab: SettingsTab.appearance),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AppearanceTab), findsOneWidget);
  });

  testWidgets('leaving a pending appearance draft requires confirmation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _buildTestSubject(initialTab: SettingsTab.appearance),
    );
    await tester.pumpAndSettle();
    final settings = tester.state<SettingsViewState>(find.byType(SettingsView));
    final scope = ProviderScope.containerOf(settings.context, listen: false);
    await tester.tap(find.textContaining('Светлая'));
    await tester.pumpAndSettle();
    final pending = scope.read(visualPreviewProvider);
    expect(pending?.brightness, ThemeMode.light);

    settings.setTab(SettingsTab.sources);
    await tester.pumpAndSettle();
    expect(find.text('Отменить изменения оформления?'), findsOneWidget);
    await tester.tap(find.text('Продолжить редактирование'));
    await tester.pumpAndSettle();
    expect(settings.activeTab, SettingsTab.appearance);
    expect(scope.read(visualPreviewProvider), same(pending));

    settings.setTab(SettingsTab.sources);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Отменить изменения'));
    await tester.pumpAndSettle();
    expect(settings.activeTab, SettingsTab.sources);
    expect(scope.read(visualPreviewProvider), isNull);
  });

  testWidgets('switching tabs updates active tab and content', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_buildTestSubject());
    await tester.pumpAndSettle();

    expect(find.byType(SourcesTab), findsOneWidget);

    await tester.tap(find.text('Поиск'));
    await tester.pump();
    final paneFade = find
        .descendant(
          of: find.byKey(const ValueKey('settings-content')),
          matching: find.byType(FadeTransition),
        )
        .first;
    expect(tester.widget<FadeTransition>(paneFade).opacity.value, 1.0);
    expect(find.byType(SearchTab), findsOneWidget);

    await tester.tap(find.text('Сеть и офлайн-базы'));
    await tester.pumpAndSettle();
    expect(find.text('Сеть и прокси'), findsOneWidget);
    expect(find.text('Официальные API'), findsNothing);

    await tester.tap(find.text('Библиотека и данные'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Копии и экспорт'));
    await tester.pumpAndSettle();

    expect(find.byType(BackupTab), findsOneWidget);
    for (final (left, right) in [
      ('Скачать JSON', 'Скачать CSV'),
      ('Экспортировать', 'Импортировать'),
    ]) {
      final leftCenter = tester.getCenter(find.text(left));
      final rightCenter = tester.getCenter(find.text(right));
      expect(leftCenter.dy, rightCenter.dy);
      expect(leftCenter.dx, lessThan(rightCenter.dx));
    }

    await tester.tap(find.text('Импорт'));
    await tester.pumpAndSettle();
    expect(find.byType(ImportTab), findsOneWidget);
    final choices = find.descendant(
      of: find.byType(ImportTab),
      matching: find.byType(SelectionTileGroup),
    );
    expect(choices, findsOneWidget);
    expect(
      find.descendant(of: choices, matching: find.byType(SelectionTile)),
      findsNWidgets(5),
    );
    final customSource = find.text('Свой файл');
    await tester.tap(customSource);
    await tester.pumpAndSettle();
    expect(find.text('По никнейму профиля'), findsNothing);
  });

  testWidgets('subtab underline slides while content switches immediately', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_buildTestSubject());
    await tester.pumpAndSettle();

    double underlineCenter() {
      final bar = find.byType(TabBar);
      final accent = TsundokuTheme.of(tester.element(bar)).roles.edge;
      final paints = find.descendant(
        of: bar,
        matching: find.byType(CustomPaint),
      );
      final lines = <Color>[];
      for (final element in paints.evaluate()) {
        final painter = element.widget as CustomPaint;
        final canvas = TestRecordingCanvas();
        final box = element.renderObject! as RenderBox;
        painter.painter?.paint(canvas, box.size);
        for (final call in canvas.invocations) {
          final invocation = call.invocation;
          if (invocation.memberName != #drawLine) continue;
          final [left as Offset, right as Offset, paint as Paint] =
              invocation.positionalArguments;
          lines.add(paint.color);
          if (paint.color.toARGB32() == accent.toARGB32()) {
            return box.localToGlobal(Offset.lerp(left, right, 0.5)!).dx;
          }
        }
      }
      fail('Expected one selection underline ($accent), found $lines');
    }

    Future<void> checkSlide(String label, Type panel) async {
      final button = find.text(label);
      final start = underlineCenter();
      final expectedDirection = (tester.getCenter(button).dx - start).sign;
      await tester.tap(button);
      await tester.pump();

      expect(find.byType(panel), findsOneWidget);
      expect(underlineCenter(), closeTo(start, 1));
      await tester.pump(const Duration(milliseconds: 60));
      final middle = underlineCenter();
      await tester.pumpAndSettle();
      final end = underlineCenter();

      expect((middle - start) * expectedDirection, greaterThan(0));
      expect((end - middle) * expectedDirection, greaterThan(0));
      expect(end, closeTo(tester.getCenter(button).dx, 1));
    }

    await checkSlide('Поиск', SearchTab);
    await tester.tap(find.text('Библиотека и данные'));
    await tester.pumpAndSettle();
    await checkSlide('Импорт', ImportTab);
    await checkSlide('Хранилище', StorageTab);

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpAndSettle();
    final import = find.text('Импорт');
    await tester.tap(import);
    await tester.pump();
    expect(find.byType(ImportTab), findsOneWidget);
    expect(underlineCenter(), closeTo(tester.getCenter(import).dx, 1));
  });

  testWidgets('network tab opens on the first frame and loads only once', (
    tester,
  ) async {
    final pending = Completer<ResponseBody>();
    final adapter = _CapturingAdapter()..offlineDatabases = pending;
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_buildTestSubject(adapter: adapter));
    await tester.pumpAndSettle();

    final requests = adapter.paths.where(
      (path) => path == '/api/settings/offline-databases',
    );
    expect(requests, isEmpty);
    await tester.tap(find.text('Сеть и офлайн-базы'));
    await tester.pump();
    expect(find.text('Сеть и прокси'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 16));
    expect(requests, hasLength(1));

    await tester.tap(find.text('Провайдеры'));
    await tester.pump();
    expect(find.text('Официальные API'), findsOneWidget);
    pending.complete(
      ResponseBody.fromString(
        '{"isEnabled":false,"databases":[],"isIndexing":false}',
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Сеть и офлайн-базы'));
    await tester.pump();
    expect(find.text('Сеть и прокси'), findsOneWidget);
    expect(requests, hasLength(1));
  });

  testWidgets('delegates to custom panelBuilder when provided', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    SettingsTab? passedTab;
    await tester.pumpWidget(
      _buildTestSubject(
        initialTab: SettingsTab.storage,
        panelBuilder: (context, activeTab, onImport, onNav, onTest) {
          passedTab = activeTab;
          return Center(child: Text('CustomPanel:${activeTab.wire}'));
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(passedTab, SettingsTab.storage);
    expect(find.text('CustomPanel:storage'), findsOneWidget);
  });

  testWidgets('mobile layout scrolls section navigation horizontally', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_buildTestSubject());
    await tester.pumpAndSettle();

    expect(find.byType(SourcesTab), findsOneWidget);
    final sections = find.byKey(const ValueKey('settings-sections'));
    final appSection = find.text('Приложение').hitTestable();
    for (var swipe = 0; swipe < 3 && appSection.evaluate().isEmpty; swipe++) {
      await tester.drag(sections, const Offset(-340, 0));
      await tester.pumpAndSettle();
    }
    await tester.tap(appSection);
    await tester.pumpAndSettle();
    expect(
      find.text('Поведение окна, подтверждения и обновления.'),
      findsOneWidget,
    );
  });

  testWidgets('clearing settings search dismisses results without navigation', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_buildTestSubject());
    await tester.pumpAndSettle();
    final search = find.byKey(const ValueKey('settings-header-search'));
    final scope = ProviderScope.containerOf(
      tester.element(search),
      listen: false,
    );
    final t = scope.read(tProvider);
    final labels = t.settingsModal.sections;
    final option = find.text(
      settingsSearchResultLabel(SettingsTab.importTab, t),
    );
    final clear = find.byTooltip(labels.clearSearch);
    final view = tester.state<SettingsViewState>(find.byType(SettingsView));
    final original = view.activeTab;
    expect(clear, findsNothing);
    await tester.enterText(search, 'Goodreads');
    await tester.pumpAndSettle();
    expect(find.byTooltip(labels.noSettingsFound), findsNothing);
    expect(option, findsOneWidget);
    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(search).controller!.text, isEmpty);
    expect(option, findsNothing);
    expect(clear, findsNothing);
    expect(view.activeTab, original);
    await tester.enterText(search, 'zzzz-unknown-setting');
    await tester.pumpAndSettle();
    expect(find.byTooltip(labels.noSettingsFound), findsOneWidget);
    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(find.byTooltip(labels.noSettingsFound), findsNothing);
    expect(clear, findsNothing);
    expect(view.activeTab, original);
  });

  testWidgets('search takes the user to the reading pace within General', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_buildTestSubject());
    await tester.pumpAndSettle();

    final search = find.widgetWithText(TextField, 'Поиск по настройкам');
    final pane = find.byKey(const ValueKey('settings-content'));
    final originalTop = tester.getTopLeft(pane);
    await tester.enterText(search, 'темп-чтёния');
    await tester.pump();
    expect(tester.getTopLeft(pane), originalTop);
    expect(find.text('Темп чтения · Общие'), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.byType(AppearanceTab), findsOneWidget);
    expect(find.byType(ReadingTab), findsOneWidget);
    expect(
      tester.state<SettingsViewState>(find.byType(SettingsView)).activeTab,
      SettingsTab.reading,
    );
  });

  testWidgets('F08c provider search opens the matching file format', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_buildTestSubject());
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('settings-header-search')),
      'Goodreads',
    );
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(
      tester.widget<ImportTab>(find.byType(ImportTab)).initialProviderId,
      'goodreads',
    );
  });

  testWidgets('franchise counting is indexed in Settings search', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_buildTestSubject());
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Поиск по настройкам'),
      'каждый экземпляр отдельно',
    );
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(
      tester.state<SettingsViewState>(find.byType(SettingsView)).activeTab,
      SettingsTab.storage,
    );
    expect(find.text('Подсчёт франшиз в статистике'), findsOneWidget);
  });

  testWidgets(
    'keeps Settings search inside its header at desktop and mobile widths',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final header = find.byKey(const ValueKey('settings-header-content'));
      final search = find.byKey(const ValueKey('settings-header-search'));
      for (final (width, inset) in [(1440.0, 24.0), (360.0, 16.0)]) {
        tester.view.physicalSize = Size(width, 900);
        await tester.pumpWidget(
          _buildTestSubject(initialTab: SettingsTab.search),
        );
        await tester.pumpAndSettle();

        final headerRect = tester.getRect(header);
        final searchRect = tester.getRect(search);
        expect(headerRect.width, lessThanOrEqualTo(920));
        expect(searchRect.right, lessThanOrEqualTo(headerRect.right - inset));
        expect(find.text('Поиск по настройкам'), findsOneWidget);
        if (width < 400) {
          expect(searchRect.left, headerRect.left + inset);
          expect(searchRect.width, width - inset * 2);
        }
      }
    },
  );

  testWidgets(
    'renders every settings panel at 360x800 without layout overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      for (final tab in SettingsTab.values) {
        await tester.pumpWidget(_buildTestSubject(initialTab: tab));
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'Tab ${tab.wire} threw an exception',
        );
      }
    },
  );

  testWidgets(
    'renders every settings panel at 1440x900 without layout overflow',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      for (final tab in SettingsTab.values) {
        await tester.pumpWidget(_buildTestSubject(initialTab: tab));
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'Tab ${tab.wire} threw an exception',
        );
      }
    },
  );

  testWidgets('constrains grouped content to maxWidth 860 at 1920x1080', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    for (final tab in [
      SettingsTab.sources,
      SettingsTab.search,
      SettingsTab.backup,
      SettingsTab.importTab,
      SettingsTab.reading,
      SettingsTab.update,
      SettingsTab.storage,
      SettingsTab.appearance,
      SettingsTab.desktop,
      SettingsTab.apiTokens,
    ]) {
      await tester.pumpWidget(_buildTestSubject(initialTab: tab));
      await tester.pumpAndSettle();
      final box = find.byWidgetPredicate(
        (w) => w is ConstrainedBox && w.constraints.maxWidth == 860,
      );
      expect(
        box,
        findsAtLeastNWidgets(1),
        reason: 'Tab ${tab.wire} should constrain content to maxWidth 860',
      );
      expect(
        tester.getSize(box.first).width,
        lessThanOrEqualTo(860.0),
        reason: 'Tab ${tab.wire} rendered wider than 860px',
      );
    }
  });
}
