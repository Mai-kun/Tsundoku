import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart' as i18n;
import 'package:tsundoku_flutter/shared/types/index.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/game_detail_section.dart';

/// Тесты `GameDetailSection.svelte`: часы-прогресс (total 0),
/// достижения (поиск, тогглы, пагинация 60/стр).
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  GameAchievementItem ach(String name, [String? description]) =>
      GameAchievementItem(name: name, description: description, iconUrl: null);

  Future<void> pumpSection(
    WidgetTester tester, {
    required int progressValue,
    required List<GameAchievementItem> achievements,
    required int achievementsTotal,
    Set<String> unlocked = const {},
    bool loading = false,
    double? width,
    i18n.Locale locale = i18n.Locale.ru,
    required void Function(int value) onCounterChange,
    required void Function(String name) onToggleAchievement,
    required void Function() onToggleAll,
  }) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          i18n.i18nProvider.overrideWith(() => i18n.I18nController(locale)),
        ],
        child: MaterialApp(
          home: Material(
            child: Center(
              child: SizedBox(
                width: width,
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      gamePlaytime(
                        t: i18n.translationsFor(locale),
                        progressLabel: i18n
                            .translationsFor(locale)
                            .detail
                            .hoursLabel,
                        progressValue: progressValue,
                        progressError: null,
                        onCounterChange: onCounterChange,
                      ),
                      GameDetailSection(
                        achievements: achievements,
                        achievementsTotal: achievementsTotal,
                        achievementsLoading: loading,
                        achievementsBusy: false,
                        achievementsTruncated: false,
                        unlockedNames: unlocked,
                        onToggleAchievement: (name) async =>
                            onToggleAchievement(name),
                        onToggleAllAchievements: () async => onToggleAll(),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('часы: ProgressCard с +1/+5 (total 0 → без кольца)', (
    tester,
  ) async {
    final changes = <int>[];
    await pumpSection(
      tester,
      progressValue: 42,
      achievements: [],
      achievementsTotal: 0,
      onCounterChange: changes.add,
      onToggleAchievement: (_) {},
      onToggleAll: () {},
    );

    expect(find.text('Время в игре'), findsOneWidget);
    expect(find.text('42 часа'), findsOneWidget);
    expect(find.text('%'), findsNothing); // total 0 → кольца нет

    await tester.tap(find.text('+1'));
    await tester.pump();
    expect(changes, [43]); // onStep → onCounterChange(value+delta)
  });

  testWidgets('счётчик игры склоняет часы и группирует разряды', (
    tester,
  ) async {
    for (final (hours, label) in [
      (21, '21 час'),
      (16, '16 часов'),
      (1022, '1\u00A0022 часа'),
    ]) {
      await pumpSection(
        tester,
        progressValue: hours,
        achievements: [],
        achievementsTotal: 0,
        onCounterChange: (_) {},
        onToggleAchievement: (_) {},
        onToggleAll: () {},
      );

      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('достижения: счётчик, «Отметить все», тоггл карточки', (
    tester,
  ) async {
    final toggled = <String>[];
    var toggleAll = 0;
    await pumpSection(
      tester,
      progressValue: 42,
      achievements: [ach('First Kill', 'Defeat enemy'), ach('Explorer')],
      achievementsTotal: 30,
      unlocked: {'first kill'},
      onCounterChange: (_) {},
      onToggleAchievement: toggled.add,
      onToggleAll: () => toggleAll += 1,
    );

    expect(find.text('Достижения · 1 / 30'), findsOneWidget);
    expect(find.text('Отметить все'), findsOneWidget);
    expect(find.text('First Kill'), findsOneWidget);
    expect(find.text('Explorer'), findsOneWidget);

    await tester.tap(find.text('Отметить все'));
    await tester.pump();
    expect(toggleAll, 1);

    await tester.tap(find.text('Explorer'));
    await tester.pump();
    expect(toggled, ['Explorer']);
  });

  testWidgets('поиск: фильтр по названию и описанию, «Достижения не найдены»', (
    tester,
  ) async {
    await pumpSection(
      tester,
      progressValue: 42,
      achievements: [ach('First Kill', 'Defeat enemy')],
      achievementsTotal: 1,
      width: 350,
      onCounterChange: (_) {},
      onToggleAchievement: (_) {},
      onToggleAll: () {},
    );

    final filter = find.byType(TsundokuTextField);
    final field = tester.widget<TsundokuTextField>(filter);
    expect(field.backgroundColor, isNull);
    expect(field.borderColor, isNull);
    expect(field.focusedBorderColor, isNull);
    expect(
      find.descendant(of: filter, matching: find.byIcon(LucideIcons.search)),
      findsOneWidget,
    );

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pump();
    expect(find.textContaining('Достижения не найдены'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'enemy');
    await tester.pump();
    expect(find.text('First Kill'), findsOneWidget);

    final clearSearch = i18n
        .translationsFor(i18n.Locale.ru)
        .settingsModal
        .sections
        .clearSearch;
    await tester.tap(find.byTooltip(clearSearch));
    await tester.pumpAndSettle();
    expect(field.controller!.text, isEmpty);
    expect(find.text('First Kill'), findsOneWidget);
  });

  testWidgets('shows English achievement labels, tooltips and paging', (
    tester,
  ) async {
    await pumpSection(
      tester,
      locale: i18n.Locale.en,
      progressValue: 1,
      achievements: [
        for (var index = 0; index < 61; index++) ach('Ach $index'),
      ],
      achievementsTotal: 61,
      onCounterChange: (_) {},
      onToggleAchievement: (_) {},
      onToggleAll: () {},
    );

    expect(find.text('1 hour'), findsOneWidget);
    expect(find.text('Achievements · 61'), findsOneWidget);
    expect(
      find.text('Search achievements by name and description...'),
      findsOneWidget,
    );
    expect(find.byTooltip('Mark all achievements'), findsOneWidget);
    expect(find.byTooltip('Locked (click to unlock)'), findsWidgets);
    expect(
      find.text('Page 1 of 2 (showing 60 of 61 achievements)'),
      findsOneWidget,
    );
    expect(find.text('Prev'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'unmatched');
    await tester.pump();
    expect(find.text('No achievements found'), findsOneWidget);
  });

  testWidgets('пустые достижения: приглашение обновить метаданные', (
    tester,
  ) async {
    await pumpSection(
      tester,
      progressValue: 0,
      achievements: [],
      achievementsTotal: 0,
      onCounterChange: (_) {},
      onToggleAchievement: (_) {},
      onToggleAll: () {},
    );

    expect(find.textContaining('Достижения не загружены'), findsOneWidget);
    expect(find.text('Достижения · 0'), findsOneWidget);
  });

  testWidgets('пагинация: 70 достижений → 2 страницы, чип страницы', (
    tester,
  ) async {
    final list = [for (var i = 1; i <= 70; i++) ach('Ach $i')];
    await pumpSection(
      tester,
      progressValue: 0,
      achievements: list,
      achievementsTotal: 70,
      onCounterChange: (_) {},
      onToggleAchievement: (_) {},
      onToggleAll: () {},
    );

    expect(find.textContaining('Страница 1 из 2'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.textContaining('показано 60 из 70'), findsOneWidget);

    await tester.tap(find.text('2'));
    await tester.pump();
    expect(find.textContaining('Страница 2 из 2'), findsOneWidget);
    expect(find.text('Ach 70'), findsOneWidget); // вторая страница
  });
}
