import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/features/calendar/calendar_schedule_cache.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/dtos.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/media_cover_placeholder.dart';
import 'package:tsundoku_flutter/shared/ui/popover_menu.dart';
import 'package:tsundoku_flutter/views/calendar_view.dart';
import 'package:tsundoku_flutter/widgets/layout/toast_container.dart';

BacklogDeadlineDto _sampleDeadline() {
  final now = DateTime.now();
  final deadlineDate = DateFormat('yyyy-MM-dd')
      .format(now.add(const Duration(days: 5)));
  return BacklogDeadlineDto(
    mediaId: 'm-backlog-1',
    title: 'Sousou no Frieren S2',
    type: 'tvshow',
    coverUrl: null,
    kind: CalendarEventKind.airDate,
    deadlineDate: deadlineDate,
    daysLeft: 5,
    episodeNumber: 12,
    seasonNumber: 2,
    behindCount: 3,
    blockerTitle: null,
    blockerProgress: null,
    blockerTotalCount: null,
  );
}

CalendarScheduleDto _sampleSchedule([DateTime? date]) {
  final now = date ?? DateTime.now();
  final todayStr = DateFormat('yyyy-MM-dd').format(now);
  final tomorrowStr = DateFormat('yyyy-MM-dd')
      .format(now.add(const Duration(days: 1)));

  return CalendarScheduleDto(
    from: todayStr,
    to: tomorrowStr,
    days: [
      CalendarDayDto(
        date: todayStr,
        items: [
          CalendarItemDto(
            mediaId: 'item-1',
            title: 'Dandadan',
            type: 'tvshow',
            coverUrl: null,
            currentProgress: 5,
            totalCount: 12,
            kind: CalendarEventKind.airDate,
            details: 'Серия 6',
            episodeNumber: 6,
            seasonNumber: 1,
            isAnime: true,
          ),
          CalendarItemDto(
            mediaId: 'item-2',
            title: 'Elden Ring DLC',
            type: 'game',
            coverUrl: null,
            currentProgress: 0,
            totalCount: 1,
            kind: CalendarEventKind.release,
            details: 'Запуск дополнения',
            episodeNumber: null,
            seasonNumber: null,
            isAnime: false,
          ),
          CalendarItemDto(
            mediaId: 'item-auto-1',
            title: 'One Piece',
            type: 'tvshow',
            coverUrl: null,
            currentProgress: 1100,
            totalCount: null,
            kind: CalendarEventKind.autoRefresh,
            details: 'Автопроверка',
            episodeNumber: null,
            seasonNumber: null,
            isAnime: true,
          ),
        ],
      ),
      CalendarDayDto(
        date: tomorrowStr,
        items: [
          CalendarItemDto(
            mediaId: 'item-3',
            title: 'Chainsaw Man Reze Arc',
            type: 'movie',
            coverUrl: null,
            currentProgress: 0,
            totalCount: 1,
            kind: CalendarEventKind.release,
            details: 'Премьера',
            episodeNumber: null,
            seasonNumber: null,
            isAnime: true,
          ),
        ],
      ),
    ],
  );
}

class _StubCalendarApi extends TsundokuApi {
  final Future<CalendarScheduleDto> Function(String? from, String? to)?
  onGetCalendar;
  final Future<List<BacklogDeadlineDto>> Function()? onGetBacklogDeadlines;
  final Future<MediaDetail> Function(String mediaId)? onTriggerAutoRefresh;
  final Future<Uint8List> Function()? onExportCalendarIcs;

  _StubCalendarApi({
    this.onGetCalendar,
    this.onGetBacklogDeadlines,
    this.onTriggerAutoRefresh,
    this.onExportCalendarIcs,
  }) : super(Dio());

  @override
  Future<CalendarScheduleDto> getCalendar({
    String? from,
    String? to,
    CancelToken? cancelToken,
  }) {
    if (onGetCalendar != null) return onGetCalendar!(from, to);
    return Future.value(_sampleSchedule());
  }

  @override
  Future<List<BacklogDeadlineDto>> getBacklogDeadlines({
    CancelToken? cancelToken,
  }) {
    if (onGetBacklogDeadlines != null) return onGetBacklogDeadlines!();
    return Future.value([_sampleDeadline()]);
  }

