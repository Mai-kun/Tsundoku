import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/widgets/media-card/card_title_block.dart';
import 'package:tsundoku_flutter/widgets/media-card/poster_card_surface.dart';

/// Widget-тесты `CardTitleBlock.svelte`: clamp-2 заголовок с Tooltip,
/// clamp-1 подзаголовок.
void main() {
  Future<void> pump(WidgetTester tester, String title, String subtitle) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Center(
            child: SizedBox(
              width: 200,
              child: CardTitleBlock(title: title, subtitle: subtitle),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('рендерит title и subtitle', (tester) async {
    await pump(tester, 'Норагами', 'Adachitoka');
    expect(find.text('Норагами'), findsOneWidget);
    expect(find.text('Adachitoka'), findsOneWidget);
  });

  testWidgets('title: clamp 2 строки; subtitle: clamp 1', (tester) async {
    await pump(tester, 'Длинное название', 'Подзаголовок');
    final title = tester.widget<Text>(find.text('Длинное название'));
    expect(title.maxLines, 2);
    final subtitle = tester.widget<Text>(find.text('Подзаголовок'));
    expect(subtitle.maxLines, 1);
  });

  testWidgets(
    'aligns scaled title slots and metadata after one, two or three lines',
    (tester) async {
      const titles = [
        'Short',
        'Two lines\nSecond line',
        'Three lines\nSecond\nThird',
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (index, title) in titles.indexed)
                    SizedBox(
                      width: 185,
                      height: 400,
                      child: PosterCardSurface(
                        borderRadius: BorderRadius.zero,
                        poster: SizedBox(key: ValueKey(index)),
                        footer: CardTitleBlock(
                          title: title,
                          subtitle: 'Author $index',
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );

      final firstCover = tester.getRect(find.byKey(const ValueKey(0)));
      final gap = TsundokuTheme.of(tester.element(find.text('Short'))).gap;
      for (final (index, title) in titles.indexed) {
        final subtitle = find.text('Author $index');
        expect(
          tester.getTopLeft(subtitle).dy,
          tester.getTopLeft(find.text('Author 0')).dy,
        );
        final cover = tester.getRect(find.byKey(ValueKey(index)));
        expect(cover.height, closeTo(firstCover.height, 1));
        expect(
          tester.getTopLeft(find.text(title)).dy - cover.bottom,
          closeTo(gap, .001),
        );
        expect(
          tester.getTopLeft(subtitle).dy -
              tester.getBottomLeft(find.text(title)).dy,
          closeTo(2, .001),
        );
      }
    },
  );

  testWidgets('Tooltip = titleTooltip: короткое название целиком', (
    tester,
  ) async {
    await pump(tester, 'Норагами', 'Adachitoka');
    final tooltip = tester.widget<Tooltip>(find.byType(Tooltip));
    expect(tooltip.message, 'Норагами');
  });

  testWidgets('Tooltip обрезает название >100 символов (97 + "...")', (
    tester,
  ) async {
    final long = 'а' * 120;
    await pump(tester, long, 'x');
    final tooltip = tester.widget<Tooltip>(find.byType(Tooltip));
    expect(tooltip.message, '${'а' * 97}...');
  });
}
