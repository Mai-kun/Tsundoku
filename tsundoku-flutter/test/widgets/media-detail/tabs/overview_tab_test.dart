import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/types/index.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart' as i18n;
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_types.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/notes_section.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/quotes_section.dart';
import 'package:tsundoku_flutter/widgets/media-detail/tabs/overview_tab.dart';

/// Тесты `OverviewTab.svelte`: диспетчер прогресс-блока по типу, лестница
/// блоков (две колонки lg / один поток), creator-вывод.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  MediaDetail media(String type, Map<String, Object?> extra) =>
      MediaDetail.fromJson({
        'id': 'm1',
        'type': type,
        'title': 'X',
        'status': 1,
        'createdAt': '2024-01-01T00:00:00Z',
        ...extra,
      });

  Future<ProviderContainer> pumpTab(
    WidgetTester tester, {
    required MediaDetail media,
    ProgressInfo? support,
    int progressValue = 3,
    double progressPercent = 30,
  }) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // Stub-API: секции (files/linked-sources) делают запросы на монтировании.
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    dio.httpClientAdapter = _StubAdapter();
    final container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Material(
            child: SingleChildScrollView(
              child: OverviewTab(
                media: media,
                progress: overviewProgress(
                  t: i18n.translationsFor(i18n.Locale.ru),
                  media: media,
                  support: support,
                  progressValue: progressValue,
                  progressPercent: progressPercent,
                  progressError: null,
                  onStep: (_) {},
                  onCounterChange: (_) {},
                  onEdit: () {},
                  onChangeStatus: null,
                ),
                achievements: const [],
                achievementsTotal: 0,
                achievementsLoading: false,
                achievementsBusy: false,
                achievementsTruncated: false,
                unlockedAchievementNames: const {},
                onToggleAchievement: (_) async {},
                onToggleAllAchievements: () async {},
                onOpenMedia: (_) {},
                onSearch: (_) {},
                onSaveNotes: (_) async => true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    // dio/секционные таймеры (0ms) — флаш перед teardown.
    await tester.pump(const Duration(milliseconds: 10));
    return container;
  }

  testWidgets(
    'keeps an inline note draft when the empty quotes pane appears and disappears',
    (tester) async {
      final container = await pumpTab(
        tester,
        media: media('movie', {'notes': 'Original note'}),
      );
      final notes = find.byType(NotesSection);
      final editor = find.descendant(
        of: notes,
        matching: find.byType(TextField),
      );
      expect(find.byType(QuotesSection), findsOneWidget);
      final settings = container.read(uiSettingsProvider.notifier);
      settings.setQuotesNotesSideBySide(false);
      await tester.pumpAndSettle();
      expect(find.byType(QuotesSection), findsNothing);
      await tester.tap(find.text('Original note'));
      await tester.pumpAndSettle();
      await tester.enterText(editor, 'Keep this draft');

      settings.setQuotesNotesSideBySide(true);
      await tester.pumpAndSettle();
      expect(find.byType(QuotesSection), findsOneWidget);
      expect(
        tester.widget<TextField>(editor).controller?.text,
        'Keep this draft',
      );
      settings.setQuotesNotesSideBySide(false);
      await tester.pumpAndSettle();
      expect(find.byType(QuotesSection), findsNothing);
      expect(
        tester.widget<TextField>(editor).controller?.text,
        'Keep this draft',
      );
    },
  );

  testWidgets('книга: прогресс-страницы + Об издании + заметки', (
    tester,
  ) async {
    await pumpTab(
      tester,
      media: media('book', {'totalPages': 320, 'author': 'Миядзаки'}),
      support: const ProgressInfo(
        current: 40,
        total: 320,
        editable: true,
        label: 'Страницы',
      ),
      progressValue: 40,
      progressPercent: 12.5,
    );

    expect(
      tester.getTopLeft(find.text('Страницы')).dy,
      lessThan(tester.getTopLeft(find.byType(NotesSection)).dy),
    );
    expect(find.text('Страницы'), findsOneWidget);
    expect(find.text('Об издании'), findsOneWidget);
    expect(find.text('Ваши заметки и мысли'), findsOneWidget);
    expect(find.text('Автор'), findsOneWidget);
    expect(find.text('Миядзаки'), findsOneWidget);
  });

  testWidgets('movie без support: плашка статуса вместо прогресса', (
    tester,
  ) async {
    await pumpTab(
      tester,
      media: media('movie', {'durationMinutes': 136}),
      support: null,
    );

    expect(find.text('Хронометраж и статус'), findsOneWidget);
    // The title summary owns quick facts outside this tab.
    expect(find.text('136 мин.'), findsOneWidget);
  });

  testWidgets('tvshow с support: Серии + «В вашей коллекции» нет без автора', (
    tester,
  ) async {
    await pumpTab(
      tester,
      media: media('tvshow', {
        'totalEpisodesCount': 13,
        'episodeDurationMinutes': 24,
        'isAnime': true,
      }),
      support: const ProgressInfo(
        current: 3,
        total: 13,
        editable: true,
        label: 'Серии',
      ),
      progressValue: 3,
      progressPercent: 23.1,
    );

    expect(find.text('Серии'), findsOneWidget);
    // Creator: studio отсутствует → noCreator-заглушка.
    expect(find.textContaining('Информация о создателе'), findsOneWidget);
  });

  testWidgets(
    'игра без цитат показывает пустую панель только в парном режиме',
    (tester) async {
      final container = await pumpTab(
        tester,
        media: media('game', {'studio': 'Team Cherry'}),
        support: null,
        progressValue: 42,
      );

      expect(find.textContaining('Достижения не загружены'), findsOneWidget);
      expect(find.text('Разработчик'), findsOneWidget);
      expect(find.byType(DetailQuotePanel), findsOneWidget);
      container
          .read(uiSettingsProvider.notifier)
          .setQuotesNotesSideBySide(false);
      await tester.pumpAndSettle();
      expect(find.byType(DetailQuotePanel), findsNothing);
    },
  );

  testWidgets('с цитатами: QuotesSection рендерится', (tester) async {
    await pumpTab(
      tester,
      media: media('book', {
        'totalPages': 100,
        'quotesJson': jsonEncodeQuoted(),
      }),
      support: const ProgressInfo(
        current: 1,
        total: 100,
        editable: true,
        label: 'Страницы',
      ),
    );

    expect(find.byType(QuotesSection), findsOneWidget);
    expect(find.byType(NotesSection), findsOneWidget);
  });
}

String jsonEncodeQuoted() => '{"q": "x"}';

class _StubAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode([]),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
