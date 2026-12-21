import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kSecondaryMouseButton;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/ui/context_menu.dart';
import 'package:tsundoku_flutter/shared/ui/context_menu_controller.dart';
import 'package:tsundoku_flutter/shared/ui/toast.dart';

/// Widget-тесты `ContextMenu.svelte`: сепаратор, подменю, hold-to-delete,
/// danger-стиль, закрытие по Esc/вне.
void main() {
  late ProviderContainer container;

  Future<void> pumpMenu(
    WidgetTester tester, {
    required List<MenuItem> items,
    double x = 100,
    double y = 100,
  }) async {
    container = ProviderContainer();
    addTearDown(container.dispose);
    // Открыть меню до монтирования дерева:
    container.read(contextMenuStoreProvider.notifier).open(x, y, items);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: const Scaffold(body: SizedBox.expand()),
          builder: (context, _) => const Stack(children: [ContextMenu()]),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('меню рендерит items, сепаратор и danger-лейблы', (tester) async {
    await pumpMenu(
      tester,
      items: [
        const MenuItem(id: 'edit', label: 'Редактировать', icon: 'edit'),
        MenuItem.separator(),
        const MenuItem(id: 'del', label: 'Удалить', kind: 'danger'),
      ],
    );
    expect(find.text('Редактировать'), findsOneWidget);
    expect(find.text('Удалить'), findsOneWidget);
    // Сепаратор — контейнер 1px:
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.constraints != null &&
            w.constraints!.minHeight == 1,
      ),
      findsOneWidget,
    );
  });

  testWidgets('подменю: тап по родителю раскрывает flyout', (tester) async {
    await pumpMenu(
      tester,
      items: [
        MenuItem(
          id: 'list',
          label: 'В список',
          children: [
            const MenuItem(id: 's1', label: 'Просмотрено'),
            const MenuItem(id: 's2', label: 'Брошено'),
          ],
        ),
      ],
    );
    expect(find.text('Просмотрено'), findsNothing);
    await tester.tap(find.text('В список'));
    await tester.pumpAndSettle();
    expect(find.text('Просмотрено'), findsOneWidget);
    expect(find.text('Брошено'), findsOneWidget);
    final trigger = tester.getRect(find.text('В список'));
    final child = tester.getRect(find.text('Просмотрено'));
    expect(child.left, greaterThan(trigger.right));
    expect(child.top, closeTo(trigger.top, 8));
  });

  testWidgets('у правого края подменю открывается слева и остаётся доступным', (
    tester,
  ) async {
    var selected = false;
    await pumpMenu(
      tester,
      x: 780,
      y: 580,
      items: [
        MenuItem(
          id: 'status',
          label: 'Статус',
          children: [
            MenuItem(
              id: 'done',
              label: 'Готово',
              action: () => selected = true,
            ),
          ],
        ),
      ],
    );
    await tester.tap(find.text('Статус'));
    await tester.pumpAndSettle();

    final trigger = tester.getRect(find.text('Статус'));
    final child = tester.getRect(find.text('Готово'));
    expect(child.right, lessThan(trigger.left));
    expect(child.left, greaterThanOrEqualTo(0));
    expect(child.bottom, lessThanOrEqualTo(600));
    await tester.tap(find.text('Готово'));
    await tester.pumpAndSettle();
    expect(selected, isTrue);
    expect(find.text('Статус'), findsNothing);
  });

  testWidgets(
    'hold-to-delete item: лейбл по умолчанию, не завершается без холда',
    (tester) async {
      var deleted = 0;
      await pumpMenu(
        tester,
        items: [
          MenuItem(
            id: 'del',
            label: 'Удалить',
            kind: 'danger',
            holdToDelete: true,
            action: () => deleted++,
          ),
        ],
      );
      expect(find.text('Удалить'), findsOneWidget);
      // Тап (не холд) — не завершает удаление и показывает подсказку:
      await tester.tap(find.text('Удалить'));
      await tester.pump();
      expect(deleted, 0);
      expect(find.text('Удерживайте 1 сек'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1600));
      expect(find.text('Удалить'), findsOneWidget);
    },
  );

  testWidgets('Esc-клавиша закрывает меню', (tester) async {
    await pumpMenu(
      tester,
      items: [const MenuItem(id: 'a', label: 'A')],
    );
    expect(container.read(contextMenuStoreProvider).isOpen, isTrue);
    // Focus + Escape:
    final focusNode = FocusNode();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: KeyboardListener(
            focusNode: focusNode,
            onKeyEvent: (event) {
              if (event is KeyDownEvent &&
                  event.logicalKey == LogicalKeyboardKey.escape) {
                container.read(contextMenuStoreProvider.notifier).close();
              }
            },
            child: const Stack(children: [ContextMenu()]),
          ),
        ),
      ),
    );
    focusNode.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(container.read(contextMenuStoreProvider).isOpen, isFalse);
  });

  testWidgets('a short keyboard activation never confirms hold-to-delete', (
    tester,
  ) async {
    var deleted = false;
    await pumpMenu(
      tester,
      items: [
        MenuItem(
          id: 'del',
          label: 'Delete',
          kind: 'danger',
          holdToDelete: true,
          action: () => deleted = true,
        ),
      ],
    );
    Focus.of(tester.element(find.text('Delete'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(find.text('Удерживайте 1 сек'), findsOneWidget);
    expect(deleted, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(deleted, isFalse);
  });

  testWidgets('disabled item: тап не вызывает action', (tester) async {
    var called = 0;
    await pumpMenu(
      tester,
      items: [
        MenuItem(
          id: 'x',
          label: 'Disabled action',
          disabled: true,
          action: () => called++,
        ),
      ],
    );
    await tester.tap(find.text('Disabled action'), warnIfMissed: false);
    expect(called, 0);
  });

  testWidgets('подменю: наведение не раскрывает, только явное нажатие', (
    tester,
  ) async {
    await pumpMenu(
      tester,
      items: [
        MenuItem(
          id: 'list',
          label: 'В список',
          children: [const MenuItem(id: 's1', label: 'Просмотрено')],
        ),
      ],
    );

    final center = tester.getCenter(find.text('В список'));
    final gesture = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      pointer: 11,
    );
    await gesture.addPointer(location: center);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(center);
    await tester.pumpAndSettle();

    expect(find.text('Просмотрено'), findsNothing);

    await tester.tap(find.text('В список'));
    await tester.pumpAndSettle();
    expect(find.text('Просмотрено'), findsOneWidget);
  });

  testWidgets(
    'hold-to-delete: беглое нажатие показывает подсказку, холд рисует прогресс и удаляет',
    (tester) async {
      var deleted = 0;
      await pumpMenu(
        tester,
        items: [
          MenuItem(
            id: 'del',
            label: 'Удалить',
            kind: 'danger',
            holdToDelete: true,
            action: () => deleted++,
          ),
        ],
      );

      // Короткий тап -> подсказка «Удерживайте 1 сек»
      await tester.tap(find.text('Удалить'));
      await tester.pump();
      expect(deleted, 0);
      expect(find.text('Удерживайте 1 сек'), findsOneWidget);

      // Ждём исчезновения подсказки (1500ms)
      await tester.pump(const Duration(milliseconds: 1600));
      expect(find.text('Удалить'), findsOneWidget);

      // Зажатие -> анимация наполнения и «Удаление…» -> завершение через 1000ms
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Удалить')),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Удаление…'), findsOneWidget);
      final fillBox = tester.widget<FractionallySizedBox>(
        find.byType(FractionallySizedBox),
      );
      expect(fillBox.widthFactor, greaterThan(0.2));

      await tester.pump(const Duration(milliseconds: 700));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(deleted, 1);
    },
  );

  testWidgets(
    'overflow tooltip: 3s hover tooltip appears only when item label is truncated',
    (tester) async {
      const shortLabel = 'Короткий';
      const longLabel =
          'Очень длинный пункт меню который точно не помещается в ширину';
      final testContainer = ProviderContainer();
      addTearDown(testContainer.dispose);
      testContainer.read(contextMenuStoreProvider.notifier).open(
        100,
        100,
        const [
          MenuItem(id: 'short', label: shortLabel),
          MenuItem(id: 'long', label: longLabel),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: testContainer,
          child: const MaterialApp(
            home: Scaffold(body: Stack(children: [ContextMenu()])),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(Tooltip), findsOneWidget);
      final tooltip = tester.widget<Tooltip>(find.byType(Tooltip));
      expect(tooltip.message, longLabel);
      expect(tooltip.waitDuration, const Duration(milliseconds: 1500));
    },
  );

  testWidgets(
    'позиционирование у нижнего правого края через OverlayEntry и ширина без обрезки',
    (tester) async {
      tester.view.physicalSize = const Size(800, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final testContainer = ProviderContainer();
      addTearDown(testContainer.dispose);

      testContainer.read(contextMenuStoreProvider.notifier).open(
        790,
        590,
        const [
          MenuItem(id: 'search', label: 'Поиск тайтлов', icon: 'search'),
          MenuItem(
            id: 'open-data-dir',
            label: 'Открыть папку с данными (data)',
            icon: 'folder',
          ),
          MenuItem.separator(),
          MenuItem(
            id: 'exit',
            label: 'Выход / Управление работой',
            icon: 'power',
            kind: 'danger',
          ),
        ],
      );

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: testContainer,
          child: MaterialApp(
            theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
            home: const Scaffold(
              body: Stack(children: [SizedBox.expand(), ContextMenu()]),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final exitFinder = find.text('Выход / Управление работой');
      expect(exitFinder, findsOneWidget);
      // Строки помещаются полностью без overflow-Tooltip (ширина расширяется > 248px).
      expect(find.byType(Tooltip), findsNothing);

      final menuContainer = tester.widgetList<Container>(
        find.byWidgetPredicate(
          (w) =>
              w is Container &&
              w.decoration is BoxDecoration &&
              (w.decoration! as BoxDecoration).color ==
                  TsundokuTheme.obsidian.bgOverlay,
        ),
      );
      expect(menuContainer, isNotEmpty);
      final menuRect = tester.getRect(find.byWidget(menuContainer.first));
      expect(menuRect.width, greaterThan(248.0));
      expect(menuRect.top, greaterThanOrEqualTo(12.0));
      expect(menuRect.left, greaterThanOrEqualTo(12.0));
      expect(menuRect.bottom, lessThanOrEqualTo(600.0 - 16.0 + 0.01));
      expect(menuRect.right, lessThanOrEqualTo(800.0 - 16.0 + 0.01));
    },
  );

  testWidgets('LinkContextArea добавляет «Скопировать ссылку» и копирует URL', (
    tester,
  ) async {
    String? copiedClipboardText;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedClipboardText = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    final testContainer = ProviderContainer();
    addTearDown(testContainer.dispose);
    testContainer
        .read(contextMenuStoreProvider.notifier)
        .setAppMenuItemsBuilder(
          () => const [
            MenuItem(id: 'search', label: 'Поиск тайтлов', icon: 'search'),
          ],
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: testContainer,
        child: const MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                Center(
                  child: LinkContextArea(
                    url: 'https://mangalib.me/ru/manga/123',
                    child: Text('MangaLib'),
                  ),
                ),
                ContextMenu(),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('MangaLib'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();

    expect(find.text('Скопировать ссылку'), findsOneWidget);
    expect(find.text('Открыть ссылку в браузере'), findsOneWidget);
    expect(find.text('Поиск тайтлов'), findsOneWidget);

    final copyY = tester.getTopLeft(find.text('Скопировать ссылку')).dy;
    final searchY = tester.getTopLeft(find.text('Поиск тайтлов')).dy;
    expect(copyY, lessThan(searchY));

    await tester.tap(find.text('Скопировать ссылку'));
    await tester.pumpAndSettle();

    expect(copiedClipboardText, 'https://mangalib.me/ru/manga/123');
    final toasts = testContainer.read(toastStoreProvider);
    expect(toasts.map((t) => t.title), contains('Ссылка скопирована'));
  });
}
