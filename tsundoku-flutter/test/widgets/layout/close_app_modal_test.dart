import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
  }) async {
    closed = 0;
    exitCalled = 0;
    toastShown = 0;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: CloseAppModal(
            forcePrompt: forcePrompt,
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
    expect(find.text('Применить'), findsOneWidget);
    expect(find.byType(TsundokuModal), findsOneWidget);
    expect(find.byType(TsundokuButton), findsNWidgets(2));
    expect(find.byType(CheckboxListTile), findsOneWidget);

    await tester.tap(find.text('Применить'));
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
      await tester.tap(find.text('Применить'));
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

      await tester.tap(find.text('Применить'));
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
      expect(
        find.textContaining('Окно открыто по нажатию кнопки завершения'),
        findsNothing,
      );

      await tester.tap(find.text('Запомнить мой выбор'));
      await tester.pump();
      await tester.tap(find.text('Полный выход из Tsundoku'));
      await tester.pump();
      await tester.tap(find.text('Применить'));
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
      expect(
        find.textContaining('Окно открыто по нажатию кнопки завершения'),
        findsOneWidget,
      );
      expect(find.textContaining('Настройки → Приложение'), findsOneWidget);

      await tester.tap(find.text('Полный выход из Tsundoku'));
      await tester.pump();
      await tester.tap(find.text('Применить'));
      await tester.pump();

      expect(
        container.read(uiSettingsProvider).onCloseAction,
        OnCloseActionPref.tray,
      );
    },
  );
}
