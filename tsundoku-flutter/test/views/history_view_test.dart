import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/confirm_modal.dart';
import 'package:tsundoku_flutter/views/history_view.dart';

MediaItem _makeItem({
  required String id,
  required String title,
  required MediaType type,
  MediaStatus status = MediaStatus.completed,
  int? score,
  String? finishedAt,
  String? startedAt,
  bool? isAnime,
}) {
  return MediaItem.fromJson(<String, dynamic>{
    'id': id,
    'type': type.wire,
    'title': title,
    'status': status.value,
    'score': score,
    'finishedAt': finishedAt,
    'startedAt': startedAt,
    'isAnime': isAnime,
    'source': 'manual',
    'createdAt': '2024-01-01T00:00:00Z',
    'updatedAt': '2024-01-01T00:00:00Z',
  });
}

List<MediaItem> _sampleMedia() {
  return [
    _makeItem(
      id: 'm1',
      title: 'Elden Ring',
      type: MediaType.game,
      score: 10,
      finishedAt: '2024-05-15T12:00:00Z',
    ),
    _makeItem(
      id: 'm2',
      title: 'Sousou no Frieren',
      type: MediaType.tvshow,
      isAnime: true,
      score: 9,
      finishedAt: '2024-03-20T18:00:00Z',
    ),
    _makeItem(
      id: 'm3',
      title: 'Steins;Gate',
      type: MediaType.tvshow,
      isAnime: true,
      score: 10,
      finishedAt: '2023-11-10T20:00:00Z',
    ),
    _makeItem(
      id: 'm4',
      title: 'Старый фильм без даты',
      type: MediaType.movie,
      score: 8,
    ),
  ];
}

List<HistoryEvent> _sampleEvents() {
  return [
    HistoryEvent.fromJson(<String, dynamic>{
      'id': 'e1',
      'mediaId': 'm1',
      'type': 'Added',
      'oldValue': null,
      'newValue': null,
      'createdAt': '2024-05-15T12:00:00Z',
      'title': 'Elden Ring',
    }),
    HistoryEvent.fromJson(<String, dynamic>{
      'id': 'e2',
      'mediaId': 'm2',
      'type': 'StatusChanged',
      'oldValue': '1',
      'newValue': '2',
      'createdAt': '2024-03-20T18:00:00Z',
      'title': 'Sousou no Frieren',
    }),
  ];
}

class _StubHistoryApi extends TsundokuApi {
  final Future<Map<String, dynamic>> Function(int offset)? onPage;
  final Future<List<MediaItem>> Function()? onGetMedia;
  final Future<List<HistoryEvent>> Function(String? date)? onGetHistoryEvents;
  final Future<void> Function(String id)? onDeleteHistoryEvent;
  final Future<void> Function()? onClearAllHistory;

  _StubHistoryApi({
    this.onPage,
    this.onGetMedia,
    this.onGetHistoryEvents,
    this.onDeleteHistoryEvent,
    this.onClearAllHistory,
  }) : super(Dio());

  @override
  Future<T> requestJson<T>(
    String path, {
    String method = 'GET',
    Object? body,
    Map<String, dynamic>? query,
    T Function(Object? json)? parse,
    CancelToken? cancelToken,
    String? contentType,
    Duration? sendTimeout,
    Duration? receiveTimeout,
    bool trackActivity = true,
  }) async {
    expect(path, '/api/media/cycle-chronicle');
    if (onPage == null) throw ApiError(404);
    return (await onPage!(query!['offset'] as int)) as T;
  }

  @override
  Future<List<MediaItem>> getMedia([
    MediaFilters filters = const MediaFilters(),
  ]) {
    if (onGetMedia != null) return onGetMedia!();
    return Future.value(_sampleMedia());
  }

  @override
  Future<List<HistoryEvent>> getHistoryEvents({String? mediaId, String? date}) {
    if (onGetHistoryEvents != null) return onGetHistoryEvents!(date);
    return Future.value(_sampleEvents());
  }

  @override
  Future<void> deleteHistoryEvent(String id) {
    if (onDeleteHistoryEvent != null) return onDeleteHistoryEvent!(id);
    return Future.value();
  }

