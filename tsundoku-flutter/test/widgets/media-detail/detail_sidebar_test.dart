import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/entities/media/model/detailed_score.dart';
import 'package:tsundoku_flutter/features/calendar/calendar_schedule_cache.dart';
import 'package:tsundoku_flutter/features/drop-reason/drop_reason_prompt.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/index.dart';
import 'package:tsundoku_flutter/shared/ui/button.dart';
import 'package:tsundoku_flutter/shared/ui/media_cover_placeholder.dart';
import 'package:tsundoku_flutter/shared/ui/modal.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';
import 'package:tsundoku_flutter/widgets/media-detail/cover_manager_modal.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_page_layout.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_sidebar.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_types.dart';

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

/// Тесты `DetailSidebar.svelte`: панели/история, статус-меню (колбек
/// родителя), рейтинг-поповер, критерии-черновик, drop-плашка → prompt,
/// сохранённая детальная оценка, auto-refresh полный цикл, spec-строки.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  MediaDetail media(Map<String, Object?> extra) => MediaDetail.fromJson({
    'id': 'm1',
    'type': 'manga',
    'title': 'Frieren',
    'status': 1,
    'createdAt': '2024-01-01T00:00:00Z',
    'startedAt': '2024-01-05T00:00:00Z',
    ...extra,
  });

  final recorder = <String, Object?>{};

  Future<(ProviderContainer, StubAdapter)> pumpSidebar(
    WidgetTester tester, {
    required MediaDetail media,
    int? scoreValue,
    bool ratingOpen = false,
    bool refreshBusy = false,
    double? sidebarWidth,
    double? phoneWidth,
    List<SpecRow> specRows = const <SpecRow>[],
    ResponseBody Function(RequestOptions options)? handler,
  }) async {
    recorder.clear();
    tester.view.physicalSize = Size(phoneWidth ?? 1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    final adapter = StubAdapter(
      handler ??
          (options) => jsonBody(<String, Object?>{
            'id': 'm1',
            'type': 'manga',
            'title': 'Frieren',
            'status': 1,
            'createdAt': '2024-01-01T00:00:00Z',
          }),
    );
    dio.httpClientAdapter = adapter;
    final container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
    );
    addTearDown(container.dispose);

    var currentMedia = media;
    final sidebarWidget = StatefulBuilder(
      builder: (context, setState) => DetailSidebar(
        media: currentMedia,
        statusOptions: const [
          MediaStatus.planned,
          MediaStatus.inProgress,
          MediaStatus.completed,
          MediaStatus.dropped,
        ],
        statusBusy: false,
        onChangeStatus: (status) async => recorder['status'] = status,
        statusError: null,
        scoreValue: scoreValue,
        ratingOpen: ratingOpen,
        onRatingOpen: () => recorder['ratingOpen'] = true,
        onRatingClose: () {},
        onRatingHide: () => recorder['ratingHidden'] = true,
        onSetScore: (score) async => recorder['score'] = score,
        onClearScore: () => recorder['cleared'] = true,
        formatDate: (v) => v ?? '—',
        watchedOnInput: media.watchedOn ?? '',
        onWatchedOnInput: (value) => recorder['watchedOnInput'] = value,
        onWatchedOnDirty: () {},
        onSaveWatchedOn: () async => recorder['watchedOnSaved'] = true,
        onSelectPlatform: (value) async => recorder['playLocation'] = value,
        refreshBusy: refreshBusy,
        syncStep: refreshBusy ? 'Syncing' : null,
        refreshError: null,
        onRefreshMetadata: () async {},
        fillMissingBusy: false,
        onFillMissing: () => recorder['fillMissing'] = true,
        onRelink: () => recorder['relink'] = true,
        onStartEdit: () {},
        deleteBusy: false,
        deleteError: null,
        onDelete: () async => recorder['deleted'] = true,
        specRows: specRows,
        onAutoRefreshed: (m) => recorder['refreshed'] = m,
        onMediaUpdated: (m) => setState(() => currentMedia = m),
      ),
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: Material(
            child: phoneWidth == null
                ? SingleChildScrollView(
                    child: sidebarWidth != null
                        ? Align(
                            alignment: Alignment.topLeft,
                            child: SizedBox(
                              width: sidebarWidth,
                              child: sidebarWidget,
                            ),
                          )
                        : sidebarWidget,
                  )
                : MediaQuery(
                    data: MediaQueryData(
                      size: Size(phoneWidth, 900),
                      textScaler: const TextScaler.linear(2),
                    ),
                    child: DetailPageLayout(
                      padding: const EdgeInsets.all(16),
                      header: const SizedBox(height: 48),
                      sidebar: sidebarWidget,
                      content: const SizedBox.shrink(),
                    ),
                  ),
          ),
        ),
      ),
    );
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    return (container, adapter);
  }

  Future<void> openMore(WidgetTester tester) async {
    final more = find.byKey(const ValueKey('detail-actions-more'));
    await tester.ensureVisible(more);
    await tester.pumpAndSettle();
    await tester.tap(more);
    await tester.pumpAndSettle();
  }

  testWidgets('poster only reveals its control on hover or focus', (
    tester,
  ) async {
    await pumpSidebar(tester, media: media({}), sidebarWidth: 320);
    final poster = find.byKey(const ValueKey('detail-poster'));
    final bounds = tester.getRect(poster);
    final control = find.text('Обложки');
    expect(control.hitTestable(), findsNothing);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: bounds.bottomRight + const Offset(8, 8));
    await mouse.moveTo(bounds.center);
    await tester.pumpAndSettle();
    expect(control.hitTestable(), findsOneWidget);
    expect(tester.getRect(poster), bounds);
    await mouse.moveTo(bounds.bottomRight + const Offset(8, 8));
    await tester.pumpAndSettle();
    expect(control.hitTestable(), findsNothing);
    Focus.of(tester.element(control)).requestFocus();
    await tester.pumpAndSettle();
    expect(control.hitTestable(), findsOneWidget);
    expect(tester.getRect(poster), bounds);
    await mouse.removePointer();
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  for (final width in [320.0, 390.0]) {
    testWidgets('stacked title and rating at 200% text and $width', (
      tester,
    ) async {
      await pumpSidebar(
        tester,
        phoneWidth: width,
        media: media({
          'detailedScoreJson': jsonEncode({'story': 10, 'visuals': 8}),
          'score': 9,
        }),
      );
      expect(tester.takeException(), isNull);
      final cover = tester.getRect(
        find.ancestor(
          of: find.byType(MediaCoverPlaceholder),
          matching: find.byType(AspectRatio),
        ),
      );
      final action = tester.getRect(find.text('Обложки'));
      final title = tester.getRect(find.text('Frieren'));
      expect(cover.size, const Size(96, 144));
      expect(action.left, greaterThan(cover.right));
      expect(action.right, lessThanOrEqualTo(width));
      expect(title.top, greaterThanOrEqualTo(cover.bottom));
      expect(title.top, greaterThanOrEqualTo(action.bottom));
      expect(title.bottom, lessThan(600));
      expect(
        tester.getSize(find.text('10')).height,
        tester.getSize(find.text('8')).height,
      );
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }

  testWidgets('панели: заголовки, история (started/ended), статус-триггер', (
    tester,
  ) async {
    await pumpSidebar(tester, media: media({}));

    expect(find.text('Ваша история'), findsOneWidget);
    expect(find.text('Действия'), findsOneWidget);
    expect(find.text('Характеристики'), findsOneWidget);
    expect(find.text('Начало'), findsOneWidget); // startedLabel
    expect(find.text('Редактировать'), findsOneWidget);
    expect(find.text('Обновить метаданные'), findsOneWidget);
    expect(find.text('Дополнить данные…'), findsOneWidget);
    await openMore(tester);
    expect(find.text('Обновить метаданные'), findsOneWidget);
    expect(find.text('Дополнить данные…'), findsOneWidget);
  });

  testWidgets(
    'busy refresh keeps feedback visible and prevents a second request',
    (tester) async {
      await pumpSidebar(
        tester,
        media: media({}),
        sidebarWidth: 320,
        refreshBusy: true,
      );
      expect(find.text('Syncing'), findsOneWidget);
      await openMore(tester);
      for (final name in ['Обновить метаданные', 'Дополнить данные…']) {
        final action = find.widgetWithText(TsundokuButton, name);
        expect(tester.widget<TsundokuButton>(action).onPressed, isNull);
      }
      expect(find.text('В списки'), findsOneWidget);
    },
  );

  testWidgets('место прохождения предлагает подходящий магазин', (
    tester,
  ) async {
    await pumpSidebar(
      tester,
      media: media({'type': 'game'}),
      sidebarWidth: 320,
    );

    expect(find.text('Место прохождения'), findsOneWidget);
    final field = find.byType(TextField);
    await tester.ensureVisible(field);
    await tester.enterText(field, 'epic');
    await tester.pumpAndSettle();

    expect(find.text('Steam'), findsNothing);
    await tester.tap(find.text('Epic Games Store'));
    await tester.pumpAndSettle();

    expect(recorder['playLocation'], 'Epic Games Store');
  });

  testWidgets('место прохождения сохраняет введённое вручную значение', (
    tester,
  ) async {
    await pumpSidebar(
      tester,
      media: media({'type': 'game', 'userPlatform': 'PC'}),
      sidebarWidth: 320,
    );

    expect(find.text('PC'), findsOneWidget);
    final field = find.byType(TextField);
    await tester.ensureVisible(field);
    await tester.enterText(field, '  Steam Family  ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(recorder['playLocation'], 'Steam Family');
  });

  testWidgets('статус-меню: выбор completed → onChangeStatus(completed)', (
    tester,
  ) async {
    await pumpSidebar(tester, media: media({}));

    expect(find.text('В процессе'), findsOneWidget);
    await tester.tap(find.text('В процессе'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text('Завершено').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    // Запрос делает родитель (statusController); сайдбар только колбек.
    expect(recorder['status'], MediaStatus.completed);
  });

  testWidgets('F01a Back dismisses rating without selecting a score', (
    tester,
  ) async {
    await pumpSidebar(tester, media: media({}), ratingOpen: true);
    expect(find.text('Оценить'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(recorder['ratingHidden'], isTrue);
    expect(recorder['score'], isNull);
    expect(find.text('Оценить'), findsNothing);
  });

  void expectBalancedScores(WidgetTester tester) {
    Rect cell(int n) =>
        tester.getRect(find.byKey(ValueKey('personal-rating-$n')));
    expect(cell(6).top, greaterThan(cell(1).bottom));
    for (var n = 1; n <= 5; n++) {
      expect(cell(n).top, cell(1).top);
      expect(cell(n + 5).top, cell(6).top);
      expect(cell(n).center.dx, cell(n + 5).center.dx);
      if (n > 1) expect(cell(n).left, greaterThan(cell(n - 1).right));
    }
  }

  testWidgets('рейтинг: сетка 1..10 → onSetScore(7) + hide', (tester) async {
    await pumpSidebar(tester, media: media({}), ratingOpen: true);

    expect(find.text('Оценить'), findsOneWidget); // rateButton
    expectBalancedScores(tester);
    await tester.tap(find.text('7'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    expect(recorder['score'], 7);
    expect(recorder['ratingHidden'], isTrue);
  });

  testWidgets('критерии: expand → оси manga рендерятся + черновик средняя', (
    tester,
  ) async {
    await pumpSidebar(tester, media: media({}), ratingOpen: true);

    await tester.ensureVisible(find.text('По критериям'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('По критериям'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // Оси manga: сюжет/визуал/персонажи/звук/динамика.
    expect(find.text('Сюжет'), findsOneWidget);
    expect(find.text('Рисовка'), findsOneWidget);
    final popup = tester.getRect(find.byKey(const ValueKey('rating-surface')));
    expect(popup.top, greaterThanOrEqualTo(0));
    expect(popup.bottom, lessThanOrEqualTo(tester.view.physicalSize.height));
    final lastSlider = find.byType(Slider).last;
    await tester.ensureVisible(lastSlider);
    await tester.pumpAndSettle();
    expect(lastSlider.hitTestable(), findsOneWidget);
    // Слайдеры по умолчанию 5, но draft пуст → средняя не показана.
    expect(find.textContaining('★'), findsNothing);
  });

  testWidgets('dropped: плашка причины → open dropPromptState', (tester) async {
    final (container, _) = await pumpSidebar(
      tester,
      media: media({
        'status': 4,
        'dropReason': 'boring',
        'dropNotes': 'meh',
        'cycleToken': 'attempt-two',
      }),
    );

    expect(find.textContaining('Причина:'), findsOneWidget);
    expect(find.textContaining('meh'), findsOneWidget);

    final reason = find.textContaining('Причина:');
    expect(
      find.ancestor(of: reason, matching: find.bySubtype<OutlinedButton>()),
      findsOneWidget,
    );
    await tester.tap(reason);
    await tester.pump();
    final target = container.read(dropPromptStateProvider);
    expect(target, isNotNull);
    expect(target!.id, 'm1');
    expect(target.dropReason, 'boring');
    expect(target.dropNotes, 'meh');
    expect(target.cycleToken, 'attempt-two');
  });

  testWidgets('детальная оценка сохранена: панель с осями-барами', (
    tester,
  ) async {
    final json = jsonEncode(<String, int>{'story': 8, 'visuals': 6});
    await pumpSidebar(
      tester,
      media: media({'detailedScoreJson': json, 'score': 7}),
    );

    expect(find.text('Детальная оценка'), findsOneWidget);
    // Значения осей 1-в-1 с parse.
    final map = parseDetailedScore(json);
    expect(map['story'], 8);
    expect(find.text('8'), findsOneWidget);
  });

  testWidgets('auto-refresh (ongoing): POST → onAutoRefreshed + тост', (
    tester,
  ) async {
    await pumpSidebar(
      tester,
      media: media({
        'nextAutoRefreshAt': '2024-06-01T00:00:00Z',
        'autoRefreshIntervalDays': 3,
      }),
      handler: (options) {
        if (options.uri.path.contains('/auto-refresh')) {
          return jsonBody(<String, Object?>{
            'id': 'm1',
            'type': 'manga',
            'title': 'Frieren',
            'status': 1,
            'createdAt': '2024-01-01T00:00:00Z',
            'nextAutoRefreshAt': '2024-06-04T00:00:00Z',
          });
        }
        return jsonBody(<String, Object?>{
          'id': 'm1',
          'type': 'manga',
          'title': 'Frieren',
          'status': 1,
          'createdAt': '2024-01-01T00:00:00Z',
        });
      },
    );

    await openMore(tester);
    expect(find.text('Проверить обновления'), findsOneWidget);
    await tester.ensureVisible(find.text('Проверить обновления'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Проверить обновления'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect((recorder['refreshed'] as MediaDetail?), isNotNull);
    // Интервал в истории.
    expect(find.textContaining('раз в 3'), findsOneWidget);
  });

  testWidgets('games hide legacy update-check schedules and actions', (
    tester,
  ) async {
    await pumpSidebar(
      tester,
      media: media({
        'type': 'game',
        'title': 'Portal',
        'releaseStatus': 'RELEASING',
        'nextAutoRefreshAt': '2026-12-17T00:00:00Z',
        'autoRefreshIntervalDays': 10,
      }),
    );

    expect(find.text('Автообновление'), findsNothing);
    await openMore(tester);
    expect(find.text('Проверить обновления'), findsNothing);
    expect(find.text('Настроить автообновление'), findsNothing);
    expect(find.textContaining('раз в 10'), findsNothing);
  });

  testWidgets(
    'interval menu saves a fixed cadence, disables it and restores default',
    (tester) async {
      final (container, adapter) = await pumpSidebar(
        tester,
        sidebarWidth: 320,
        media: media({
          'nextAutoRefreshAt': '2026-12-18T00:00:00Z',
          'autoRefreshIntervalDays': 7,
        }),
        handler: (options) {
          final body = options.data as Map<String, dynamic>;
          final days = body['intervalDays'] as int?;
          return jsonBody(
            media({
              'autoRefreshOverrideDays': days,
              'autoRefreshIntervalDays': days ?? 7,
              'nextAutoRefreshAt': days == 0 ? null : '2026-12-18T00:00:00Z',
            }).toJson(),
          );
        },
      );
      final initialCache = container.read(calendarScheduleCacheProvider);
      final history = find.text('Автообновление');
      await tester.ensureVisible(history);
      await tester.tap(history);
      await tester.pumpAndSettle();
      for (final option in [
        'По умолчанию',
        'Раз в 1 дн.',
        'Раз в 3 дн.',
        'Раз в 7 дн.',
        'Раз в 10 дн.',
        'Отключено',
      ]) {
        expect(find.text(option), findsOneWidget);
      }

      await tester.tap(find.text('Раз в 3 дн.'));
      await tester.pumpAndSettle();
      expect(find.text('Раз в 3 дн.'), findsOneWidget);
      expect(
        container.read(calendarScheduleCacheProvider),
        isNot(same(initialCache)),
      );

      expect(find.text('Настроить автообновление'), findsNothing);
      await tester.ensureVisible(history);
      await tester.tap(history);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Отключено'));
      await tester.pumpAndSettle();
      expect(find.text('Отключено'), findsOneWidget);
      await openMore(tester);
      expect(find.text('Проверить обновления'), findsOneWidget);
      await tester.tapAt(const Offset(2, 2));
      await tester.pumpAndSettle();

      await tester.ensureVisible(history);
      await tester.tap(history);
      await tester.pumpAndSettle();
      await tester.tap(find.text('По умолчанию'));
      await tester.pumpAndSettle();
      expect(find.text('раз в 7 дн.'), findsOneWidget);
      expect(adapter.seen.map((req) => req.method), everyElement('PUT'));
      expect(
        adapter.seen.map((req) => req.uri.path),
        everyElement('/api/media/m1/auto-refresh'),
      );
      expect(adapter.seen.map((req) => req.data), [
        {'intervalDays': 3},
        {'intervalDays': 0},
        {'intervalDays': null},
      ]);
    },
  );

  testWidgets('hold-to-delete: кнопка в панели, тап-холд гейтится deleteBusy', (
    tester,
  ) async {
    await pumpSidebar(tester, media: media({}));

    expect(find.byIcon(LucideIcons.trash2), findsOneWidget);
    // Полный цикл удержания — в hold_to_delete_test; здесь — присутствие.
  });

  testWidgets('spec-строки: href-ссылка, badges, importSource-префикс', (
    tester,
  ) async {
    await pumpSidebar(
      tester,
      media: media({}),
      specRows: const [
        SpecRow(
          label: 'Источник',
          value: 'anilist.net',
          href: 'https://anilist.co/m1',
        ),
        SpecRow(label: 'Формат', value: 'MANGA', badges: ['MANGA', 'LONG']),
        SpecRow(label: 'Путь', value: 'media/m1', importSource: 'offline'),
      ],
    );

    expect(find.text('anilist.net'), findsOneWidget);
    final hrefMouseRegion = tester.widget<MouseRegion>(
      find
          .ancestor(
            of: find.text('anilist.net'),
            matching: find.byType(MouseRegion),
          )
          .first,
    );
    expect(hrefMouseRegion.cursor, SystemMouseCursors.click);
    expect(find.text('MANGA'), findsOneWidget);
    expect(find.text('LONG'), findsOneWidget);
    expect(find.textContaining('offline'), findsOneWidget);
  });

  testWidgets(
    'характеристики: локализованные жанры без типов медиа и названий',
    (tester) async {
      await pumpSidebar(
        tester,
        media: media({
          'genres': ['Аниме', 'Фэнтези', 'Драма', 'Book'],
          'altTitles': ['Sousou no Frieren', '葬送のフリーレン'],
        }),
      );

      expect(find.text('Жанры'), findsOneWidget);
      expect(find.text('Фэнтези'), findsOneWidget);
      expect(find.text('Драма'), findsOneWidget);
      expect(find.text('Аниме'), findsNothing);
      expect(find.text('Book'), findsNothing);
      expect(find.textContaining('Sousou no Frieren'), findsNothing);
      expect(find.textContaining('葬送のフリーレン'), findsNothing);
    },
  );

  testWidgets('reading format keeps a custom value editable inline', (
    tester,
  ) async {
    await pumpSidebar(
      tester,
      media: media({'type': 'book', 'watchedOn': 'Daisy'}),
      sidebarWidth: DetailPageLayout.sidebarWidth,
    );
    final field = find.byType(TsundokuTextField);
    final input = tester.widget<TsundokuTextField>(field);
    expect(input.controller!.text, 'Daisy');
    expect(input.borderColor, Colors.transparent);
    expect(input.backgroundColor, Colors.transparent);
    expect(
      tester.getCenter(field).dy,
      closeTo(tester.getCenter(find.text('Формат чтения')).dy, 1),
    );
    await tester.ensureVisible(field);
    await tester.showKeyboard(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(find.text('Печатная'), findsOneWidget);
    expect(recorder['watchedOnSaved'], isNull);

    await tester.enterText(find.byType(TextField), 'Braille');
    final selection = input.controller!.selection;
    tester.view.physicalSize = const Size(220, 900);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TsundokuTextField>(field).controller,
      input.controller,
    );
    expect(input.focusNode!.hasFocus, isTrue);
    expect(input.controller!.selection, selection);
    expect(input.controller!.text, 'Braille');
    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(recorder['watchedOnInput'], 'Braille');
    expect(recorder['watchedOnSaved'], isTrue);
    expect(input.focusNode!.hasFocus, isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('reading format disclosure opens without saving an unset value', (
    tester,
  ) async {
    await pumpSidebar(tester, media: media({'type': 'book'}), phoneWidth: 390);
    final trigger = find.byTooltip('Формат чтения');
    await tester.ensureVisible(trigger);
    await tester.pumpAndSettle();
    expect(tester.getSize(trigger).shortestSide, greaterThanOrEqualTo(48));
    final input = tester.widget<TsundokuTextField>(
      find.byType(TsundokuTextField),
    );
    expect(input.placeholder, '—');
    await tester.tap(trigger);
    await tester.pumpAndSettle();
    expect(find.text('Электронная'), findsOneWidget);
    expect(find.text('Печатная'), findsOneWidget);
    expect(find.text('Аудиокнига'), findsOneWidget);
    expect(recorder['watchedOnSaved'], isNull);
    await tester.tap(find.text('Печатная'));
    await tester.pumpAndSettle();
    expect(recorder['watchedOnInput'], 'Печатная');
    expect(recorder['watchedOnSaved'], isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets(
    'voice/reading combobox открывает список при вводе текста и фильтрует опции',
    (tester) async {
      await pumpSidebar(tester, media: media({'type': 'book'}));

      final field = find.byType(TextField);
      expect(field, findsOneWidget);
      await tester.ensureVisible(field);
      await tester.pump();

      await tester.enterText(field, 'Аудио');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Аудиокнига'), findsOneWidget);
      await tester.tap(find.text('Аудиокнига'));
      await tester.pump();
      expect(recorder['watchedOnSaved'], isTrue);
    },
  );

  testWidgets(
    'phone favorite has its own touch target and leaves selection open',
    (tester) async {
      await pumpSidebar(
        tester,
        media: media({'type': 'book'}),
        phoneWidth: 390,
      );
      final field = find.byType(TextField);
      await tester.ensureVisible(field);
      await tester.pumpAndSettle();
      await tester.enterText(field, 'Аудио');
      await tester.pumpAndSettle();
      final action = find.widgetWithIcon(IconButton, LucideIcons.star);
      final size = tester.getSize(action);
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(recorder['watchedOnSaved'], isNot(true));
      expect(find.text('Аудиокнига'), findsOneWidget);
      expect(find.byTooltip('Убрать из избранного'), findsOneWidget);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Добавить в избранное'), findsOneWidget);
      expect(recorder['watchedOnSaved'], isNot(true));
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets(
    'rating remains stationary on hover and uses the shared action control',
    (tester) async {
      await pumpSidebar(tester, media: media({'score': 9}), scoreValue: 9);
      await tester.pumpAndSettle();

      final scoreButton = find.ancestor(
        of: find.text('9'),
        matching: find.byType(TsundokuButton),
      );
      expect(scoreButton, findsOneWidget);
      final scoreBounds = tester.getRect(find.text('9'));

      final gesture = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        pointer: 11,
      );
      await gesture.addPointer(location: tester.getCenter(find.text('9')));
      addTearDown(gesture.removePointer);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 30));

      expect(tester.getRect(find.text('9')), scoreBounds);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('rating grid keeps a touch target and the selected score', (
    tester,
  ) async {
    await pumpSidebar(
      tester,
      media: media({'score': 9}),
      scoreValue: 9,
      sidebarWidth: 320,
      ratingOpen: true,
    );
    expectBalancedScores(tester);
    final seven = find.ancestor(
      of: find.text('7'),
      matching: find.byType(TsundokuButton),
    );
    expect(seven, findsOneWidget);
    expect(tester.getSize(seven).shortestSide, greaterThanOrEqualTo(48));
    expect(
      find.ancestor(
        of: find.text('9'),
        matching: find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.selected == true,
        ),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('7'));
    await tester.pump();
    expect(recorder['score'], 7);
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets(
    'кнопка удаления в панели сбрасывает прогресс наполнения при отжатии и действия используют TsundokuButton',
    (tester) async {
      await pumpSidebar(tester, media: media({}));
      await tester.pumpAndSettle();

      expect(
        find.ancestor(
          of: find.text('Редактировать'),
          matching: find.byType(TsundokuButton),
        ),
        findsOneWidget,
      );

      final deleteFinder = find.text('Удалить');
      await tester.ensureVisible(deleteFinder);
      await tester.pump();

      final gesture = await tester.startGesture(tester.getCenter(deleteFinder));
      await tester.pump(const Duration(milliseconds: 450));

      final deleteButton = tester.widget<TsundokuButton>(
        find.ancestor(
          of: find.text('Удаление…'),
          matching: find.byType(TsundokuButton),
        ),
      );
      expect(deleteButton.holdProgress, greaterThan(0.2));

      await gesture.up();
      await tester.pump(const Duration(milliseconds: 350));

      final resetButton = tester.widget<TsundokuButton>(
        find.ancestor(
          of: find.text('Удалить'),
          matching: find.byType(TsundokuButton),
        ),
      );
      expect(resetButton.holdProgress, 0.0);
      expect(recorder['deleted'], isNull);
    },
  );

  testWidgets(
    'модалка обложек из 320px сайдбара открывается в полноэкранном overlay без сжатия',
    (tester) async {
      await pumpSidebar(
        tester,
        sidebarWidth: 320,
        media: media({
          'covers': [
            {
              'id': 'c1',
              'thumbUrl': '/media-assets/m1/covers/c1/thumb.webp',
              'originalUrl': '/media-assets/m1/covers/c1/original.webp',
              'source': 'AniList',
              'addedAt': '2024-01-02T00:00:00Z',
            },
          ],
        }),
      );

      // Сам DetailSidebar зажат в 320px колонке.
      expect(tester.getSize(find.byType(DetailSidebar)).width, 320.0);

      await tester.tap(find.text('Обложки'));
      await tester.pump();
      await tester.pump();

      expect(find.byType(CoverManagerModal), findsOneWidget);
      expect(find.text('Управление обложками'), findsOneWidget);

      // Оверлей модалки занимает весь viewport (1440x900), а панель шире 320px сайдбара.
      final modalRect = tester.getRect(find.byType(TsundokuModal));
      expect(modalRect, const Rect.fromLTWH(0, 0, 1440, 900));

      final dialogSize = tester.getSize(
        find
            .ancestor(
              of: find.text('Управление обложками'),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(dialogSize.width, 1024.0);

      // Закрытие убирает модалку из overlay.
      await tester.tap(find.byIcon(LucideIcons.x));
      await tester.pump();
      await tester.pump();

      expect(find.byType(CoverManagerModal), findsNothing);
    },
  );
}
