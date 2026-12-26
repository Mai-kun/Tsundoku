import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart' as i18n;
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';
import 'package:tsundoku_flutter/shared/ui/button.dart';
import 'package:tsundoku_flutter/shared/ui/modal.dart';
import 'package:tsundoku_flutter/widgets/layout/close_app_modal.dart';

/// Widget-тесты `CloseAppModal.svelte`: выбор tray/exit, Apply с биндингами,
/// Cancel/Esc → onClose, а также forcePrompt vs обычный режим с чекбоксом.
void main() {
  late ProviderContainer container;
  var closed = 0;
  var exitCalled = 0;
  var toastShown = 0;

  Future<void> pumpModal(
    WidgetTester tester, {
    bool forcePrompt = false,
    Future<void> Function()? beforeExit,
    double scale = 1,
  }) async {
    closed = 0;
    exitCalled = 0;
    toastShown = 0;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: CloseAppModal(
            forcePrompt: forcePrompt,
            beforeExit: beforeExit,
            onClose: () => closed += 1,
            closeWindow: () async {},
            showToast: ({required title, required description}) =>
                toastShown += 1,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    container = ProviderContainer();
    addTearDown(container.dispose);
  });

  testWidgets('дефолт: выбран «в трей»; Apply → closeToTray + onClose', (
    tester,
  ) async {
    await pumpModal(tester);
    expect(find.text('Сворачивать в трей'), findsOneWidget);
    expect(find.text('Полный выход из Tsundoku'), findsOneWidget);
    expect(find.text('Свернуть в трей'), findsOneWidget);
    expect(find.byType(TsundokuModal), findsOneWidget);
    expect(find.byType(TsundokuButton), findsNWidgets(2));
    expect(find.byType(CheckboxListTile), findsOneWidget);

    await tester.tap(find.text('Свернуть в трей'));
    await tester.pump();
    // Tray-биндинг без AppExit (null) → только onClose.
    expect(closed, 1);
    expect(exitCalled, 0);
  });

  testWidgets(
    'выбор «полный выход» → radio переключается, Apply не закрывает',
    (tester) async {
      await pumpModal(tester);
      await tester.tap(find.text('Полный выход из Tsundoku'));
      await tester.pump();
      await tester.tap(find.text('Выйти'));
      await tester.pump();
      // exitApp без AppExit — nothing called; onClose НЕ вызван (в Svelte
      // после exitApp окно закрывается браузером).
      expect(closed, 0);
    },
  );

  testWidgets('Cancel → onClose', (tester) async {
    await pumpModal(tester);
    await tester.tap(find.text('Отмена'));
    await tester.pump();
    expect(closed, 1);
  });

  testWidgets('Escape → onClose', (tester) async {
    await pumpModal(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(closed, 1);
  });

  testWidgets(
    'forcePrompt: false без отметки чекбокса выполняет действие разово и оставляет ask',
    (tester) async {
      await pumpModal(tester, forcePrompt: false);

      expect(
        container.read(uiSettingsProvider).onCloseAction,
        OnCloseActionPref.ask,
      );
      expect(find.text('Запомнить мой выбор'), findsOneWidget);

      await tester.tap(find.text('Свернуть в трей'));
      await tester.pump();

      expect(closed, 1);
      expect(
        container.read(uiSettingsProvider).onCloseAction,
        OnCloseActionPref.ask,
      );
    },
  );

  testWidgets(
    'forcePrompt: false показывает чекбокс «Запомнить мой выбор» и сохраняет выбор при Apply',
    (tester) async {
      await container
          .read(uiSettingsProvider.notifier)
          .setOnCloseAction(OnCloseActionPref.ask);
      await pumpModal(tester, forcePrompt: false);

      expect(find.text('Запомнить мой выбор'), findsOneWidget);
      expect(find.textContaining('Выбор действует один раз'), findsNothing);

      await tester.tap(find.text('Запомнить мой выбор'));
      await tester.pump();
      await tester.tap(find.text('Полный выход из Tsundoku'));
      await tester.pump();
      await tester.tap(find.text('Выйти'));
      await tester.pump();

      expect(
        container.read(uiSettingsProvider).onCloseAction,
        OnCloseActionPref.exit,
      );
    },
  );

  testWidgets(
    'forcePrompt: true скрывает чекбокс, показывает подсказку и не перезаписывает настройку крестика',
    (tester) async {
      await container
          .read(uiSettingsProvider.notifier)
          .setOnCloseAction(OnCloseActionPref.tray);
      await pumpModal(tester, forcePrompt: true);

      expect(find.text('Запомнить мой выбор'), findsNothing);
      expect(find.textContaining('Выбор действует один раз'), findsOneWidget);
      expect(find.textContaining('Настройки → Приложение'), findsOneWidget);

      await tester.tap(find.text('Полный выход из Tsundoku'));
      await tester.pump();
      await tester.tap(find.text('Выйти'));
      await tester.pump();

      expect(
        container.read(uiSettingsProvider).onCloseAction,
        OnCloseActionPref.tray,
      );
    },
  );

  testWidgets(
    'arrows move the radio choice, then Tab and Space reach the preference',
    (tester) async {
      await pumpModal(tester);
      final tray = find.text('Сворачивать в трей');
      final exit = find.text('Полный выход из Tsundoku');
      final remember = find.text('Запомнить мой выбор');
      final initial = tester.getRect(tray);
      expect(
        tester.getSemantics(tray),
        isSemantics(
          isInMutuallyExclusiveGroup: true,
          isChecked: true,
          hasTapAction: true,
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(tester.getSemantics(tray), isSemantics(isFocused: true));
      expect(tester.getRect(tray), initial);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(tester.getSemantics(tray), isSemantics(isChecked: false));
      expect(
        tester.getSemantics(exit),
        isSemantics(
          isInMutuallyExclusiveGroup: true,
          isChecked: true,
          isFocused: true,
        ),
      );
      expect(find.text('Выйти'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(remember),
        isSemantics(isChecked: true, isInMutuallyExclusiveGroup: false),
      );
      expect(closed, 0);
      expect(
        container.read(uiSettingsProvider).onCloseAction,
        OnCloseActionPref.ask,
      );
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets(
    'a hovered alternative stays distinct and applying locks both rows',
    (tester) async {
      final pending = Completer<void>();
      await pumpModal(tester, beforeExit: () => pending.future);
      final tiles = find.byType(ListTile);
      ListTile tile(int index) => tester.widget<ListTile>(tiles.at(index));
      final roles = TsundokuTheme.of(tester.element(tiles.first)).roles;
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      final edge = tester.getRect(tiles.at(1)).centerRight - const Offset(8, 0);
      await mouse.moveTo(edge);
      await tester.pumpAndSettle();
      expect(tile(0).selected, isTrue);
      expect(tile(0).selectedTileColor, roles.selected);
      expect(tile(1).selected, isFalse);
      expect(Theme.of(tester.element(tiles.at(1))).hoverColor, roles.subtle);
      await mouse.removePointer();
      await tester.tapAt(edge);
      await tester.pumpAndSettle();
      expect(tile(1).selected, isTrue);
      await tester.tap(find.text('Выйти'));
      await tester.pump();
      expect(tile(0).enabled, isFalse);
      expect(tile(1).enabled, isFalse);
      expect(tile(2).enabled, isFalse);
      expect(closed, 0);
      pending.complete();
      await tester.pumpAndSettle();
      expect(tile(1).enabled, isTrue);
    },
  );

  testWidgets(
    'English power choices wrap and stay reachable at double text size',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 720);
      addTearDown(tester.view.reset);
      container.read(i18n.i18nProvider.notifier).showLocale(i18n.Locale.en);
      await pumpModal(tester, forcePrompt: true, scale: 2);
      expect(find.byType(CheckboxListTile), findsNothing);
      expect(find.text('Minimize'), findsOneWidget);
      final exit = find.text('Exit Tsundoku completely');
      await tester.ensureVisible(exit);
      await tester.pumpAndSettle();
      await tester.tap(exit);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Exit'));
      await tester.pumpAndSettle();
      expect(find.text('Exit').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