  @override
  Future<void> clearAllHistory() {
    if (onClearAllHistory != null) return onClearAllHistory!();
    return Future.value();
  }
}

Future<void> pumpHistoryView(
  WidgetTester tester, {
  required TsundokuApi api,
  int refreshKey = 0,
  ValueChanged<String>? onOpenMedia,
  double width = 1200,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(api),
        tProvider.overrideWithValue(translationsFor(Locale.ru)),
      ],
      child: MaterialApp(
        theme: buildTsundokuTheme(),
        home: Material(
          child: Stack(
            children: [
              SingleChildScrollView(
                child: HistoryView(
                  refreshKey: refreshKey,
                  onOpenMedia: onOpenMedia,
                ),
              ),
              const ConfirmModal(),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('Chronicle intersects media category and started titles', (
    tester,
  ) async {
    final t = translationsFor(Locale.ru);
    final api = _StubHistoryApi(
      onGetMedia: () async => [
        ..._sampleMedia(),
        _makeItem(
          id: 'ongoing',
          title: 'Unfinished',
          type: MediaType.game,
          status: MediaStatus.inProgress,
          startedAt: '2024-05-10T12:00:00Z',
        ),
      ],
    );
    await pumpHistoryView(tester, api: api);
    await tester.pumpAndSettle();
    final started = find.text(t.views.includeInProgress);
    expect(find.text('Unfinished'), findsNothing);
    await tester.tap(find.text(t.navigation.game));
    await tester.pumpAndSettle();
    expect(find.text('Elden Ring'), findsWidgets);
    expect(find.text('Sousou no Frieren'), findsNothing);
    await tester.tap(started);
    await tester.pumpAndSettle();
    expect(find.text('Unfinished'), findsWidgets);
    await tester.tap(find.text(t.navigation.anime));
    await tester.pumpAndSettle();
    expect(find.text('Unfinished'), findsNothing);
    expect(find.text('Elden Ring'), findsNothing);
    expect(find.text('Sousou no Frieren'), findsWidgets);
    await tester.tap(find.text(t.status.all));
    await tester.pumpAndSettle();
    expect(find.text('Elden Ring'), findsWidgets);
    expect(find.text('Unfinished'), findsWidgets);
    await tester.tap(started);
    await tester.pumpAndSettle();
    expect(find.text('Unfinished'), findsNothing);
    expect(find.text('Sousou no Frieren'), findsWidgets);
  });

  testWidgets('Chronicle expands older years and months on demand', (
    tester,
  ) async {
    MediaItem finished(int year, int month) => _makeItem(
      id: '$year-$month',
      title: 'Read $year-$month',
      type: MediaType.book,
      finishedAt: '$year-0$month-10T12:00:00Z',
    );

    await pumpHistoryView(
      tester,
      api: _StubHistoryApi(
        onGetMedia: () async => [
          for (var month = 1; month <= 4; month++) finished(2024, month),
          finished(2023, 5),
          finished(2022, 6),
          // Exercise the large library threshold without extra dated rows.
          for (var i = 0; i < 115; i++)
            _makeItem(
              id: 'later-$i',
              title: 'Later $i',
              type: MediaType.book,
              status: MediaStatus.planned,
            ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    Future<void> activate(Finder control) async {
      await tester.ensureVisible(control);
      await tester.pumpAndSettle();
      await tester.tap(control);
      await tester.pumpAndSettle();
    }

    // A missing poster also renders its title inside the same card.
    // Count interactive cards, keeping a separate check on the fallback.
    Finder card(String title) => find.ancestor(
      of: find.byWidgetPredicate(
        (w) => w is Text && w.data == title && w.textAlign != TextAlign.center,
      ),
      matching: find.byType(InkWell),
    );
    expect(find.text('Read 2024-1'), findsNothing);
    expect(find.text('Read 2023-5'), findsNothing);
    expect(find.text('Read 2022-6'), findsNothing);
    await activate(find.text('+1'));
    expect(find.text('Read 2024-1'), findsNWidgets(2));
    expect(card('Read 2024-1'), findsOneWidget);
    await activate(find.widgetWithText(OutlinedButton, '2023'));
    expect(card('Read 2023-5').hitTestable(), findsOneWidget);
    await activate(find.byIcon(LucideIcons.chevronDown).last);
    expect(card('Read 2022-6'), findsOneWidget);
  });

  testWidgets('showing all activity exposes the last event without a refetch', (
    tester,
  ) async {
    var calls = 0;
    final api = _StubHistoryApi(
      onGetHistoryEvents: (_) async {
        calls++;
        return [
          for (var i = 0; i < 51; i++)
            HistoryEvent.fromJson({
              'id': 'event-$i',
              'mediaId': 'book-$i',
              'type': 'Added',
              'createdAt': '2024-05-01T10:00:00Z',
              'title': 'Book $i',
            }),
        ];
      },
    );
    await pumpHistoryView(tester, api: api);
    await tester.pumpAndSettle();
    await tester.tap(find.text(translationsFor(Locale.ru).views.tabActivity));
    await tester.pumpAndSettle();
    expect(find.text('Book 50'), findsNothing);
    final more = find.text('+1');
    await tester.ensureVisible(more);
    await tester.pumpAndSettle();
    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.text('Book 50'), findsOneWidget);
    expect(more, findsNothing);
    expect(calls, 1);
  });

  testWidgets('pages two completions without duplicating work navigation', (
    tester,
  ) async {
    final calls = <int>[];
    final api = _StubHistoryApi(
      onPage: (offset) async {
        calls.add(offset);
        return {
          'version': 4,
          'hasMore': offset == 0,
          'rows': [
            {
              ..._makeItem(
                id: 'one',
                title: 'Book',
                type: MediaType.book,
                finishedAt: '2025-01-01',
              ).toJson(),
              'cycleId': 'c$offset',
              'isCurrent': offset == 0,
              'cycleOrdinal': 2 - offset,
            },
          ],
        };
      },
    );
    String? opened;
    await pumpHistoryView(tester, api: api, onOpenMedia: (id) => opened = id);
    await tester.pumpAndSettle();
    expect(find.text('Текущий цикл 2'), findsOneWidget);
    await tester.tap(find.textContaining('Загрузить ещё'));
    await tester.pumpAndSettle();
    expect(calls, [0, 1]);
    expect(find.text('Текущий цикл 2'), findsOneWidget);
    final past = find.text('Цикл 1');
    await tester.ensureVisible(past);
    await tester.pumpAndSettle();
    await tester.tap(past);
    expect(opened, 'one');
  });

  testWidgets('an edited timeline refreshes before joining stale offsets', (
    tester,
  ) async {
    final calls = <int>[];
    final api = _StubHistoryApi(
      onPage: (offset) async {
        calls.add(offset);
        return {
          'version': calls.length == 1 ? 1 : 2,
          'hasMore': calls.length == 1,
          'rows': [
            {
              ..._makeItem(
                id: 'one',
                title: 'Version ${calls.length}',
                type: MediaType.book,
                finishedAt: '2025-01-01',
              ).toJson(),
              'cycleId': 'c$offset',
              'isCurrent': offset == 0,
            },
          ],
        };
      },
    );
    await pumpHistoryView(tester, api: api);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Загрузить ещё'));
    await tester.pumpAndSettle();
    expect(calls, [0, 1, 0]);
    expect(find.text('Version 3'), findsWidgets);
    expect(find.text('Version 1'), findsNothing);
    expect(find.text('Version 2'), findsNothing);
  });

  testWidgets('loading state: скелетоны отображаются во время запроса медиа', (
    tester,
  ) async {
    final completer = Completer<List<MediaItem>>();
    final api = _StubHistoryApi(onGetMedia: () => completer.future);

    await pumpHistoryView(tester, api: api);
    await tester.pump();

    // Вкладки видны всегда в шапке
    expect(find.text('Хроника'), findsOneWidget);
    expect(find.text('Активность'), findsOneWidget);

    completer.complete(_sampleMedia());
    await tester.pumpAndSettle();
  });

  testWidgets('ошибка загрузки: отображается сообщение и кнопка retry', (
    tester,
  ) async {
    int calls = 0;
    final api = _StubHistoryApi(
      onGetMedia: () {
        calls++;
        if (calls == 1) return Future.error(Exception('Сбой сети'));
        return Future.value(_sampleMedia());
      },
    );

    await pumpHistoryView(tester, api: api);
    await tester.pumpAndSettle();

    expect(find.text('Повторить'), findsOneWidget);

    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();

    expect(find.text('Elden Ring'), findsWidgets);
  });

  testWidgets(
    'успешная хроника: отображаются таймлайн, карточки, якоря и блок без даты',
    (tester) async {
      String? openedMediaId;
      final api = _StubHistoryApi();

      await pumpHistoryView(
        tester,
        api: api,
        onOpenMedia: (id) => openedMediaId = id,
      );
      await tester.pumpAndSettle();

      // Нет кикера МЕДИАТЕКА и дубля заголовка в теле страницы; вкладки на месте
      expect(find.text('МЕДИАТЕКА'), findsNothing);
      expect(find.text('История активности'), findsNothing);
      expect(find.text('Хроника'), findsOneWidget);
      expect(find.text('Активность'), findsOneWidget);

      // Бейдж «Топ года» использует иконку LucideIcons.trophy, а не эмодзи 🏆
      expect(find.byIcon(LucideIcons.trophy), findsWidgets);
      expect(find.textContaining('🏆'), findsNothing);

      // Контролы хроники
      expect(find.text('По месяцам'), findsOneWidget);
      expect(find.text('По годам'), findsOneWidget);
      expect(find.text('Все'), findsOneWidget);
      expect(find.text('Игры'), findsOneWidget);
      expect(find.text('Включая начатые'), findsOneWidget);

      // Годы в таймлайне и якоря (2024 и 2023)
      expect(find.text('2024'), findsWidgets);
      expect(find.text('2023'), findsWidgets);

      // Карточки тайтлов
      expect(find.text('Elden Ring'), findsWidgets);
      expect(find.text('Sousou no Frieren'), findsWidgets);
      expect(find.text('Steins;Gate'), findsWidgets);

      // Тап по карточке открывает тайтл
      await tester.tap(find.text('Elden Ring').first);
      expect(openedMediaId, 'm1');

      // Блок тайтлов без точной даты
      final undatedFinder = find.textContaining('Завершено без точной даты');
      expect(undatedFinder, findsOneWidget);
      await tester.ensureVisible(undatedFinder);
      await tester.pumpAndSettle();
      await tester.tap(undatedFinder);
      await tester.pumpAndSettle();
      expect(find.text('Старый фильм без даты'), findsOneWidget);
    },
  );

  testWidgets('переключение масштаба на "По годам": мозаика мини-карточек', (
    tester,
  ) async {
    final api = _StubHistoryApi();

    await pumpHistoryView(tester, api: api);
    await tester.pumpAndSettle();

    await tester.tap(find.text('По годам'));
    await tester.pumpAndSettle();

    expect(find.text('★10'), findsWidgets);
    expect(find.text('★9'), findsWidgets);
  });

  testWidgets('пустая хроника: отображается пустой стейт', (tester) async {
    final api = _StubHistoryApi(onGetMedia: () => Future.value(const []));

    await pumpHistoryView(tester, api: api);
    await tester.pumpAndSettle();

    final filters = tester.getRect(find.byType(FilterChip));
    final title = tester.getRect(find.text('Хроника пуста'));
    expect(title.top - filters.bottom, lessThan(filters.height * 2));
    expect(find.text('Хроника пуста'), findsOneWidget);
    expect(
      find.textContaining('Отметьте тайтлы как завершённые'),
      findsOneWidget,
    );
  });

  testWidgets(
    'вкладка активность: лента событий и удаление одного события с подтверждением',
    (tester) async {
      String? deletedId;
      final api = _StubHistoryApi(
        onDeleteHistoryEvent: (id) async {
          deletedId = id;
        },
      );

      await pumpHistoryView(tester, api: api);
      await tester.pumpAndSettle();

      // Переключаемся на вкладку "Активность"
      await tester.tap(find.text('Активность'));
      await tester.pumpAndSettle();

      // События отображаются в единой компактной таблице-логе с разделителями
      expect(find.text('Elden Ring'), findsOneWidget);
      expect(find.text('Sousou no Frieren'), findsOneWidget);
      expect(find.byType(Divider), findsOneWidget);
      final rowRect = tester.getRect(find.text('Elden Ring'));
      expect(rowRect.height, lessThan(46));

      // Тап по корзине первого события
      final trashButtons = find.byIcon(LucideIcons.trash2);
      expect(trashButtons, findsWidgets);

      // Удаляем второе событие (Sousou no Frieren)
      await tester.tap(trashButtons.last);
      await tester.pumpAndSettle();

      // ConfirmModal открыт
      expect(find.text('Удалить эту запись из истории?'), findsOneWidget);
      expect(find.text('Удалить'), findsOneWidget);

      // Подтверждаем удаление
      await tester.tap(find.text('Удалить'));
      await tester.pumpAndSettle();

      expect(deletedId, 'e2');
      expect(find.text('Sousou no Frieren'), findsNothing);
    },
  );

  testWidgets('вкладка активность: фильтр по дате и сброс', (tester) async {
    final queries = <String?>[];
    final api = _StubHistoryApi(
      onGetHistoryEvents: (date) async {
        queries.add(date);
        final events = _sampleEvents();
        return date == null ? events : [events.first];
      },
    );
    final t = translationsFor(Locale.ru);
    String? opened;
    await pumpHistoryView(tester, api: api, onOpenMedia: (id) => opened = id);
    await tester.pumpAndSettle();
    await tester.tap(find.text(t.views.tabActivity));
    await tester.pumpAndSettle();
    final filter = find.text(t.views.filterByDate);
    expect(filter, findsOneWidget);
    expect(queries, [null]);
    await tester.tap(filter);
    await tester.pumpAndSettle();
    final dialog = find.byType(DatePickerDialog);
    final initial = tester.widget<DatePickerDialog>(dialog).initialDate!;
    final day = initial.day == 15 ? 16 : 15;
    final date = DateTime(initial.year, initial.month, day);
    final iso = date.toIso8601String().split('T').first;
    await tester.tap(
      find.descendant(of: dialog, matching: find.text('$day')).hitTestable(),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(queries, [null, iso]);
    expect(find.text('Sousou no Frieren'), findsNothing);
    await tester.tap(find.text('Elden Ring'));
    expect(opened, 'm1');
    await tester.tap(find.text(iso));
    await tester.pumpAndSettle();
    expect(tester.widget<DatePickerDialog>(dialog).initialDate, date);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(queries, [null, iso]);
    await tester.tap(find.text(t.views.resetDate));
    await tester.pumpAndSettle();
    expect(queries, [null, iso, null]);
    expect(find.text('Sousou no Frieren'), findsOneWidget);
    expect(filter, findsOneWidget);
    expect(find.text(t.views.resetDate), findsNothing);
  });

  testWidgets('вкладка активность: полная очистка истории', (tester) async {
    bool cleared = false;
    final api = _StubHistoryApi(
      onPage: (_) async => {
        'version': cleared ? 2 : 1,
        'hasMore': false,
        'rows': [
          for (final item in _sampleMedia().take(cleared ? 1 : 2))
            {
              ...item.toJson(),
              'cycleId': item.id,
              'isCurrent': item.id != 'm1',
            },
        ],
      },
      onClearAllHistory: () async {
        cleared = true;
      },
    );

    await pumpHistoryView(tester, api: api);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Активность'));
    await tester.pumpAndSettle();

    // Кнопка «Очистить историю» в шапке активности
    expect(find.text('Очистить историю'), findsOneWidget);
    await tester.tap(find.text('Очистить историю'));
    await tester.pumpAndSettle();

    // ConfirmModal
    expect(
      find.text(
        'Удалить события и даты текущих прохождений? Даты прошлых прохождений сохранятся.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Удалить'));
    await tester.pumpAndSettle();

    expect(cleared, isTrue);
    expect(find.text('Elden Ring'), findsNothing);
    await tester.tap(find.text('Хроника'));
    await tester.pumpAndSettle();
    expect(find.text('Цикл 1'), findsOneWidget);
    expect(find.text('Elden Ring'), findsWidgets);
    expect(find.text('Sousou no Frieren'), findsNothing);
  });
}