  @override
  Future<MediaDetail> triggerAutoRefresh(String mediaId) {
    if (onTriggerAutoRefresh != null) return onTriggerAutoRefresh!(mediaId);
    return Future.value(
      MediaDetail.fromJson(<String, dynamic>{
        'id': mediaId,
        'title': 'Refreshed Item',
        'type': 'tvshow',
        'status': 1,
        'source': 'manual',
        'createdAt': '2024-01-01T00:00:00Z',
        'updatedAt': '2024-01-01T00:00:00Z',
      }),
    );
  }

  @override
  Future<Uint8List> exportCalendarIcs() {
    if (onExportCalendarIcs != null) return onExportCalendarIcs!();
    return Future.value(Uint8List.fromList([1, 2, 3]));
  }
}

Future<void> _pumpCalendarView(
  WidgetTester tester, {
  TsundokuApi? api,
  ValueChanged<String>? onOpenMedia,
  double width = 1200,
  double height = 900,
  DateTime? now,
  bool active = true,
  int refreshKey = 0,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(api ?? _StubCalendarApi()),
        tProvider.overrideWithValue(translationsFor(Locale.ru)),
      ],
      child: MaterialApp(
        theme: buildTsundokuTheme(),
        home: Material(
          child: Stack(
            children: [
              CalendarView(
                active: active,
                refreshKey: refreshKey,
                onOpenMedia: onOpenMedia,
                now: now,
              ),
              const ToastContainer(),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('phone calendar keeps scaled event rows and dates readable', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pumpCalendarView(tester, width: 320, height: 800);
    expect(tester.takeException(), isNull);
    expect(find.text('One Piece'), findsWidgets);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('hidden revisions refresh deadlines once and ignore late data', (
    tester,
  ) async {
    final old = Completer<List<BacklogDeadlineDto>>();
    var calls = 0;
    var schedules = 0;
    final api = _StubCalendarApi(
      onGetCalendar: (_, _) async {
        schedules++;
        return _sampleSchedule();
      },
      onGetBacklogDeadlines: () {
        calls++;
        if (calls == 1) return old.future;
        return Future.value(<BacklogDeadlineDto>[]);
      },
    );
    Future<void> show(bool active, int revision) => _pumpCalendarView(
      tester,
      api: api,
      active: active,
      refreshKey: revision,
    );
    await show(true, 0);
    await show(false, 1);
    await show(false, 2);
    expect(calls, 1);
    expect(schedules, 1);
    await show(true, 2);
    expect(calls, 2);
    expect(schedules, 2);
    old.complete([_sampleDeadline()]);
    await tester.pumpAndSettle();
    expect(find.text('Sousou no Frieren S2'), findsNothing);
    await show(false, 2);
    await show(true, 2);
    expect(calls, 2);
  });

  testWidgets('returning after progress clears a previously loaded deadline', (
    tester,
  ) async {
    var calls = 0;
    final api = _StubCalendarApi(
      onGetBacklogDeadlines: () async =>
          ++calls == 1 ? [_sampleDeadline()] : <BacklogDeadlineDto>[],
    );
    await _pumpCalendarView(tester, api: api);
    expect(find.text('Sousou no Frieren S2'), findsOneWidget);
    await _pumpCalendarView(tester, api: api, active: false, refreshKey: 1);
    expect(calls, 1);
    await _pumpCalendarView(tester, api: api, refreshKey: 1);
    expect(calls, 2);
    expect(find.text('Sousou no Frieren S2'), findsNothing);
  });

  testWidgets('failed deadlines retry independently of the visible schedule', (
    tester,
  ) async {
    var calls = 0;
    var schedules = 0;
    final api = _StubCalendarApi(
      onGetCalendar: (_, _) async {
        schedules++;
        return _sampleSchedule();
      },
      onGetBacklogDeadlines: () async {
        if (++calls == 1) throw StateError('offline');
        return [_sampleDeadline()];
      },
    );
    await _pumpCalendarView(tester, api: api);
    final t = translationsFor(Locale.ru);
    expect(find.text(t.calendarFlow.deadlinesFailed), findsOneWidget);
    expect(find.text('Dandadan'), findsOneWidget);
    await tester.tap(find.text(t.common.retry));
    await tester.pumpAndSettle();
    expect(find.text(t.calendarFlow.deadlinesFailed), findsNothing);
    expect(find.text('Sousou no Frieren S2'), findsOneWidget);
    expect(calls, 2);
    expect(schedules, 1);
  });

  testWidgets('reloads a mounted calendar after its schedule is invalidated', (
    tester,
  ) async {
    var checksEnabled = true;
    final sample = _sampleSchedule();
    final api = _StubCalendarApi(
      onGetCalendar: (_, _) async {
        return CalendarScheduleDto(
          from: sample.from,
          to: sample.to,
          days: [
            for (final day in sample.days)
              CalendarDayDto(
                date: day.date,
                items: [
                  for (final item in day.items)
                    if (checksEnabled ||
                        item.kind != CalendarEventKind.autoRefresh)
                      item,
                ],
              ),
          ],
        );
      },
    );
    await _pumpCalendarView(tester, api: api);
    expect(find.text('One Piece'), findsOneWidget);
    expect(find.text('Elden Ring DLC'), findsOneWidget);

    checksEnabled = false;
    ProviderScope.containerOf(tester.element(find.byType(CalendarView)))
        .invalidate(calendarScheduleCacheProvider);
    await tester.pumpAndSettle();
    expect(find.text('One Piece'), findsNothing);
    expect(find.text('Elden Ring DLC'), findsOneWidget);
  });

  testWidgets(
    'renders backlog deadlines section and calls onOpenMedia on tap',
    (tester) async {
      String? openedMediaId;
      await _pumpCalendarView(tester, onOpenMedia: (id) => openedMediaId = id);

      expect(find.text('Sousou no Frieren S2'), findsOneWidget);
      expect(find.textContaining('Осталось 3 эп.'), findsOneWidget);
      expect(find.textContaining('Через 5 дн.'), findsOneWidget);

      await tester.tap(find.text('Sousou no Frieren S2'));
      await tester.pumpAndSettle();
      expect(openedMediaId, 'm-backlog-1');
    },
  );

  testWidgets(
    'backlog deadlines deduplicate multiple steps for the same mediaId',
    (tester) async {
      final now = DateTime.now();
      BacklogDeadlineDto step(int ep, int days) => BacklogDeadlineDto(
        mediaId: 'noragami-1',
        title: 'Бездомный бог',
        type: 'tvshow',
        coverUrl: null,
        kind: CalendarEventKind.airDate,
        deadlineDate: DateFormat('yyyy-MM-dd')
            .format(now.add(Duration(days: days))),
        daysLeft: days,
        episodeNumber: ep,
        seasonNumber: 1,
        behindCount: 2,
        blockerTitle: null,
        blockerProgress: null,
        blockerTotalCount: null,
      );

      final api = _StubCalendarApi(
        onGetBacklogDeadlines: () =>
            Future.value([step(5, 6), step(4, 3), step(6, 9)]),
      );

      await _pumpCalendarView(tester, api: api);

      // Строго 1 карточка и только ближайший шаг (S1E4 Через 3 дн.)
      expect(find.text('Бездомный бог'), findsOneWidget);
      expect(find.text('Через 3 дн.'), findsOneWidget);
      expect(find.text('Через 6 дн.'), findsNothing);
      expect(find.text('Через 9 дн.'), findsNothing);
      expect(find.text('1'), findsWidgets);
    },
  );

  testWidgets('renders feed mode with compact horizontal cards', (
    tester,
  ) async {
    String? openedMediaId;
    await _pumpCalendarView(tester, onOpenMedia: (id) => openedMediaId = id);

    // Dandadan card in today's group
    expect(find.text('Dandadan'), findsOneWidget);
    expect(find.text('Серия 6'), findsOneWidget);

    // Карточка ленты компактная и горизонтальная (~98px)
    final cardBox = tester.getSize(
      find
          .ancestor(of: find.text('Dandadan'), matching: find.byType(InkWell))
          .first,
    );
    expect(cardBox.height, lessThanOrEqualTo(110));
    expect(cardBox.width, greaterThan(cardBox.height * 2));

    // Elden Ring DLC card
    expect(find.text('Elden Ring DLC'), findsOneWidget);
    expect(find.text('Релиз'), findsWidgets);

    // Chainsaw Man card in tomorrow's group
    expect(find.text('Chainsaw Man Reze Arc'), findsOneWidget);

    // Tap card triggers onOpenMedia
    await tester.tap(find.text('Dandadan'));
    await tester.pumpAndSettle();
    expect(openedMediaId, 'item-1');
  });

  testWidgets('calendar retries schedule and resets intersecting filters', (
    tester,
  ) async {
    final t = translationsFor(Locale.ru);
    final now = DateTime(2024, 2, 14);
    final schedule = _sampleSchedule(now);
    var calls = 0;
    await _pumpCalendarView(
      tester,
      now: now,
      api: _StubCalendarApi(
        onGetBacklogDeadlines: () async => const [],
        onGetCalendar: (_, _) async {
          if (++calls == 1) throw ApiError(503);
          return schedule;
        },
      ),
    );
    expect(find.text('Dandadan'), findsNothing);
    await tester.tap(find.text(t.common.retry));
    await tester.pumpAndSettle();
    final titles = [
      for (final day in schedule.days)
        for (final item in day.items) item.title,
    ];
    void visible(List<String> expected) {
      for (final title in titles) {
        expect(
          find.text(title),
          expected.contains(title) ? findsOneWidget : findsNothing,
          reason: title,
        );
      }
    }

    Future<void> choose(String id, String label) async {
      final trigger = find.byWidgetPredicate(
        (w) => w is TsundokuSelect<String> && w.id == id,
      );
      await tester.tap(trigger);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).hitTestable().last);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: trigger, matching: find.text(label)),
        findsOneWidget,
      );
    }

    visible(titles);
    await choose('calendar-category', t.navigation.anime);
    visible(['Dandadan', 'One Piece', 'Chainsaw Man Reze Arc']);
    await choose('calendar-kind', t.views.calendarFilterOnlyRelease);
    visible(['Chainsaw Man Reze Arc']);
    await choose('calendar-kind', t.views.calendarFilterOnlyAirDate);
    visible(['Dandadan']);
    await choose('calendar-kind', t.views.calendarFilterOnlyAutoRefresh);
    visible(['One Piece']);
    await choose('calendar-kind', t.views.calendarFilterNoAutoRefresh);
    visible(['Dandadan', 'Chainsaw Man Reze Arc']);
    await choose('calendar-category', t.types.tvshow);
    visible([]);
    await tester.tap(find.text(t.views.calendarReset));
    await tester.pumpAndSettle();
    visible(titles);
    expect(find.text(t.views.calendarReset), findsNothing);
    expect(calls, 2);
  });

  testWidgets('month navigation next/prev and today button', (tester) async {
    final now = DateTime(2024, 2, 14);
    final ranges = <(String?, String?)>[];
    final api = _StubCalendarApi(
      onGetBacklogDeadlines: () async => const [],
      onGetCalendar: (from, to) async {
        ranges.add((from, to));
        return _sampleSchedule(now);
      },
    );
    await _pumpCalendarView(tester, api: api, now: now);

    Finder month(int number) {
      final raw = DateFormat.yMMMM('ru').format(DateTime(2024, number));
      return find.text(raw[0].toUpperCase() + raw.substring(1));
    }

    expect(month(2), findsOneWidget);
    await tester.tap(find.byIcon(LucideIcons.chevronRight));
    await tester.pumpAndSettle();
    expect(month(3), findsOneWidget);
    await tester.tap(find.byIcon(LucideIcons.chevronLeft));
    await tester.pumpAndSettle();
    expect(month(2), findsOneWidget);
    await tester.tap(find.byIcon(LucideIcons.chevronLeft));
    await tester.pumpAndSettle();
    expect(month(1), findsOneWidget);
    await tester.tap(month(1));
    await tester.pumpAndSettle();
    expect(month(2), findsOneWidget);
    expect(ranges, [
      ('2024-02-01', '2024-02-29'),
      ('2024-03-01', '2024-03-31'),
      ('2024-02-01', '2024-02-29'),
      ('2024-01-01', '2024-01-31'),
      ('2024-02-01', '2024-02-29'),
    ]);
    expect(find.text('Dandadan'), findsOneWidget);
    expect(find.text('Chainsaw Man Reze Arc'), findsNothing);
    final allDays = translationsFor(Locale.ru).views.calendarAllDays;
    await tester.tap(find.textContaining(allDays));
    await tester.pumpAndSettle();
    expect(find.text('Chainsaw Man Reze Arc'), findsOneWidget);
  });

  testWidgets('calendar cell mode survives remount and day choice moves', (
    tester,
  ) async {
    final now = DateTime(2024, 2, 14);
    Future<void> show() async {
      await _pumpCalendarView(
        tester,
        now: now,
        height: 1040,
        api: _StubCalendarApi(
          onGetBacklogDeadlines: () async => const [],
          onGetCalendar: (_, _) async => _sampleSchedule(now),
        ),
      );
      await tester.tap(find.byIcon(LucideIcons.layoutGrid));
      await tester.pumpAndSettle();
    }

    await show();
    final grid = find.byKey(const ValueKey('calendar-month-grid'));
    final posters = find.descendant(
      of: grid,
      matching: find.byType(MediaCoverPlaceholder),
    );
    final icons = find.descendant(
      of: grid,
      matching: find.byIcon(LucideIcons.clapperboard),
    );
    expect(posters, findsWidgets);
    await tester.tap(find.byIcon(LucideIcons.layers));
    await tester.pumpAndSettle();
    expect(icons, findsWidgets);
    expect(posters, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await show();
    expect(icons, findsWidgets);
    await tester.tap(find.byIcon(LucideIcons.image).first);
    await tester.pumpAndSettle();
    expect(posters, findsWidgets);
    expect(icons, findsNothing);
    final pane = find.byKey(const ValueKey('calendar-day-events'));
    Finder inPane(String title) =>
        find.descendant(of: pane, matching: find.text(title));
    expect(inPane('Dandadan'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('calendar-day-2024-02-15')));
    await tester.pumpAndSettle();
    expect(inPane('Chainsaw Man Reze Arc'), findsOneWidget);
    expect(inPane('Dandadan'), findsNothing);
  });

  testWidgets('switches between Feed and Grid views and selects a date', (
    tester,
  ) async {
    await _pumpCalendarView(tester, height: 1040);

    // Find grid mode toggle button (LucideIcons.layoutGrid)
    final gridBtn = find.byIcon(LucideIcons.layoutGrid);
    expect(gridBtn, findsOneWidget);
    await tester.tap(gridBtn);
    await tester.pumpAndSettle();

    // Check weekday headers Mon-Sun
    expect(find.text('ПН'), findsOneWidget);
    expect(find.text('ВС'), findsOneWidget);

    // В ячейках сетки отображаются названия событий, подпись S1E6 и бейдж +1 (>2 событий)
    expect(find.text('Dandadan'), findsWidgets);
    expect(find.text('S1E6'), findsOneWidget);
    expect(find.text('+1'), findsOneWidget);

    // Clicking a day cell opens the sidebar panel
    final dayNumFinder = find.text('${DateTime.now().day}').first;
    await tester.tap(dayNumFinder);
    await tester.pumpAndSettle();

    // Selected day panel shows events for that day (plus cell title = 2)
    expect(find.text('Dandadan'), findsNWidgets(2));

    // Switch back to Feed mode (LucideIcons.list)
    final feedBtn = find.byIcon(LucideIcons.list);
    expect(feedBtn, findsOneWidget);
    await tester.tap(feedBtn);
    await tester.pumpAndSettle();
    expect(find.text('Dandadan'), findsOneWidget);
  });

  testWidgets('month pins its grid and toolbar while only day events scroll', (
    tester,
  ) async {
    final now = DateTime(2026, 8, 31);
    const date = '2026-08-31';
    CalendarItemDto game(String title, CalendarEventKind kind) =>
        CalendarItemDto(
          mediaId: title,
          title: title,
          type: 'game',
          kind: kind,
          coverUrl: null,
          currentProgress: null,
          totalCount: null,
          details: kind == CalendarEventKind.autoRefresh
              ? 'раз в 10 дн.'
              : null,
          episodeNumber: null,
          seasonNumber: null,
          isAnime: false,
        );
    final api = _StubCalendarApi(
      onGetBacklogDeadlines: () async => const [],
      onGetCalendar: (_, _) async => CalendarScheduleDto(
        from: date,
        to: date,
        days: [
          CalendarDayDto(
            date: date,
            items: [
              game('Legacy game check', CalendarEventKind.autoRefresh),
              for (var i = 1; i <= 73; i++)
                game('Game release $i', CalendarEventKind.release),
            ],
          ),
        ],
      ),
    );
    await _pumpCalendarView(tester, api: api, now: now);
    expect(find.text('Legacy game check'), findsNothing);
    await tester.tap(find.byIcon(LucideIcons.layoutGrid));
    await tester.pumpAndSettle();

    final month = find.byKey(const ValueKey('calendar-month-grid'));
    final events = find.byKey(const ValueKey('calendar-day-events'));
    final dayScroll = find.descendant(
      of: events,
      matching: find.byType(Scrollable),
    );
    final scroll = tester.state<ScrollableState>(dayScroll).position;
    final toolbar = find.byIcon(LucideIcons.layoutGrid);
    final monday = find.text('ПН');
    final lastDay = find.byKey(const ValueKey('calendar-day-$date'));
    final firstRelease = find.descendant(
      of: events,
      matching: find.text('Game release 1'),
    );
    final toolbarRect = tester.getRect(toolbar);
    final monthRect = tester.getRect(month);
    final mondayRect = tester.getRect(monday);
    final firstReleaseY = tester.getTopLeft(firstRelease).dy;
    // Filter strips can scroll horizontally when constrained.
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      ),
      findsOneWidget,
    );
    expect(tester.widget<Scrollbar>(events).thickness, 4);
    expect(lastDay.hitTestable(), findsOneWidget);
    expect(find.text('73 события'), findsOneWidget);
    expect(find.text('Legacy game check'), findsNothing);
    expect(scroll.maxScrollExtent, greaterThan(0));

    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(tester.getCenter(events)));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 340)));
    await tester.pumpAndSettle();
    expect(scroll.pixels, greaterThan(0));
    expect(tester.getTopLeft(firstRelease).dy, lessThan(firstReleaseY));
    expect(tester.getRect(toolbar), toolbarRect);
    expect(tester.getRect(month), monthRect);
    expect(tester.getRect(monday), mondayRect);
    expect(find.text('73 события').hitTestable(), findsOneWidget);

    final dayOffset = scroll.pixels;
    await tester.drag(month, const Offset(0, -250));
    await tester.pumpAndSettle();
    expect(scroll.pixels, dayOffset);
    expect(tester.getRect(month), monthRect);

    tester.view.physicalSize = const Size(700, 600);
    await tester.pumpAndSettle();
    expect(lastDay.hitTestable(), findsOneWidget);
    // Filter strips can scroll horizontally when constrained.
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      ),
      findsOneWidget,
    );
    expect(
      tester.getRect(events).top,
      greaterThan(tester.getRect(month).bottom),
    );

    await tester.tap(find.byIcon(LucideIcons.list));
    await tester.pumpAndSettle();
    final feed = find.byKey(const ValueKey('scroll-calendar'));
    final feedScroll = find
        .descendant(of: feed, matching: find.byType(Scrollable))
        .first;
    final feedPosition = tester.state<ScrollableState>(feedScroll).position;
    await tester.drag(feed, const Offset(0, -340));
    await tester.pumpAndSettle();
    expect(feedPosition.pixels, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('auto-refresh button calls triggerAutoRefresh and shows toast', (
    tester,
  ) async {
    String? refreshedMediaId;
    final api = _StubCalendarApi(
      onTriggerAutoRefresh: (mediaId) async {
        refreshedMediaId = mediaId;
        return MediaDetail.fromJson(<String, dynamic>{
          'id': mediaId,
          'title': 'One Piece',
          'type': 'tvshow',
          'status': 1,
          'source': 'manual',
          'createdAt': '2024-01-01T00:00:00Z',
          'updatedAt': '2024-01-01T00:00:00Z',
        });
      },
    );

    await _pumpCalendarView(tester, api: api);

    // Find refresh button (LucideIcons.refreshCw) on card
    final refreshBtn = find.byIcon(LucideIcons.refreshCw).first;
    await tester.tap(refreshBtn);
    await tester.pumpAndSettle();

    expect(refreshedMediaId, 'item-auto-1');
  });

  testWidgets('ICS export calls exportCalendarIcs', (tester) async {
    var icsExportCalled = false;
    final api = _StubCalendarApi(
      onExportCalendarIcs: () async {
        icsExportCalled = true;
        return Uint8List.fromList([1, 2, 3]);
      },
    );

    await _pumpCalendarView(tester, api: api);

    // ICS button has download icon
    final icsBtn = find.byIcon(LucideIcons.download);
    expect(icsBtn, findsOneWidget);
    await tester.tap(icsBtn);
    await tester.pumpAndSettle();

    expect(icsExportCalled, isTrue);
  });

  testWidgets('shows empty state when no calendar events', (tester) async {
    final emptySchedule = CalendarScheduleDto(
      from: '2024-01-01',
      to: '2024-01-31',
      days: const [],
    );
    final api = _StubCalendarApi(
      onGetCalendar: (from, to) => Future.value(emptySchedule),
      onGetBacklogDeadlines: () => Future.value(const []),
    );

    await _pumpCalendarView(tester, api: api);

    expect(
      find.text('В этом месяце нет запланированных событий'),
      findsOneWidget,
    );
  });
}
