import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/server_session.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/widgets/stats/cycle_stats_panel.dart';

class _StatsApi extends TsundokuApi {
  _StatsApi() : super(Dio());

  final requests = <Map<String, dynamic>>[];
  final first = Completer<Map<String, dynamic>>();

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
    expect(path, '/api/media/cycle-stats');
    requests.add(query!);
    if (requests.length == 1) return (await first.future) as T;
    return <String, dynamic>{
      'completedWorks': query['year'] == DateTime.now().year - 1 ? 3 : 4,
      'completedCycles': 6,
      'repeatedCompletions': 2,
      'droppedCycles': 0,
      'undatedCompletions': 1,
      'lifetimePages': 503,
    } as T;
  }
}

Future<void> _pump(WidgetTester tester, _StatsApi api, Locale locale) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(api),
        i18nProvider.overrideWith(() => I18nController(locale)),
        tProvider.overrideWithValue(translationsFor(locale)),
      ],
      child: MaterialApp(
        theme: buildTsundokuTheme(),
        home: const Scaffold(
          body: SingleChildScrollView(child: CycleStatsPanel(refreshKey: 0)),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('wide repeat counts and lifetime activity reflow on resize', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = _StatsApi();
    final labels = translationsFor(Locale.en).cycleStats;
    await _pump(tester, api, Locale.en);
    await tester.tap(find.text(labels.title));
    api.first.complete({
      'completedWorks': 4,
      'completedCycles': 6,
      'repeatedCompletions': 2,
      'lifetimePages': 503,
    });
    await tester.pumpAndSettle();
    final value = tester.getRect(find.text('6'));
    expect(
      tester.getRect(find.text(labels.activity)).left,
      greaterThan(value.right),
    );
    expect(tester.getRect(find.text('2')).right, value.right);
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.text(labels.activity)).top,
      greaterThan(tester.getRect(find.text(labels.help)).bottom),
    );
    expect(api.requests, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('summary loads on demand and keeps data from the selected year', (
    tester,
  ) async {
    final api = _StatsApi();
    final t = translationsFor(Locale.en);
    await _pump(tester, api, Locale.en);
    expect(api.requests, isEmpty);
    await tester.tap(find.text(t.cycleStats.title));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(api.requests.single, isEmpty);
    await tester.tap(find.text(t.cycleStats.year));
    await tester.pumpAndSettle();
    expect(api.requests.last, {'year': DateTime.now().year});
    expect(find.text('4'), findsOneWidget);
    expect(find.text('6'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text(t.cycleStats.steam), findsNothing);
    api.first.complete({'completedCycles': 222});
    await tester.pumpAndSettle();
    expect(find.text('222'), findsNothing);
    await tester.tap(find.byTooltip(t.cycleStats.previous));
    await tester.pumpAndSettle();
    expect(api.requests.last, {'year': DateTime.now().year - 1});
    expect(find.text('${DateTime.now().year - 1}'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    await tester.tap(find.byTooltip(t.cycleStats.next));
    await tester.pumpAndSettle();
    expect(find.text('${DateTime.now().year}'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(
      api.requests.where((r) => r['year'] == DateTime.now().year),
      isNotEmpty,
    );
  });

  testWidgets('narrow Russian controls survive a profile switch during load', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final api = _StatsApi();
    final t = translationsFor(Locale.ru);
    await _pump(tester, api, Locale.ru);
    await tester.tap(find.text(t.cycleStats.title));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CycleStatsPanel)),
      listen: false,
    );
    container.read(serverSessionProvider.notifier).activate((
      profileId: 'other',
      url: 'https://other.invalid',
      token: null,
    ));
    await tester.pumpAndSettle();
    api.first.complete({'manualGameHours': 991});
    await tester.pumpAndSettle();
    expect(api.requests, hasLength(2));
    expect(find.text('991'), findsNothing);
    expect(find.text('503'), findsOneWidget);
    expect(
      tester.getRect(find.text(t.cycleStats.activity)).top,
      greaterThan(tester.getRect(find.text(t.cycleStats.help)).bottom),
    );
    expect(tester.takeException(), isNull);
  });
}
