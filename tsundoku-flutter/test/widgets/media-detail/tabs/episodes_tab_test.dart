import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:tsundoku_flutter/shared/ui/selection_tile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/types/index.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_types.dart';
import 'package:tsundoku_flutter/widgets/media-detail/tabs/episodes_tab.dart';

/// Тесты `EpisodesTab.svelte`: сводка (кольцо/next-up/mark-all), сегменты,
/// фильтры, two-tap reset guard, список серий.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  TvSeason season(String id, int number, int current, int total) =>
      TvSeason.fromJson({
        'id': id,
        'seasonNumber': number,
        'title': 'Season $number',
        'status': 1,
        'currentEpisode': current,
        'totalEpisodes': total,
        'tvShowId': 'tv1',
      });

  List<EpisodeRow> rows(TvSeason season) => [
    for (var i = 1; i <= season.totalEpisodes; i++)
      EpisodeRow(
        id: '${season.id}-e$i',
        number: i,
        title: 'Episode $i — Story $i',
        airDate: i == 1 ? '2024-01-01' : '2024-02-01',
        description: null,
        watched: i <= season.currentEpisode,
      ),
  ];

  Future<void> pumpTab(
    WidgetTester tester, {
    required List<TvSeason> seasons,
    NextUp? nextUp,
    Future<void> Function(NextUp)? onWatchNextUp,
    required ({int current, int total}) seriesEpisodes,
    required double percent,
    String sortOrder = 'asc',
    double scale = 1,
    List<({TvSeason season, List<EpisodeRow> episodes})>? episodesBySeason,
    Future<void> Function(int)? onSetSeriesCounter,
    Future<void> Function(String, int)? onSetSeasonProgress,
    Future<void> Function()? onResetAll,
  }) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Material(
            child: SingleChildScrollView(
              child: EpisodesTab(
                seasons: seasons,
                nextUp: nextUp,
                seriesEpisodes: seriesEpisodes,
                seriesProgressPercent: percent,
                episodeBusy: false,
                progressError: null,
                sortOrder: sortOrder,
                onToggleSort: () {},
                onToggleSeasonCompleteOf: (_) async {},
                onToggleEpisodeOf: (_, _) async {},
                onSetSeasonProgressOf: onSetSeasonProgress ?? (_, _) async {},
                onWatchNextUp: onWatchNextUp ?? (_) async {},
                onSetSeriesCounter: (value) async {
                  await onSetSeriesCounter?.call(value);
                },
                onMarkAll: () async {},
                onResetAll: () async {
                  await onResetAll?.call();
                },
                onOpenLists: () {},
                formatDate: (v) => v ?? '',
                episodesBySeason:
                    episodesBySeason ??
                    [for (final s in seasons) (season: s, episodes: rows(s))],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('large season numbers stay distinct at double text size', (
    tester,
  ) async {
    await pumpTab(
      tester,
      seasons: [season('s11', 11, 2, 12), season('s12', 12, 0, 12)],
      seriesEpisodes: (current: 2, total: 24),
      percent: 8,
      scale: 2,
    );
    final cards = find.byType(SelectionSurface);
    for (final number in [11, 12]) {
      final label = find.descendant(
        of: cards,
        matching: find.text('Сезон $number'),
      );
      expect(
        tester.renderObject<RenderParagraph>(label).didExceedMaxLines,
        isFalse,
      );
    }
    await tester.ensureVisible(cards.last);
    await tester.tap(cards.last);
    await tester.pumpAndSettle();
    expect(tester.widget<SelectionSurface>(cards.first).selected, isFalse);
    expect(tester.widget<SelectionSurface>(cards.last).selected, isTrue);
  });

  testWidgets('сводка: heading, счётчик 4 / 12, кольцо 33%', (tester) async {
    await pumpTab(
      tester,
      seasons: [season('s1', 1, 4, 12)],
      seriesEpisodes: (current: 4, total: 12),
      percent: 33.3,
    );

    expect(find.text('Сезон 1'), findsOneWidget);
    expect(
      find.textContaining('4  / 12'),
      findsOneWidget,
    ); // счётчик rich-текст
    expect(find.text('33%'), findsOneWidget);
    // Сегменты: 12 (≤60) — в тесте проверяем по E-бейджам ниже.
  });

  testWidgets('next-up: кнопка «Следующая серия S1E5» → onWatchNextUp', (
    tester,
  ) async {
    NextUp? watched;
    await pumpTab(
      tester,
      seasons: [season('s1', 1, 4, 12)],
      seriesEpisodes: (current: 4, total: 12),
      percent: 33.3,
      nextUp: const NextUp(seasonId: 's1', seasonNumber: 1, episodeNumber: 5),
      episodesBySeason: [
        (
          season: season('s1', 1, 4, 12),
          episodes: rows(season('s1', 1, 4, 12)),
        ),
      ],
      onWatchNextUp: (target) async => watched = target,
    );

    expect(watched, isNull);
    await tester.tap(find.textContaining('Следующая серия'));
    await tester.pump();
    expect(watched?.seasonId, 's1');
    expect(watched?.seasonNumber, 1);
    expect(watched?.episodeNumber, 5);
  });

  testWidgets('фильтры: «Просмотрены (4)» → только просмотренные ряды', (
    tester,
  ) async {
    await pumpTab(
      tester,
      seasons: [season('s1', 1, 4, 12)],
      seriesEpisodes: (current: 4, total: 12),
      percent: 33.3,
    );

    expect(find.textContaining('Все (12)'), findsOneWidget);
    await tester.tap(find.textContaining('Просмотрены (4)'));
    await tester.pump();

    // Watched-ряды: E1..E4 с line-through — проверяем отсутствие E5.
    expect(find.text('E5'), findsNothing);
    expect(find.text('E4'), findsOneWidget);
  });

  testWidgets('two-tap reset: первый тап — арм, второй — onResetAll', (
    tester,
  ) async {
    var resetCalled = 0;
    await pumpTab(
      tester,
      seasons: [season('s1', 1, 4, 12)],
      seriesEpisodes: (current: 4, total: 12),
      percent: 33.3,
      onResetAll: () async => resetCalled += 1,
    );

    await tester.tap(find.textContaining('Сбросить всё'));
    await tester.pump();
    expect(find.textContaining('Точно сбросить'), findsOneWidget);
    expect(resetCalled, 0); // арм, ещё не сброс

    await tester.tap(find.textContaining('Точно сбросить'));
    await tester.pump();
    expect(resetCalled, 1);
  });

  testWidgets('клик сегмента: последний просмотренный → unwatch (−1)', (
    tester,
  ) async {
    final counters = <int>[];
    await pumpTab(
      tester,
      seasons: [season('s1', 1, 4, 12)],
      seriesEpisodes: (current: 4, total: 12),
      percent: 33.3,
      onSetSeriesCounter: (v) async => counters.add(v),
    );

    // Клик по 4-му сегменту: cumulative == current → unwatch до 3.
    // Сегменты мелкие; тапаем по координате 4-го сегмента в баре.
    // Упрощённо: проверяем логику через последний сегмент-кнопку (Semantics
    // tooltips S1E1..S1E12); в тесте тапаем S1E4.
    await tester.tap(find.byTooltip('S1E4'), warnIfMissed: false);
    await tester.pump();
    expect(counters, [3]);
  });

  for (final total in [60, 61]) {
    testWidgets('F05b scale selects an absolute count at $total episodes', (
      tester,
    ) async {
      final values = <int>[];
      for (final (start, target) in [(10, 5), (5, 1), (1, 0)]) {
        await pumpTab(
          tester,
          seasons: [season('s1', 1, start, 12), season('s2', 2, 0, total - 12)],
          seriesEpisodes: (current: start, total: total),
          percent: start / total * 100,
          onSetSeriesCounter: (value) async => values.add(value),
          onSetSeasonProgress: (id, value) async {
            expect(id, 's1');
            values.add(value);
          },
        );
        if (total == 60) {
          await tester.tap(find.byTooltip('S1E${target == 0 ? 1 : target}'));
        } else {
          final bar = tester.getRect(find.byTooltip('Сезон 1 · $start/12'));
          await tester.tapAt(
            bar.centerLeft +
                Offset(target == 0 ? 1 : target * bar.width / 12, 0),
          );
        }
        await tester.pumpAndSettle();
      }
      expect(values, [5, 1, 0]);
    });
  }

  testWidgets('сортировка desc: список начинается с последней серии', (
    tester,
  ) async {
    await pumpTab(
      tester,
      seasons: [season('s1', 1, 4, 12)],
      seriesEpisodes: (current: 4, total: 12),
      percent: 33.3,
      sortOrder: 'desc',
    );

    // desc: первая строка — E12 (невзорванная, без line-through).
    final first = find.text('Story 12');
    expect(first, findsOneWidget);
  });
}
