import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_page_layout.dart';

void main() {
  testWidgets('only a stacked sidebar takes over the detail title', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final (width, sidebar, stacked) in [
      (390.0, true, true),
      (390.0, false, false),
      (1440.0, true, false),
    ]) {
      await tester.binding.setSurfaceSize(Size(width, 800));
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTsundokuTheme(),
          home: DetailPageLayout(
            padding: const EdgeInsets.all(16),
            header: const SizedBox(height: 48),
            sidebar: sidebar ? const SizedBox(height: 216) : null,
            content: Builder(
              builder: (context) => Text(
                DetailPageLayout.isStacked(context) ? 'stacked' : 'regular',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(stacked ? 'stacked' : 'regular'), findsOneWidget);
    }
  });

  for (final width in [800.0, 1280.0]) {
    testWidgets('keeps the scrollbar clear of detail cards at $width', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(Size(width, 600));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      const card = ValueKey('detail-card');
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTsundokuTheme().copyWith(
            platform: TargetPlatform.windows,
          ),
          home: const DetailPageLayout(
            padding: EdgeInsets.fromLTRB(24, 20, 24, 24),
            header: SizedBox(height: 32),
            sidebar: SizedBox(height: 500),
            content: SizedBox(key: card, height: 1100),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final scrollbar = find.byType(Scrollbar);
      expect(scrollbar, findsOneWidget);
      final context = tester.element(scrollbar);
      final thickness = ScrollbarTheme.of(context).thickness!.resolve({})!;
      expect(thickness, 4);
      final trackStart = tester.getTopRight(scrollbar).dx - thickness;
      expect(trackStart - tester.getTopRight(find.byKey(card)).dx, 20);
    });
  }
}
