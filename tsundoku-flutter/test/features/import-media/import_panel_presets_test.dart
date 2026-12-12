import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/features/import-media/import_panel.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';

class StubAdapter implements HttpClientAdapter {
  final ResponseBody Function(RequestOptions options) handler;
  StubAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => handler(options);

  @override
  void close({bool force = false}) {}
}

/// Пресеты импорта для каждого провайдера: выбор списков AniList и
/// сайтов/списков MangaLib сохраняется в settings.importPresets и
/// восстанавливается при повторном открытии панели.
void main() {
  late StubAdapter adapter;
  late ProviderContainer container;
  late TsundokuApi api;

  ResponseBody jsonBody(Object? json, [int status = 200]) =>
      ResponseBody.fromString(
        jsonEncode(json),
        status,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() {
    container.dispose();
  });

  Future<void> tapText(WidgetTester tester, String label) async {
    final finder = find.text(label).first;
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await tester.pump();
  }

  Future<UiSettingsController> prepareApi() async {
    adapter = StubAdapter((options) {
      if (options.path == '/api/settings/reading') {
        return jsonBody({'bookPageMinutes': 0, 'mangaChapterMinutes': 0});
      }
      if (options.path == '/api/settings/sources') return jsonBody([]);
      if (options.path == '/api/settings/sources/mangalib/key') {
        return jsonBody({'hasKey': false});
      }
      if (options.path == '/api/lists') return jsonBody([]);
      if (options.path.startsWith('/api/settings/unified')) {
        return jsonBody(options.data is Map ? options.data : null);
      }
      return ResponseBody.fromString('', 404);
    });
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    dio.httpClientAdapter = adapter;
    api = TsundokuApi(dio);
    container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(api)],
    );
    container.read(apiClientProvider);
    return container.read(uiSettingsProvider.notifier);
  }

  Future<void> pumpPanel(WidgetTester tester) async {
    // Панель высокая: увеличиваем поверхность, чтобы всё было на экране.
    tester.view.physicalSize = const Size(1200, 2800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ImportPanel(showCloseButton: false),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 30));
    await tester.pump(const Duration(milliseconds: 30));
  }

  testWidgets('настройки AniList сохраняются в importPresets', (tester) async {
    final ctrl = await prepareApi();

    await pumpPanel(tester);

    await tapText(tester, 'Пропускать уже существующие тайтлы');
    await tester.pump(const Duration(milliseconds: 50));

    final preset = ctrl.getImportPreset('anilist');
    expect(preset.skipDuplicates, isFalse);
    expect(preset.mode, 'profile');

    // Дебаунс синхронизации не должен висеть после теста.
    await tester.runAsync(() => ctrl.flushUnifiedSync());
  });

  testWidgets('сайты и списки MangaLib сохраняются в свой пресет', (
    tester,
  ) async {
    final ctrl = await prepareApi();

    await pumpPanel(tester);

    // Переключаемся на MangaLib.
    await tapText(tester, 'MangaLib');
    // Снимаем сайт AnimeLib (id 5).
    await tapText(tester, 'AnimeLib');
    await tester.pump(const Duration(milliseconds: 50));

    final preset = ctrl.getImportPreset('mangalib');
    expect(preset.selectedSites, contains('1'));
    expect(
      preset.selectedSites,
      isNot(contains('5')),
      reason: 'AnimeLib снят — пресет mangalib обновляется',
    );
    expect(preset.mode, 'collector');
    // Пресет anilist не задет (у каждого провайдера свой).
    expect(ctrl.getImportPreset('anilist').selectedSites, isEmpty);

    await tester.runAsync(() => ctrl.flushUnifiedSync());
  });

  testWidgets('пресет восстанавливается при повторном открытии панели', (
    tester,
  ) async {
    // Предзаполняем сохранённые пресеты (как после прошлого запуска).
    SharedPreferences.setMockInitialValues(<String, Object>{
      'tsundoku_import_presets': jsonEncode({
        'anilist': const ImportPreset(
          mode: 'profile',
          lastUsername: 'saved-reader',
          selectedLists: ['1', '4'],
          skipDuplicates: false,
        ).toJson(),
        'mangalib': const ImportPreset(
          mode: 'collector',
          lastUsername: '777',
          selectedSites: ['3'],
          includeCustomFolders: true,
        ).toJson(),
      }),
    });

    final ctrl = await prepareApi();
    // Гидратация стейта из prefs (как при старте приложения); реальный
    // dio-конвейер в fake-async живёт только внутри runAsync.
    await tester.runAsync(() => ctrl.loadPersisted());

    await pumpPanel(tester);

    // AniList: сохранённый никнейм и skipDuplicates восстановлены.
    expect(find.text('saved-reader'), findsOneWidget);
    expect(ctrl.getImportPreset('anilist').skipDuplicates, isFalse);

    // MangaLib: свой никнейм и свои сайты.
    await tapText(tester, 'MangaLib');
    await tester.pumpAndSettle();
    expect(find.text('777'), findsOneWidget);
    final preset = ctrl.getImportPreset('mangalib');
    expect(preset.selectedSites, ['3']);
    expect(preset.includeCustomFolders, isTrue);

    await tester.runAsync(() => ctrl.flushUnifiedSync());
  });
}
