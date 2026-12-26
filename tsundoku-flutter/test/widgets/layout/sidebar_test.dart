import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RendererBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/api/navigation_categories.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/theme/visual_preferences.dart';
import 'package:tsundoku_flutter/widgets/layout/sidebar.dart';

/// Widget-тесты `Sidebar.svelte`: десктоп-колонка/мобильная рельса по ширине
/// окна (lg 1024), активная подсветка, tools-блок, onCreate.
class _StubNavCategories extends NavigationCategoriesController {
  @override
  List<PromotedSubcategory> build() => const [
    PromotedSubcategory(
      id: 'comics',
      label: 'Комиксы',
      icon: 'book-open',
      parentType: 'Book',
      matchKind: 'format',
      matchValue: 'comics',
    ),
  ];

  @override
  bool get isLoaded => true;

  @override
  Future<List<PromotedSubcategory>> loadNavigationCategories({
    bool force = false,
  }) async => state;
}

void main() {
  late ProviderContainer container;
  final navigated = <String>[];
  var created = 0;

  Future<void> pumpSidebar(
    WidgetTester tester, {
    required String activeView,
    Size size = const Size(1440, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    navigated.clear();
    created = 0;
    // Десктоп: рельса-колонка 240px; мобайл: рельса на всю ширину окна.
    final isMobile = size.width < 1024;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: isMobile
                ? Align(
                    // Рельса прижата к низу (как в AppShell) — поповер
                    // инструментов открывается НАД ней.
                    alignment: Alignment.bottomCenter,
                    child: Sidebar(
                      activeView: activeView,
                      onNavigate: navigated.add,
                      onCreate: () => created += 1,
                    ),
                  )
                : Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: 240,
                      child: Sidebar(
                        activeView: activeView,
                        onNavigate: navigated.add,
                        onCreate: () => created += 1,
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
    // Ленивая загрузка вынесенных категорий (postFrameCallback).
    await tester.pumpAndSettle();
  }

  setUp(() {
    container = ProviderContainer(
      overrides: [
        navigationCategoriesProvider.overrideWith(_StubNavCategories.new),
      ],
    );
    addTearDown(container.dispose);
  });

  testWidgets('десктоп: бренд, пункты навигации, инструменты', (tester) async {
    await pumpSidebar(tester, activeView: 'home', size: const Size(1440, 900));
    expect(find.text('Tsundoku'), findsOneWidget);
    expect(find.text('Главная'), findsOneWidget);
    expect(find.text('Сериалы'), findsOneWidget);
    expect(find.text('Книги'), findsOneWidget);
    expect(find.text('Статистика'), findsOneWidget);
    expect(find.text('Настройки'), findsOneWidget);
    expect(find.text('Инструменты'), findsOneWidget);
    expect(find.byType(Tooltip), findsNothing);
  });

  testWidgets(
    'desktop keeps compact row gaps within each navigation group',
    (tester) async {
      await pumpSidebar(tester, activeView: 'home');
      Rect row(String id) => tester.getRect(find.byKey(ValueKey(id)));
      for (final (first, next) in [('home', 'tvshow'), ('stats', 'lists')]) {
        expect(row(first).height, 36);
        expect(row(next).top - row(first).bottom, Workspace.micro);
      }
      expect(
        tester.getTopLeft(find.text('Инструменты')).dy - row('comics').bottom,
        Workspace.inset + Workspace.micro,
      );
      await tester.tap(find.byKey(const ValueKey('lists')));
      expect(navigated, ['lists']);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('активный пункт — «Главная»: onNavigate по клику', (
    tester,
  ) async {
    await pumpSidebar(tester, activeView: 'home', size: const Size(1440, 900));
    await tester.tap(find.text('Книги'));
    expect(navigated, ['book']);
    await tester.tap(find.text('Статистика'));
    expect(navigated, ['book', 'stats']);
  });

  testWidgets('текст пункта использует курсор навигации', (tester) async {
    await pumpSidebar(tester, activeView: 'home');
    final mouse = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      pointer: 3,
    );
    final text = tester.getRect(find.text('Главная'));
    await mouse.addPointer(location: Offset(text.left + 12, text.center.dy));
    addTearDown(mouse.removePointer);
    await tester.pump();
    expect(
      RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
      SystemMouseCursors.click,
    );
  });

  testWidgets('onCreate вызывается по «Добавить медиа»', (tester) async {
    await pumpSidebar(tester, activeView: 'home', size: const Size(1440, 900));
    await tester.tap(find.text('Добавить медиа'));
    expect(created, 1);
    expect(navigated, isEmpty);
  });

  testWidgets('F01a Back closes mobile Tools without navigation', (
    tester,
  ) async {
    await pumpSidebar(tester, activeView: 'home', size: const Size(500, 900));
    await tester.tap(find.byIcon(LucideIcons.menu));
    await tester.pumpAndSettle();
    expect(find.text('Инструменты'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Инструменты'), findsNothing);
    expect(navigated, isEmpty);
    final context = tester.element(find.byType(Sidebar));
    expect(ModalRoute.of(context)!.popDisposition, RoutePopDisposition.bubble);
  });

  testWidgets('F01a switching to desktop releases the Tools Back handler', (
    tester,
  ) async {
    await pumpSidebar(tester, activeView: 'home', size: const Size(500, 900));
    await tester.tap(find.byIcon(LucideIcons.menu));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(Sidebar));
    final route = ModalRoute.of(context)!;
    expect(route.popDisposition, RoutePopDisposition.pop);
    tester.view.physicalSize = const Size(1440, 900);
    await tester.pumpAndSettle();
    expect(route.popDisposition, RoutePopDisposition.bubble);
    tester.view.physicalSize = const Size(500, 900);
    await tester.pumpAndSettle();
    expect(find.text('Инструменты'), findsNothing);
  });

  testWidgets('мобайл (500px): рельса иконок, tools-поповер по Menu', (
    tester,
  ) async {
    await pumpSidebar(tester, activeView: 'home', size: const Size(500, 900));
    // Лейблы скрыты (icons-only): текст пунктов навигации отсутствует.
    expect(find.text('Главная'), findsNothing);
    // Menu-кнопка есть, hover-подсказок нет.
    expect(find.byIcon(LucideIcons.menu), findsOneWidget);
    expect(find.byType(Tooltip), findsNothing);

    await tester.tap(find.byIcon(LucideIcons.menu));
    await tester.pumpAndSettle();
    // Поповер инструментов открылся.
    expect(find.text('Инструменты'), findsOneWidget);
    expect(find.text('Статистика'), findsOneWidget);

    // Клик по «История» — навигация и закрытие поповера.
    await tester.tap(find.text('История'));
    await tester.pumpAndSettle();
    expect(navigated, ['history']);
    expect(find.text('Инструменты'), findsNothing);
  });

  testWidgets('вынесенные категории рендерятся после родителя', (tester) async {
    // Конфиг подменён _StubNavCategories (comics → Book).
    await pumpSidebar(
      tester,
      activeView: 'comics',
      size: const Size(1440, 900),
    );
    expect(find.text('Комиксы'), findsOneWidget);
    // Комиксы после «Книг» (порядок).
    final widgets = tester.widgetList<Text>(find.byType(Text)).toList();
    final bookIndex = widgets.indexWhere((w) => w.data == 'Книги');
    final comicsIndex = widgets.indexWhere((w) => w.data == 'Комиксы');
    expect(bookIndex, greaterThan(0));
    expect(comicsIndex, greaterThan(bookIndex));
  });

  testWidgets(
    'active route owns its marker on navigation, resize and keyboard focus',
    (tester) async {
      String current = 'home';
      late StateSetter outerSetState;

      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) {
                  outerSetState = setState;
                  return Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: 240,
                      child: Sidebar(
                        activeView: current,
                        onNavigate: (v) => setState(() => current = v),
                        onCreate: () {},
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final marker = find.byKey(const ValueKey('navigation-marker'));
      final homeTop = tester.getCenter(marker).dy;
      expect(homeTop, tester.getCenter(find.text('Главная')).dy);
      outerSetState(() => current = 'settings');
      await tester.pumpAndSettle();
      expect(tester.getCenter(marker).dy, greaterThan(homeTop));
      tester.view.physicalSize = const Size(1440, 480);
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(marker).dy,
        tester.getCenter(find.text('Настройки')).dy,
      );
      expect(tester.getCenter(marker).dy, lessThan(480));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(current, 'home');
    },
  );

  testWidgets(
    'phone rail fits full targets and exposes displaced categories in Tools',
    (tester) async {
      for (final width in [320.0, 390.0]) {
        await pumpSidebar(tester, activeView: 'comics', size: Size(width, 800));
        final rail = [
          'home',
          'tvshow',
          'movie',
          if (width == 390) 'anime',
          if (width == 390) 'manga',
          'comics',
          'tools-menu',
        ];
        var left = 0.0;
        for (final id in rail) {
          final rect = tester.getRect(find.byKey(ValueKey(id)));
          expect(rect.left, greaterThanOrEqualTo(left));
          expect(rect.right, lessThanOrEqualTo(width));
          expect(rect.width, greaterThanOrEqualTo(Workspace.touch));
          expect(rect.height, greaterThanOrEqualTo(Workspace.touch));
          left = rect.right + Workspace.related;
        }
        await tester.tap(find.byIcon(LucideIcons.menu));
        await tester.pumpAndSettle();
        expect(find.text('Категории'), findsOneWidget);
        expect(find.text('Инструменты'), findsOneWidget);
        expect(find.text('Книги'), findsOneWidget);
        final displaced = width == 320 ? 'anime' : 'game';
        await tester.tap(find.byKey(ValueKey(displaced)));
        await tester.pumpAndSettle();
        expect(navigated, [displaced]);
        expect(find.text('Категории'), findsNothing);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    '320px rail presents active promoted category, keeping Tools reachable',
    (tester) async {
      await pumpSidebar(
        tester,
        activeView: 'comics',
        size: const Size(320, 640),
      );
      expect(tester.takeException(), isNull);
      final category = find.byKey(const ValueKey('comics'));
      expect(tester.getSize(category).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(category).height, greaterThanOrEqualTo(48));
      expect(
        tester.getRect(category).right,
        lessThanOrEqualTo(tester.getRect(find.byIcon(LucideIcons.menu)).left),
      );
      await tester.tap(category);
      expect(navigated, ['comics']);
    },
  );

  testWidgets(
    'LogisticOne uses independent navigation inks on light surfaces',
    (tester) async {
      final theme = TsundokuTheme.resolve(
        const VisualPreferences(
          brightness: ThemeMode.light,
          palette: PaletteFamily.logisticOne,
          surface: SurfaceTreatment.tinted,
        ),
        Brightness.light,
      );
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildTsundokuTheme(tokens: theme),
            home: Scaffold(
              body: SizedBox(
                width: 240,
                child: Sidebar(
                  activeView: 'home',
                  onNavigate: navigated.add,
                  onCreate: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<Text>(find.text('Главная')).style?.color,
        theme.roles.sideInk,
      );
      expect(
        tester.widget<Text>(find.text('Книги')).style?.color,
        theme.roles.sideText,
      );
      expect(
        tester
            .widget<Material>(
              find
                  .ancestor(
                    of: find.text('Главная'),
                    matching: find.byType(Material),
                  )
                  .first,
            )
            .color,
        theme.roles.sidePick,
      );
    },
  );
}
