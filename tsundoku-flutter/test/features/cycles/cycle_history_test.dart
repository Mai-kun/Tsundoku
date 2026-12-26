import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/features/cycles/cycle_history.dart';
import 'package:tsundoku_flutter/shared/ui/button.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/server_session.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart' show tProvider;
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';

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
  VoidCallback? onChanged,
  bool narrow = false,
  bool pending = false,
}) async {
  tester.view.physicalSize = narrow
      ? const Size(344, 580)
      : const Size(1200, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final dio = Dio()
    ..options.baseUrl = 'http://127.0.0.1:5150'
    ..httpClientAdapter = adapter;
  final container = ProviderContainer(
    overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildTsundokuTheme(),
        home: Scaffold(
          body: CycleHistoryDialog(
            mediaId: 'item',
            title: 'The Time Machine',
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
    final c = container.read(tProvider).cycles;
    await _press(tester, find.widgetWithText(FilledButton, c.read));
    final cancel = tester.getRect(find.widgetWithText(
      TextButton,
      container.read(tProvider).common.cancel,
    ));
    final confirm = tester.getRect(find.widgetWithText(FilledButton, c.read));
    expect(cancel.center.dy, closeTo(confirm.center.dy, 1));
    expect(cancel.right, lessThan(confirm.left));
    await _press(tester, find.widgetWithText(FilledButton, c.read));
    expect(find.text(c.correct(number: 11)), findsOneWidget);
    expect(find.text(c.correct(number: 10)), findsNothing);
    await _press(tester, find.text(c.older));
    expect(adapter.seen.last.queryParameters, {'limit': 10, 'offset': 10});
    expect(find.text(c.correct(number: 11)), findsNothing);
    expect(find.text(c.correct(number: 10)), findsOneWidget);
    expect(find.text(c.correct(number: 1)), findsOneWidget);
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
    final t = container.read(tProvider);
    final c = t.cycles;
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
    expect(find.text(c.previous), findsOneWidget);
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
      final t = container.read(tProvider);
      final c = t.cycles;
      await _press(tester, find.text(c.correct(number: 1)));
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
      final c = container.read(tProvider).cycles;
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
      final c = container.read(tProvider).cycles;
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
