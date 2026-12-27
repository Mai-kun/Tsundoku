import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/features/settings/tabs/appearance_tab.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/ui/popover_menu.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';

Widget _buildSubject({TsundokuApi? api}) {
  return ProviderScope(
    overrides: [if (api != null) apiClientProvider.overrideWithValue(api)],
    child: MaterialApp(
      theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
      home: const Scaffold(body: AppearanceTab()),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'AppearanceTab renders language buttons, icon cards and accent preview',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(_buildSubject());
      await tester.pumpAndSettle();

      expect(find.text('Внешний вид'), findsOneWidget);
      expect(find.text('Язык интерфейса'), findsOneWidget);
      expect(find.text('Русский'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);

      expect(find.text('Иконка приложения'), findsOneWidget);
      expect(find.text('Основная (Tsundoku)'), findsOneWidget);
      expect(find.text('Альтернативная'), findsOneWidget);

      expect(find.text('Акцентный цвет'), findsOneWidget);
      expect(find.text('Графит'), findsOneWidget);
      expect(find.text('Catppuccin'), findsOneWidget);
      expect(find.byKey(const ValueKey('appearance-apply')), findsOneWidget);
      expect(find.textContaining('киберпанк'), findsNothing);
      expect(find.text('СКОРО'), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('AppearanceTab switches language to English and changes text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject());
    await tester.pumpAndSettle();

    // Tap English
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    // Verify header switched to English
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Interface Language'), findsOneWidget);
    expect(find.text('App Icon'), findsOneWidget);
    expect(find.text('Default (Tsundoku)'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets(
    'Android explains desktop icon scope before selection in both languages',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(_buildSubject());
      await tester.pumpAndSettle();

      expect(find.text('Иконка окна на компьютере'), findsOneWidget);
      final scope = find.textContaining('на Android останется прежним');
      expect(scope, findsOneWidget);
      expect(
        tester.getBottomLeft(scope).dy,
        lessThan(tester.getTopLeft(find.text('Основная (Tsundoku)')).dy),
      );
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(find.text('Desktop window icon'), findsOneWidget);
      expect(find.textContaining('Android app icon stays'), findsOneWidget);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppearanceTab)),
      );
      await tester.tap(find.text('Alternative'));
      await tester.pumpAndSettle();
      expect(container.read(uiSettingsProvider).appIcon, 'alt');
      await tester.tap(find.text('Default (Tsundoku)'));
      await tester.pumpAndSettle();
      expect(container.read(uiSettingsProvider).appIcon, 'default');
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('AppearanceTab toggles app icon', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_buildSubject());
    await tester.pumpAndSettle();

    // Tap alternative icon
    await tester.tap(find.text('Альтернативная'));
    await tester.pumpAndSettle();

    final element = tester.element(find.byType(AppearanceTab));
    final container = ProviderScope.containerOf(element);
    expect(container.read(uiSettingsProvider).appIcon, 'alt');

    // Tap default icon
    await tester.tap(find.text('Основная (Tsundoku)'));
    await tester.pumpAndSettle();
    expect(container.read(uiSettingsProvider).appIcon, 'default');
  });

  testWidgets('AppearanceTab selects side-by-side quotes and notes', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildSubject());
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TsundokuSelect<bool>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Друг под другом'));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AppearanceTab)),
    );
    expect(container.read(uiSettingsProvider).quotesNotesSideBySide, isFalse);
    await tester.tap(find.byType(TsundokuSelect<bool>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('В два столбца (рядом)'));
    await tester.pumpAndSettle();
    expect(container.read(uiSettingsProvider).quotesNotesSideBySide, isTrue);
    expect(find.text('В два столбца (рядом)'), findsOneWidget);
  });

  testWidgets('Cover blur picker groups sources and saves preset selections', (
    tester,
  ) async {
    final requests = <RequestOptions>[];
    final dio = Dio(BaseOptions(baseUrl: 'http://127.0.0.1:5000'));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          requests.add(request);
          handler.resolve(
            Response<Object?>(
              requestOptions: request,
              statusCode: 200,
              data: request.path == '/api/settings/sources'
                  ? [
                      for (final (id, name, types) in [
                        ('rawg', 'RAWG Video Games Database', ['game']),
                        ('offline', 'Offline Database', ['anime']),
                        ('offline:anime', 'Offline Anime', ['anime']),
                        ('sociallib', 'SocialLib', ['anime', 'manga', 'book']),
                        ('kitsu', 'Kitsu', ['anime', 'manga', 'book']),
                        ('anilist', 'AniList', ['anime', 'manga', 'book']),
                      ])
                        {
                          'id': id,
                          'name': name,
                          'mediaTypes': types,
                          'description': '',
                          'requiresApiKey': false,
                          'optionalApiKey': false,
                          'isConfigured': true,
                          'hasKey': false,
                          'isEnabled': true,
                          'isScraper': false,
                        },
                    ]
                  : {
                      'blurredCoverSources': [
                        'hentailib',
                        'offline',
                        'sociallib',
                      ],
                    },
            ),
          );
        },
      ),
    );
    await tester.binding.setSurfaceSize(const Size(1440, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_buildSubject(api: TsundokuApi(dio)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Выбрать источники'));
    await tester.pumpAndSettle();
    final dialog = find.byType(Dialog);
    final close = find.descendant(
      of: dialog,
      matching: find.byTooltip('Закрыть'),
    );
    Finder inDialog(String text) =>
        find.descendant(of: dialog, matching: find.text(text));
    bool checked(String id) => tester
        .firstWidget<Semantics>(
          find.descendant(
            of: find.byKey(ValueKey('cover-blur-source-$id')),
            matching: find.byType(Semantics),
          ),
        )
        .properties
        .checked!;

    expect(inDialog('Скрывать обложки для источников'), findsOneWidget);
    expect(close, findsOneWidget);
    expect(inDialog('Lib-платформы'), findsOneWidget);
    expect(inDialog('Аниме и манга'), findsOneWidget);
    expect(inDialog('Кино, игры и книги'), findsOneWidget);
    expect(inDialog('Kitsu'), findsOneWidget);
    expect(inDialog('AniList'), findsOneWidget);
    expect(
      tester.getTopLeft(inDialog('Kitsu')).dy,
      lessThan(tester.getTopLeft(inDialog('Кино, игры и книги')).dy),
    );
    expect(inDialog('RAWG'), findsOneWidget);
    expect(inDialog('RAWG Video Games Database'), findsNothing);
    expect(inDialog('Offline Database'), findsNothing);
    expect(inDialog('Offline Anime'), findsNothing);
    expect(inDialog('SocialLib'), findsNothing);
    final panel = find.byKey(const ValueKey('cover-blur-source-picker'));
    expect(tester.getSize(panel).width, 520);
    expect(
      tester.getTopLeft(inDialog('AnimeLib')).dy,
      tester.getTopLeft(inDialog('HentaiLib')).dy,
    );
    expect(checked('hentailib'), isTrue);
    final chosen = find.byKey(const ValueKey('cover-blur-source-hentailib'));
    final surface = tester.firstWidget<Material>(
      find.descendant(of: chosen, matching: find.byType(Material)),
    );
    final roles = TsundokuTheme.of(tester.element(chosen)).roles;
    expect(surface.color, roles.selected);
    expect((surface.shape! as RoundedRectangleBorder).side, BorderSide.none);
    expect(inDialog('Выбрано: 1'), findsOneWidget);

    await tester.tap(inDialog('MangaLib'));
    await tester.pumpAndSettle();
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(requests.where((request) => request.method == 'PUT'), isEmpty);
    await tester.tap(find.text('Выбрать источники'));
    await tester.pumpAndSettle();
    expect(checked('mangalib'), isFalse);

    await tester.tap(inDialog('Сбросить все'));
    await tester.pumpAndSettle();
    expect(checked('hentailib'), isFalse);
    expect(inDialog('Выбрано: 0'), findsOneWidget);
    expect(inDialog('Сбросить все'), findsNothing);
    await tester.tap(inDialog('MangaLib'));
    await tester.tap(inDialog('Выбрать 18+ (HentaiLib, SlashLib)'));
    await tester.pumpAndSettle();
    expect(checked('hentailib'), isTrue);
    expect(checked('slashlib'), isTrue);
    expect(checked('mangalib'), isTrue);
    expect(inDialog('Выбрано: 3'), findsOneWidget);
    await tester.tap(inDialog('RAWG'));
    await tester.pumpAndSettle();

    await tester.binding.setSurfaceSize(const Size(380, 540));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(inDialog('AnimeLib')).dy,
      tester.getTopLeft(inDialog('HentaiLib')).dy,
    );
    expect(
      tester.getTopLeft(inDialog('MangaLib')).dy,
      greaterThan(tester.getTopLeft(inDialog('HentaiLib')).dy),
    );
    expect(inDialog('Выбрано: 4'), findsOneWidget);
    await tester.tap(inDialog('Сохранить'));
    await tester.pumpAndSettle();

    final write = requests.singleWhere((request) => request.method == 'PUT');
    expect(write.path, '/api/settings');
    expect(write.data, {
      'blurredCoverSources': [
        'hentailib',
        'mangalib',
        'offline',
        'rawg',
        'slashlib',
        'sociallib',
      ],
    });
  });
}
