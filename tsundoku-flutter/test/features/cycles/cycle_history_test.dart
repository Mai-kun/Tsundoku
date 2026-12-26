import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/features/cycles/cycle_history.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/server_session.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart' as i18n;
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';
import 'package:tsundoku_flutter/shared/ui/button.dart';

import '../../views/media_detail_view_test.dart' show StubAdapter, jsonBody;

const _first = {
  'id': 'original',
  'ordinal': 1,
  'status': 2,
  'startedAt': '2017-06-08T03:04:05Z',
  'finishedAt': '2018-01-03T00:00:00',
  'progress': {'mediaType': 'Book', 'currentPage': 100, 'totalPages': 100},
};
const _second = {
  'id': 'second',
  'ordinal': 2,
  'status': 1,
  'progress': {'mediaType': 'Book', 'currentPage': 5, 'totalPages': 100},
};
const _firstPage = {
  'current': _first,
  'total': 0,
  'completedCount': 1,
  'revision': 0,
  'history': [],
};
const _repeating = {
  'current': _second,
  'total': 1,
  'completedCount': 1,
  'revision': 1,
  'history': [_first],
};

Future<ProviderContainer> _open(
  WidgetTester tester,
  StubAdapter adapter, {
  MediaType type = MediaType.book,
  String title = 'The Time Machine',
  i18n.Locale locale = i18n.Locale.ru,
  double textScale = 1,
  VoidCallback? onChanged,
  bool narrow = false,
  bool pending = false,
}) async {
  tester.view.physicalSize = narrow
      ? const Size(320, 580)
      : const Size(1200, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final dio = Dio()
    ..options.baseUrl = 'http://127.0.0.1:5150'
    ..httpClientAdapter = adapter;
  final container = ProviderContainer(
    overrides: [
      apiClientProvider.overrideWithValue(TsundokuApi(dio)),
      i18n.i18nProvider.overrideWith(() => i18n.I18nController(locale)),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildTsundokuTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: CycleHistoryDialog(
            mediaId: 'item',
            title: title,
            type: type,
            onChanged: onChanged ?? () {},
          ),
        ),
      ),
    ),
  );
  // Dio dispatches interceptors through zero-duration timers. Advancing
  // fake time runs them even when the caller holds the adapter response.
  await tester.pump(Duration.zero);
  if (!pending) await tester.pumpAndSettle();
  return container;
}

