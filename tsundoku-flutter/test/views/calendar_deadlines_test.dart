import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/dtos.dart';
import 'package:tsundoku_flutter/views/calendar_view.dart';

class _DeadlinesApi extends TsundokuApi {
  _DeadlinesApi() : super(Dio());

  @override
  Future<CalendarScheduleDto> getCalendar({
    String? from,
    String? to,
    CancelToken? cancelToken,
  }) async => const CalendarScheduleDto(
    from: '2026-11-01',
    to: '2026-11-30',
    days: [],
  );

  @override
  Future<List<BacklogDeadlineDto>> getBacklogDeadlines({
    CancelToken? cancelToken,
  }) async => [
    // Latest first, so taking a preview before sorting would hide today's work.
    for (var i = 14; i >= 0; i--)
      BacklogDeadlineDto(
        mediaId: 'm$i',
        title: 'Title $i',
        type: 'anime',
        coverUrl: null,
        kind: i == 0 ? CalendarEventKind.release : CalendarEventKind.airDate,
        deadlineDate: '2026-11-${15 + i}',
        daysLeft: i,
        episodeNumber: i == 0 ? null : 8,
        seasonNumber: i == 0 ? null : 2,
        behindCount: i == 0 ? null : 4,
        blockerTitle: i == 0 ? 'The first volume of a very long series' : null,
        blockerProgress: i == 0 ? 5 : null,
        blockerTotalCount: i == 0 ? 12 : null,
      ),
  ];
}

Future<void> _pump(
  WidgetTester tester,
  Size size,
  Translations t,
  ValueChanged<String> onOpen,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(<String, Object>{});
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(_DeadlinesApi()),
        tProvider.overrideWithValue(t),
      ],
      child: MaterialApp(
        theme: buildTsundokuTheme(),
        home: Material(
          child: CalendarView(now: DateTime(2026, 11, 15), onOpenMedia: onOpen),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'the nearest deadlines stay compact and all 15 can be opened',
    (tester) async {
      final t = translationsFor(Locale.en);
      String? opened;
      await _pump(tester, const Size(1440, 960), t, (id) => opened = id);
      final panel = find.byKey(const ValueKey('calendar-deadlines'));
      final preview = tester.getSize(panel).height;
      expect(find.text('15'), findsOneWidget);
      expect(find.text('Title 0'), findsOneWidget);
      expect(find.textContaining('5 / 12'), findsOneWidget);
      expect(find.textContaining(t.views.calendarBacklogPacePerDay(
        rate: '4',
        unit: t.views.calendarEpisodeUnit,
      )), findsOneWidget);
      expect(find.text('Title 14'), findsNothing);

      Focus.of(tester.element(find.text(t.common.expand))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.textContaining('Title '), findsNWidgets(15));
      expect(preview, lessThan(tester.getSize(panel).height * .6));
      final last = find.text('Title 14');
      await tester.ensureVisible(last);
      await tester.pumpAndSettle();
      await tester.tap(last);
      expect(opened, 'm14');

      final collapse = find.text(t.common.collapse);
      await tester.ensureVisible(collapse);
      await tester.pumpAndSettle();
      await tester.tap(collapse);
      await tester.pumpAndSettle();
      expect(find.text('Title 14'), findsNothing);
      expect(tester.getSize(panel).height, preview);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'at 320 dp and double text size a prerequisite wraps above the due date',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final t = translationsFor(Locale.ru);
      await _pump(tester, const Size(320, 800), t, (_) {});
      final prerequisite = find.textContaining('5 / 12');
      final today = find.descendant(
        of: find.byKey(const ValueKey('m0')),
        matching: find.text(t.views.calendarToday),
      );
      expect(tester.widget<Text>(prerequisite).maxLines, isNull);
      expect(
        tester.getTopLeft(today).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(prerequisite).dy),
      );
      await tester.tap(find.text(t.common.expand));
      await tester.pumpAndSettle();
      expect(find.text('Title 14'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
