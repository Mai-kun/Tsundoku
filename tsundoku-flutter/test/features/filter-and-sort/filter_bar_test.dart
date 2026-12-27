import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/features/filter-and-sort/filter_bar.dart';
import 'package:tsundoku_flutter/features/filter-and-sort/sort_priority_popover.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';
import 'package:tsundoku_flutter/shared/ui/segmented_control.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';
import 'package:tsundoku_flutter/views/category_model.dart';

/// Widget-тесты `FilterBar`: группировка/статус/многоуровневая сортировка
/// с приоритетами и Drag-and-Drop, дебаунс поиска 300ms, TotalBadge.
void main() {
  final statuses = <StatusFilter>[];
  final priorityUpdates = <List<SortRule>>[];
  final groups = <String>[];
  final searches = <String>[];

  Future<void> pumpBar(
    WidgetTester tester, {
    StatusFilter status = const StatusFilter.all(),
    List<SortRule> sortPriorities = defaultSortPriorities,
    String groupBy = groupByStatus,
    Map<StatusFilter, int> counts = const {},
    int? totalCount,
    int? shownCount,
    double scale = 1,
  }) async {
    statuses.clear();
    priorityUpdates.clear();
    groups.clear();
    searches.clear();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          builder: scale == 1
              ? null
              : (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
          home: Scaffold(
            body: SizedBox(
              width: 1200,
              child: FilterBar(
                status: status,
                sortPriorities: sortPriorities,
                groupBy: groupBy,
                search: '',
                counts: counts,
                totalCount: totalCount,
                shownCount: shownCount,
                onStatusChange: statuses.add,
                onSortPrioritiesChange: priorityUpdates.add,
                onGroupByChange: groups.add,
                onSearchChange: searches.add,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets(
    'toolbar shares a control height and aligns icons with the field',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1280, 780);
      addTearDown(tester.view.reset);
      await pumpBar(tester);
      final filters = find.byType(FilterTrigger);
      final field = find.byType(TsundokuTextField);
      final sort = find.byType(SortPriorityPopover);
      final target = tester.getSize(filters.first).height;
      expect(target, 36);
      final group = tester.getRect(filters.first);
      final status = tester.getRect(filters.last);
      final search = tester.getRect(field);
      expect(search.width, 288);
      expect(status.left - group.right, Workspace.tight);
      expect(search.left - status.right, Workspace.related);
      expect(tester.getRect(sort).left - search.right, Workspace.tight);
      for (final control in [filters.last, field, sort]) {
        expect(tester.getSize(control).height, target);
        expect(
          tester.getCenter(control).dy,
          tester.getCenter(filters.first).dy,
        );
      }
      expect(
        tester.widget<Icon>(find.byIcon(LucideIcons.arrowUpDown)).size,
        inInclusiveRange(18, 20),
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('the phone toolbar preserves touch targets', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 800);
    addTearDown(tester.view.reset);
    await pumpBar(tester, scale: 1.3);
    for (final control in [
      find.byType(FilterTrigger).first,
      find.byType(TsundokuTextField),
      find.byType(SortPriorityPopover),
    ]) {
      expect(tester.getSize(control).height, greaterThanOrEqualTo(48));
    }
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('search keeps its own row inside narrow Home insets', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final width in [320.0, 360.0]) {
      await tester.binding.setSurfaceSize(Size(width - 48, 720));
      await pumpBar(tester);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(TextField)).width, greaterThan(100));
    }
  });

  testWidgets('a resize across both toolbar keylines keeps the active draft', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpBar(tester);
    final field = find.byType(TextField);
    await tester.enterText(field, 'ocean');
    final input = tester.element(field);
    for (final width in [320.0, 768.0, 1023.0, 1024.0, 1440.0]) {
      await tester.binding.setSurfaceSize(Size(width, 800));
      await tester.pump();
      expect(tester.element(field), same(input));
      expect(tester.widget<TextField>(field).controller!.text, 'ocean');
      expect(tester.testTextInput.isVisible, isTrue);
      expect(tester.takeException(), isNull);
    }
    await tester.pump(const Duration(milliseconds: 300));
    expect(searches, ['ocean']);
  });

  testWidgets('stacked sort labels use the row below touch-sized search', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(358, 800));
    await pumpBar(tester, scale: 1.5);
    final search = tester.getRect(find.byType(TsundokuTextField));
    final label = tester.getRect(find.text('Дата завершения · +1'));
    expect(search.height, greaterThanOrEqualTo(48));
    expect(label.top, greaterThan(search.bottom));
    expect(label.width, greaterThan(180));
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('рендер: фильтры, поиск и сортировка', (tester) async {
    await pumpBar(
      tester,
      counts: {const StatusFilter.all(): 42},
      totalCount: 100,
      shownCount: 42,
    );
    // Триггеры: группировка (ListChecks), сортировка (ArrowUpDown + Дата завершения · +1).
    expect(find.byIcon(LucideIcons.listChecks), findsOneWidget);
    expect(find.byIcon(LucideIcons.arrowUpDown), findsOneWidget);
    expect(find.text('Дата завершения · +1'), findsOneWidget);
    // Статус-триггер: «Все» + счётчик 42 + ChevronDown.
    expect(find.text('Все'), findsOneWidget);
    expect(find.text('42'), findsOneWidget);
    expect(find.byIcon(LucideIcons.chevronDown), findsOneWidget);
    // Поле поиска.
    expect(find.byIcon(LucideIcons.search), findsOneWidget);
  });

  testWidgets('compact sort offers a labeled direction and responsive tabs', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(320, 720));
    await pumpBar(tester);
    await tester.tap(find.byIcon(LucideIcons.arrowUpDown));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(TsundokuSegmentedControl<bool>), findsOneWidget);
    final tooltip = find.byTooltip('По убыванию');
    final direction = tooltip.evaluate().isNotEmpty
        ? tooltip.first
        : find.text('По убыванию').first;
    await tester.tap(direction);
    await tester.pumpAndSettle();
    expect(priorityUpdates.single.first.direction, SortOrder.asc);
  });

  testWidgets('статус-поповер: 6 опций, выбор → onStatusChange', (
    tester,
  ) async {
    await pumpBar(tester);
    await tester.tap(
      find.ancestor(of: find.text('Все'), matching: find.byType(InkWell)).first,
    );
    await tester.pumpAndSettle();

    // 6 опций: Все + 5 статусов.
    expect(find.text('В планах'), findsOneWidget);
    expect(find.text('В процессе'), findsOneWidget);
    expect(find.text('Завершено'), findsOneWidget);
    expect(find.text('Отложено'), findsOneWidget);
    expect(find.text('Брошено'), findsOneWidget);

    await tester.tap(find.text('Завершено'));
    await tester.pumpAndSettle();
    expect(statuses, [const StatusFilter.status(2)]);
  });

  testWidgets(
    'сортировка: поповер приоритетов, переключение направления и сброс',
    (tester) async {
      await pumpBar(tester);
      await tester.tap(find.text('Дата завершения · +1'));
      await tester.pumpAndSettle();

      expect(find.text('Приоритет сортировки'), findsOneWidget);
      expect(find.text('Дата завершения'), findsOneWidget);
      expect(find.text('Название'), findsOneWidget);
      expect(find.text('Моя оценка'), findsOneWidget);
      expect(find.text('Год выхода'), findsOneWidget);
      expect(find.text('Дата добавления'), findsOneWidget);
      expect(find.text('Прогресс'), findsOneWidget);
      expect(
        find.byIcon(LucideIcons.gripVertical),
        findsNWidgets(defaultSortPriorities.length),
      );
      expect(find.byIcon(LucideIcons.rotateCcw), findsOneWidget);

      // Переключаем направление 1-го критерия (По убыванию -> По возрастанию).
      await tester.tap(find.text('По убыванию').first);
      await tester.pumpAndSettle();
      expect(priorityUpdates, hasLength(1));
      expect(priorityUpdates.first[0].criterion, SortCriterion.completedAt);
      expect(priorityUpdates.first[0].direction, SortOrder.asc);

      // Поповер остаётся открытым для множественной настройки: обновляем
      // priorities через pumpWidget с теми же параметрами, включаем «Моя оценка»
      // и нажимаем «Сбросить».
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 1200,
                child: FilterBar(
                  status: const StatusFilter.all(),
                  sortPriorities: priorityUpdates.last,
                  groupBy: groupByStatus,
                  search: '',
                  onStatusChange: statuses.add,
                  onSortPrioritiesChange: priorityUpdates.add,
                  onGroupByChange: groups.add,
                  onSearchChange: searches.add,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Моя оценка'));
      await tester.pumpAndSettle();
      expect(priorityUpdates.last[2].enabled, isTrue);

      await tester.tap(find.text('Сбросить'));
      await tester.pumpAndSettle();
      expect(priorityUpdates.last, defaultSortPriorities);
    },
  );

  testWidgets(
    'сортировка: drag-and-drop перетаскивание меняет порядок приоритетов',
    (tester) async {
      await pumpBar(tester);
      await tester.tap(find.text('Дата завершения · +1'));
      await tester.pumpAndSettle();

      final handles = find.byIcon(LucideIcons.gripVertical);
      final firstCenter = tester.getCenter(handles.at(0));
      final thirdCenter = tester.getCenter(handles.at(2));

      // Перетаскиваем 1-й элемент (completedAt) ниже 3-го (userRating).
      final gesture = await tester.startGesture(firstCenter);
      await tester.pump(const Duration(milliseconds: 100));
      await gesture.moveTo(Offset(thirdCenter.dx, thirdCenter.dy + 20));
      await tester.pump(const Duration(milliseconds: 100));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(priorityUpdates, isNotEmpty);
      final reordered = priorityUpdates.last;
      expect(reordered[0].criterion, SortCriterion.title);
      expect(
        reordered.indexWhere((r) => r.criterion == SortCriterion.completedAt),
        greaterThan(0),
      );
    },
  );

  testWidgets('группировка: выбор «По франшизе» → onGroupByChange', (
    tester,
  ) async {
    await pumpBar(tester);
    await tester.tap(
      find
          .ancestor(
            of: find.byIcon(LucideIcons.listChecks),
            matching: find.byType(InkWell),
          )
          .first,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('По франшизе'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(groups, [groupByFranchise]);
  });

  testWidgets('поиск: дебаунс 300ms — один вызов на серию ввода', (
    tester,
  ) async {
    await pumpBar(tester);
    await tester.enterText(find.byType(TextField), 'нар');
    await tester.pump(const Duration(milliseconds: 100));
    await tester.enterText(find.byType(TextField), 'норагами');
    await tester.pump(const Duration(milliseconds: 350));
    expect(searches, ['норагами']);
  });
}
