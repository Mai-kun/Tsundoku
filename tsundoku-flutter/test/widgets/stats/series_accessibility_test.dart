import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/theme/visual_preferences.dart';
import 'package:tsundoku_flutter/widgets/stats/chart_colors.dart';
import 'package:tsundoku_flutter/widgets/stats/monthly_activity_chart.dart';

void main() {
  test('six category marks persist across theme and surface changes', () {
    for (final family in PaletteFamily.values) {
      for (final mode in Brightness.values) {
        for (final surface in SurfaceTreatment.values) {
          final th = TsundokuTheme.resolve(
            VisualPreferences(palette: family, surface: surface),
            mode,
          );
          final colors = {
            'book',
            'manga',
            'anime',
            'movie',
            'game',
            'series',
          }.map((kind) => mediaSeries(th, kind)).toSet();
          expect(colors, hasLength(6));
          for (final color in colors) {
            final a = color.computeLuminance() + .05;
            final b = th.bgCard.computeLuminance() + .05;
            expect(
              a > b ? a / b : b / a,
              greaterThanOrEqualTo(3),
              reason: '$family $surface $mode $color',
            );
          }
        }
      }
    }
  });

  testWidgets(
    'monthly values stay readable and focusable at 320 with large text',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: buildTsundokuTheme(
              tokens: TsundokuTheme.resolve(
                const VisualPreferences(surface: SurfaceTreatment.deepBlack),
                Brightness.dark,
              ),
            ),
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: Material(
                child: SingleChildScrollView(
                  child: Align(
                    child: SizedBox(
                      width: 320,
                      child: MonthlyActivityChart(
                        completions: [
                          for (var i = 1; i <= 12; i++)
                            MonthlyCompletionItem(
                              monthYear: '2025-${i.toString().padLeft(2, '0')}',
                              count: i,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(Focus.of(tester.element(find.text('1'))).hasFocus, isTrue);
      expect(find.text('12'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
