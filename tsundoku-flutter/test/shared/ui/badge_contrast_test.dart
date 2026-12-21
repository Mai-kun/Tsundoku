import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/theme/visual_preferences.dart';
import 'package:tsundoku_flutter/shared/ui/badge.dart';

void main() {
  testWidgets('status badges maintain text contrast after composition', (
    tester,
  ) async {
    for (final family in PaletteFamily.values) {
      for (final mode in Brightness.values) {
        final flavors =
            family == PaletteFamily.catppuccin && mode == Brightness.dark
            ? CatFlavor.values
            : const [CatFlavor.mocha];
        for (final flavor in flavors) {
          for (final surface in SurfaceTreatment.values) {
            if (mode == Brightness.light &&
                surface == SurfaceTreatment.deepBlack) {
              continue;
            }
            final th = TsundokuTheme.resolve(
              VisualPreferences(
                palette: family,
                flavor: flavor,
                surface: surface,
              ),
              mode,
            );
            await tester.pumpWidget(
              Theme(
                data: buildTsundokuTheme(tokens: th),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: ColoredBox(
                    color: th.bgCard,
                    child: Center(
                      child: Wrap(
                        children: [
                          for (final tone in BadgeTone.values)
                            TsundokuBadge(tone: tone, child: Text(tone.name)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
            for (final tone in BadgeTone.values) {
              final label = find.text(tone.name);
              final ink = DefaultTextStyle.of(tester.element(label))
                  .style
                  .color!;
              final container = tester.widget<Container>(
                find
                    .ancestor(of: label, matching: find.byType(Container))
                    .first,
              );
              final fill = (container.decoration! as BoxDecoration).color!;
              final surfaceColor = Color.alphaBlend(fill, th.bgCard);
              final a =
                  Color(Color.alphaBlend(ink, surfaceColor).toARGB32())
                      .computeLuminance() +
                  .05;
              final b = Color(surfaceColor.toARGB32()).computeLuminance() + .05;
              expect(
                a > b ? a / b : b / a,
                greaterThanOrEqualTo(4.5),
                reason: '$family $flavor $mode $surface $tone',
              );
            }
          }
        }
      }
    }
  });
}