Future<void> _press(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pump(Duration.zero);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('first reading keeps unknown dates and totals explicit', (
    tester,
  ) async {
    final adapter = StubAdapter(
      (_) => jsonBody({
        ..._firstPage,
        'completedCount': 0,
        'current': {
          ..._second,
          'ordinal': 1,
          'progress': {'mediaType': 'Manga', 'currentChapter': 7},
        },
      }),
    );
    final container = await _open(
      tester,
      adapter,
      type: MediaType.manga,
      locale: i18n.Locale.en,
    );
    final c = container.read(i18n.tProvider).cycles;
    expect(find.text('0 completed readings'), findsOneWidget);
    expect(find.text(c.current(number: 1)), findsOneWidget);
    expect(find.text('${c.start} · ${c.unknown}'), findsOneWidget);
    expect(find.text('${c.chapters} · 7'), findsOneWidget);
    expect(find.text(c.continueHint), findsOneWidget);
    expect(find.text(c.read), findsNothing);
    expect(find.text(c.remove), findsNothing);
    expect(find.text(c.earlier), findsNothing);
    await tester.pump(const Duration(seconds: 16));
  });

  testWidgets('dropped repeat keeps completion count and newest-first edits', (
    tester,
  ) async {
    const game = {
      'mediaType': 'VideoGame',
      'hoursPlayed': 82,
      'cumulativeHours': true,
    };
    final adapter = StubAdapter(
      (_) => jsonBody({
        ..._repeating,
        'current': {
          'id': 'third',
          'ordinal': 3,
          'status': 4,
          'progress': {...game, 'dropNotes': 'Stopped at the tower'},
        },
        'total': 2,
        'completedCount': 2,
        'history': [
          {..._second, 'status': 2, 'progress': game},
          {..._first, 'progress': game},
        ],
      }),
    );
    final container = await _open(
      tester,
      adapter,
      type: MediaType.game,
      locale: i18n.Locale.en,
    );
    final t = container.read(i18n.tProvider);
    final c = t.cycles;
    expect(
      find.text('2 completed playthroughs, including repeats'),
      findsOneWidget,
    );
    expect(find.text(c.latest(number: 3)), findsOneWidget);
    expect(find.text(t.status.dropped), findsOneWidget);
    expect(find.text('Stopped at the tower'), findsOneWidget);
    expect(find.text('${c.steam} · 82'), findsNWidgets(3));
    expect(find.textContaining('June 8, 2017'), findsOneWidget);
    expect(find.text(c.play), findsOneWidget);
    expect(find.byTooltip(c.correct(number: 3)), findsNothing);
    expect(
      tester.getTopLeft(find.text(c.past(number: 2))).dy,
      lessThan(tester.getTopLeft(find.text(c.past(number: 1))).dy),
    );
    await _press(tester, find.byTooltip(c.correct(number: 2)));
    expect(find.text(c.editing(number: 2)), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    await _press(tester, find.text(t.status.dropped));
    await _press(tester, find.widgetWithText(FilledButton, t.common.save));
    expect(adapter.seen.last.path, '/api/media/item/cycles/second');
    expect(adapter.seen.last.data, {
      'currentId': 'third',
      'revision': 1,
      'status': 4,
      'startedAt': null,
      'finishedAt': null,
      'progress': game,
    });
    await tester.pump(const Duration(seconds: 16));
  });

  testWidgets('series and anime retain expandable season progress at 200%', (
    tester,
  ) async {
    final title = 'A long series title ' * 12;
    final adapter = StubAdapter(
      (_) => jsonBody({
        ..._firstPage,
        'current': {
          ..._first,
          'progress': {
            'mediaType': 'TvShow',
            'seasons': [
              for (var n = 1; n <= 5; n++)
                {'number': n, 'currentEpisode': 12, 'totalEpisodes': 12},
            ],
          },
        },
      }),
    );
    final container = await _open(
      tester,
      adapter,
      type: MediaType.tvshow,
      title: title,
      narrow: true,
      textScale: 2,
    );
    final t = container.read(i18n.tProvider);
    final c = t.cycles;
    // material_ui owns this tooltip. Its RawTooltip omits the duplicate
    // semantic label because the full title is already accessible as text.
    final header = find.text(title);
    final tooltip = tester.widget<Tooltip>(
      find.ancestor(of: header, matching: find.byType(Tooltip)),
    );
    expect(tooltip.message, title);
    expect(tooltip.excludeFromSemantics, isTrue);
    expect(tester.widget<Text>(header).maxLines, 2);
    expect(find.text(c.watchCount(count: 1)), findsOneWidget);
    expect(find.textContaining(c.season(number: 1)), findsOneWidget);
    final last = find.text('${c.season(number: 5)} · ${c.episodes} · 12 / 12');
    expect(last, findsNothing);
    await _press(tester, find.text(t.stats.progress));
    expect(last, findsOneWidget);
    await _press(tester, find.widgetWithText(FilledButton, c.watch));
    expect(find.text(c.startHint), findsOneWidget);
    expect(adapter.seen, hasLength(1));
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 16));
  });

  testWidgets('removal focuses Cancel and Escape returns without writing', (
    tester,
  ) async {
    final adapter = StubAdapter((_) => jsonBody(_repeating));
    final container = await _open(tester, adapter, narrow: true);
    final t = container.read(i18n.tProvider);
    final c = t.cycles;
    final remove = find.widgetWithText(TsundokuButton, c.remove);
    expect(tester.widget<TsundokuButton>(remove).variant, ButtonVariant.ghost);
    await _press(tester, remove);
    final cancel = find.widgetWithText(TextButton, t.common.cancel);
    expect(tester.widget<TextButton>(cancel).focusNode?.hasFocus, isTrue);
    expect(find.text(c.restore), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text(c.heading), findsOneWidget);
    expect(find.text(c.removeHint), findsNothing);
    expect(adapter.seen, hasLength(1));
    await tester.pump(const Duration(seconds: 16));
  });

  testWidgets('a large mutation reply does not duplicate the next page', (
    tester,
  ) async {
    final past = [
      for (var i = 20; i > 0; i--) {..._first, 'id': 'cycle-$i', 'ordinal': i},
    ];
    final adapter = StubAdapter((options) {
      if (options.method == 'GET' && options.queryParameters['offset'] == 0) {
        return jsonBody({..._firstPage, 'current': past.first});
      }
      return jsonBody({
        ..._repeating,
        'current': {..._second, 'ordinal': 21},
        'history': options.method == 'POST' ? past : past.sublist(10),
        'total': 20,
        'completedCount': 20,
      });
    });
    final container = await _open(tester, adapter);
    final c = container.read(i18n.tProvider).cycles;
    await _press(tester, find.widgetWithText(FilledButton, c.read));
    final cancel = tester.getRect(
      find.widgetWithText(
        TextButton,
        container.read(i18n.tProvider).common.cancel,
      ),
    );
    final confirm = tester.getRect(find.widgetWithText(FilledButton, c.read));
    expect(cancel.center.dy, closeTo(confirm.center.dy, 1));
    expect(cancel.right, lessThan(confirm.left));
    await _press(tester, find.widgetWithText(FilledButton, c.read));
    expect(
      find.text(c.includingRepeats(summary: c.readCount(count: 20))),
      findsOneWidget,
    );
    expect(find.byTooltip(c.correct(number: 11)), findsOneWidget);
    expect(find.byTooltip(c.correct(number: 10)), findsNothing);
    await _press(tester, find.text(c.older));
    expect(adapter.seen.last.queryParameters, {'limit': 10, 'offset': 10});
    expect(find.byTooltip(c.correct(number: 11)), findsNothing);
    expect(find.byTooltip(c.correct(number: 10)), findsOneWidget);
    expect(find.byTooltip(c.correct(number: 1)), findsOneWidget);
    expect(find.text(c.remove), findsNothing);
    expect(find.text(c.older), findsNothing);
    await tester.pump(const Duration(seconds: 16));
  });

  testWidgets('reread on a small screen confirms start and exact removal', (
    tester,
  ) async {
    var changes = 0;
    final adapter = StubAdapter(
      (options) => jsonBody(
        options.method == 'GET' || options.path.endsWith('/remove')
            ? _firstPage
            : _repeating,
      ),
    );
    final container = await _open(
      tester,
      adapter,
      narrow: true,
      onChanged: () => changes++,
    );
    final t = container.read(i18n.tProvider);
    final c = t.cycles;
    expect(find.text(c.latest(number: 1)), findsOneWidget);
    expect(find.text(c.readCount(count: 1)), findsOneWidget);
    expect(find.textContaining('8 июня 2017'), findsOneWidget);
    expect(find.textContaining('3 января 2018'), findsOneWidget);
    expect(find.text(c.earlier), findsNothing);
    expect(find.text(c.remove), findsNothing);
    expect(adapter.seen.single.queryParameters, {'limit': 10, 'offset': 0});
    await _press(tester, find.widgetWithText(FilledButton, c.read));
    expect(find.text(c.startHint), findsOneWidget);
    expect(adapter.seen, hasLength(1));
    await _press(tester, find.widgetWithText(FilledButton, c.read));
    expect(adapter.seen.last.path, '/api/media/item/cycles');
    expect(adapter.seen.last.method, 'POST');
    final body = adapter.seen.last.data as Map;
    expect(body['currentId'], 'original');
    expect(body['revision'], 0);
    expect(body['complete'], isFalse);
    expect(find.text(c.current(number: 2)), findsOneWidget);
    expect(find.text(t.status.inProgress), findsOneWidget);
    expect(find.text(c.readCount(count: 1)), findsOneWidget);
    expect(find.text('${c.pages} · 5 / 100'), findsOneWidget);
    expect(find.text(c.earlier), findsOneWidget);
    expect(find.text(c.read), findsNothing);
    expect(changes, 1);
    await _press(tester, find.text(c.undo));
    expect(find.text(c.removeHint), findsOneWidget);
    expect(adapter.seen, hasLength(2));
    final remove = find.widgetWithText(TsundokuButton, c.remove);
    expect(tester.widget<TsundokuButton>(remove).variant, ButtonVariant.danger);
    await _press(tester, remove);
    expect(
      tester
          .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.close))
          .focusNode
          ?.hasFocus,
      isTrue,
    );
    expect(adapter.seen.last.path, '/api/media/item/cycles/second/remove');
    expect(adapter.seen.last.data, {'currentId': 'second', 'revision': 1});
    expect(changes, 2);
    expect(find.text(c.removed), findsOneWidget);
    await tester.pump(const Duration(seconds: 16));
  });

  testWidgets(
    'correcting history validates range and preserves untouched data',
    (tester) async {
      final adapter = StubAdapter((_) => jsonBody(_repeating));
      final container = await _open(tester, adapter);
      final t = container.read(i18n.tProvider);
      final c = t.cycles;
      await _press(tester, find.byTooltip(c.correct(number: 1)));
      expect(find.text(c.editing(number: 1)), findsOneWidget);
      expect(find.textContaining('8 июня 2017'), findsOneWidget);
      await _press(tester, find.byTooltip(c.clear(label: c.start)));
      await tester.enterText(find.byType(TextFormField), '101');
      await _press(tester, find.widgetWithText(FilledButton, t.common.save));
      expect(find.text(c.bounds), findsOneWidget);
      expect(adapter.seen, hasLength(1));
      await tester.enterText(find.byType(TextFormField), '0');
      await _press(tester, find.widgetWithText(FilledButton, t.common.save));
      expect(adapter.seen.last.path, '/api/media/item/cycles/original');
      expect(adapter.seen.last.method, 'PATCH');
      expect(adapter.seen.last.data, {
        'currentId': 'second',
        'revision': 1,
        'status': 2,
        'startedAt': null,
        'finishedAt': _first['finishedAt'],
        'progress': {'mediaType': 'Book', 'currentPage': 0, 'totalPages': 100},
      });
      await tester.pump(const Duration(seconds: 16));
    },
  );

  testWidgets(
    'film records a viewing without a counter and a conflict requires reload',
    (tester) async {
      final adapter = StubAdapter(
        (options) => options.method == 'GET'
            ? jsonBody({
                ..._firstPage,
                'current': {
                  ..._first,
                  'progress': {'mediaType': 'Movie'},
                },
              })
            : jsonBody({}, 409),
      );
      final container = await _open(tester, adapter, type: MediaType.movie);
      final c = container.read(i18n.tProvider).cycles;
      expect(find.text(c.watchCount(count: 1)), findsOneWidget);
      await _press(tester, find.widgetWithText(FilledButton, c.watched));
      await _press(tester, find.widgetWithText(FilledButton, c.watched));
      expect((adapter.seen.last.data as Map)['complete'], isTrue);
      expect(find.text(c.stale), findsOneWidget);
      expect(find.text(c.saved), findsNothing);
      expect(find.byType(FilledButton), findsNothing);
      await _press(tester, find.text(c.reload));
      expect(adapter.seen.map((x) => x.method), ['GET', 'POST', 'GET']);
      await tester.pump(const Duration(seconds: 16));
    },
  );

  testWidgets(
    'profile change discards a pending response and its repeat actions',
    (tester) async {
      final result = Completer<ResponseBody>();
      final adapter = StubAdapter((_) => result.future);
      final container = await _open(tester, adapter, pending: true);
      final c = container.read(i18n.tProvider).cycles;
      container.read(serverSessionProvider.notifier).activate((
        profileId: 'other',
        url: 'https://other.invalid',
        token: null,
      ));
      result.complete(jsonBody(_firstPage));
      await tester.pumpAndSettle();
      expect(find.text(c.read), findsNothing);
      expect(find.text(c.unavailable), findsOneWidget);
      expect(adapter.seen, hasLength(1));
      await tester.pump(const Duration(seconds: 16));
    },
  );
}
