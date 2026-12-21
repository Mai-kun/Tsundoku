import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/theme/visual_preferences.dart';
import 'package:tsundoku_flutter/shared/ui/modal.dart';

void main() {
  testWidgets(
    'a visible dialog follows brightness immediately and retains its draft and focus',
    (tester) async {
      const preferences = VisualPreferences(
        motion: MotionPreference.reduced,
        surface: SurfaceTreatment.deepBlack,
      );
      final light = TsundokuTheme.resolve(preferences, Brightness.light);
      final dark = TsundokuTheme.resolve(preferences, Brightness.dark);
      final focus = FocusNode();
      addTearDown(focus.dispose);
      var closes = 0;
      Widget mount(ThemeMode mode) => MaterialApp(
        theme: buildTsundokuTheme(tokens: light),
        darkTheme: buildTsundokuTheme(tokens: dark),
        themeMode: mode,
        themeAnimationDuration: Duration.zero,
        home: Scaffold(
          body: TsundokuModal(
            isOpen: true,
            onClose: () => closes++,
            child: TextField(focusNode: focus),
          ),
        ),
      );
      final modal = find.byType(TsundokuModal);
      final surface = find
          .descendant(of: modal, matching: find.byType(Material))
          .first;
      await tester.pumpWidget(mount(ThemeMode.light));
      final zoom = tester.widget<ScaleTransition>(
        find
            .descendant(of: modal, matching: find.byType(ScaleTransition))
            .first,
      );
      expect(zoom.scale.value, 1);
      expect(tester.widget<Material>(surface).color, light.bgOverlay);
      await tester.enterText(find.byType(TextField), 'Keep draft');
      await tester.pumpWidget(mount(ThemeMode.dark));
      expect(tester.widget<Material>(surface).color, dark.bgOverlay);
      expect(find.text('Keep draft'), findsOneWidget);
      expect(focus.hasFocus, isTrue);
      expect(closes, 0);
      focus.unfocus();
      await tester.pumpAndSettle();
      focus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(closes, 1);
    },
  );
}
