import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/ui/button.dart';

/// Widget/golden-тесты `Button.svelte` (варианты/размеры/loading/hold-fill).
void main() {
  Future<void> pump(
    WidgetTester tester, {
    ButtonVariant variant = ButtonVariant.secondary,
    ButtonSize size = ButtonSize.md,
    bool loading = false,
    bool iconOnly = false,
    double? holdProgress,
    bool disabled = false,
    VoidCallback? onPressed,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: TsundokuButton(
            variant: variant,
            size: size,
            loading: loading,
            iconOnly: iconOnly,
            holdProgress: holdProgress,
            disabled: disabled,
            onPressed: onPressed,
            child: const Text('OK'),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('tap: onPressed вызывается', (tester) async {
    var pressed = 0;
    await pump(tester, onPressed: () => pressed++);
    await tester.tap(find.byType(TsundokuButton));
    expect(pressed, 1);
  });

  testWidgets('loading: кнопка disabled, спиннер показан', (tester) async {
    var pressed = 0;
    await pump(tester, loading: true, onPressed: () => pressed++);
    await tester.tap(find.byType(TsundokuButton), warnIfMissed: false);
    expect(pressed, 0);
  });

  testWidgets('disabled: onPressed не вызывается', (tester) async {
    var pressed = 0;
    await pump(tester, disabled: true, onPressed: () => pressed++);
    await tester.tap(find.byType(TsundokuButton), warnIfMissed: false);
    expect(pressed, 0);
  });

  testWidgets(
    'secondary actions gain a keyboard ring without shifting the label',
    (tester) async {
      await pump(tester, onPressed: () {});
      final button = find.byType(TsundokuButton);
      final material = find.descendant(
        of: button,
        matching: find.byType(Material),
      );
      BorderSide edge() =>
          (tester.widget<Material>(material).shape! as RoundedRectangleBorder)
              .side;

      final bounds = tester.getRect(button);
      final label = tester.getRect(find.text('OK'));
      expect(edge(), BorderSide.none);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(edge().style, BorderStyle.solid);
      expect(edge().width, greaterThan(0));
      expect(tester.getRect(button), bounds);
      expect(tester.getRect(find.text('OK')), label);
      await pump(tester, disabled: true, onPressed: () {});
      expect(edge(), BorderSide.none);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );

  testWidgets('holdProgress fill: FractionallySizedBox отрисован', (
    tester,
  ) async {
    await pump(tester, holdProgress: 0.5);
    final fill = find.byType(FractionallySizedBox);
    expect(fill, findsOneWidget);
    expect(tester.getSize(fill).height, 2);
    expect(tester.widget<FractionallySizedBox>(fill).widthFactor, .5);
  });

  testWidgets('iconOnly: квадрат минимальной ширины = высоте', (tester) async {
    await pump(tester, iconOnly: true, size: ButtonSize.md);
    final target =
        Theme.of(tester.element(find.byType(TsundokuButton))).platform ==
            TargetPlatform.android
        ? 48.0
        : 36.0;
    final container = tester.widget<Container>(
      find.byWidgetPredicate(
        (w) => w is Container && w.constraints?.minWidth == target,
      ),
    );
    expect(container.constraints!.minHeight, target);
  });

  testWidgets('golden: primary/md at natural size', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTsundokuTheme(),
        home: Center(
          child: RepaintBoundary(
            child: TsundokuButton(
              variant: ButtonVariant.primary,
              onPressed: () {},
              child: const Text('OK'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await expectLater(
      find.byType(TsundokuButton),
      matchesGoldenFile('goldens/button_primary_md.png'),
    );
  });

  testWidgets('golden: danger + holdProgress 0.6', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(1440, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTsundokuTheme(),
        home: Center(
          child: RepaintBoundary(
            child: TsundokuButton(
              variant: ButtonVariant.danger,
              holdProgress: 0.6,
              onPressed: () {},
              child: const Text('Удалить'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await expectLater(
      find.byType(TsundokuButton),
      matchesGoldenFile('goldens/button_danger_hold.png'),
    );
  });
}
