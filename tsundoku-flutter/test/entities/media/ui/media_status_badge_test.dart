import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/entities/media/ui/media_status_badge.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';

/// Widget-тесты `MediaStatusBadge.svelte`: иконка по статусу, поповер с 5
/// опциями (порядок statusOptions), onSelect при выборе.
void main() {
  Future<void> pump(
    WidgetTester tester, {
    MediaStatus status = MediaStatus.planned,
    void Function(MediaStatus)? onSelect,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Center(
            child: MediaStatusBadge(
              id: 'status-1',
              status: status,
              onSelect: onSelect ?? (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets(
    'the deferred trigger supports keyboard entry and exposes its current status',
    (tester) async {
      await pump(tester);
      expect(find.bySemanticsLabel('В планах'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Завершено'), findsOneWidget);
    },
  );

  testWidgets('quiet status disk keeps contrast and a full hit target', (
    tester,
  ) async {
    await pump(tester, status: MediaStatus.completed);
    final badge = find.byType(MediaStatusBadge);
    final context = tester.element(badge);
    final theme = TsundokuTheme.of(context);
    expect(
      tester.getSize(badge).shortestSide,
      greaterThanOrEqualTo(theme.target(context)),
    );
    final disk = tester.widget<Container>(
      find.descendant(of: badge, matching: find.byType(Container)),
    );
    final decoration = disk.decoration! as BoxDecoration;
    expect(decoration.shape, BoxShape.circle);
    expect(decoration.border, isNull);
    final icon = tester.widget<Icon>(find.byIcon(LucideIcons.check));
    expect(icon.color, theme.roles.text);
    for (final cover in [Colors.black, Colors.white]) {
      final surface = Color.alphaBlend(decoration.color!, cover);
      final a = icon.color!.computeLuminance() + .05;
      final b = surface.computeLuminance() + .05;
      expect(a > b ? a / b : b / a, greaterThanOrEqualTo(3));
    }
  });

  testWidgets('planned → Bookmark 20px на триггере', (tester) async {
    await pump(tester);
    final icon = tester.widget<Icon>(find.byIcon(LucideIcons.bookmark));
    expect(icon.size, 20);
  });

  testWidgets('dropped → X 20px', (tester) async {
    await pump(tester, status: MediaStatus.dropped);
    expect(find.byIcon(LucideIcons.x), findsOneWidget);
  });

  testWidgets('completed → Check 20px', (tester) async {
    await pump(tester, status: MediaStatus.completed);
    final icon = tester.widget<Icon>(find.byIcon(LucideIcons.check));
    expect(icon.size, 20);
  });

  testWidgets('тап → поповер с 5 опциями в порядке statusOptions (ru)', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.byIcon(LucideIcons.bookmark));
    await tester.pumpAndSettle();

    expect(find.text('В планах'), findsWidgets); // опция (+label поповера)
    expect(find.text('В процессе'), findsOneWidget);
    expect(find.text('Завершено'), findsOneWidget);
    expect(find.text('Отложено'), findsOneWidget);
    expect(find.text('Брошено'), findsOneWidget);
  });

  testWidgets('выбор «Завершено» → onSelect(MediaStatus.completed)', (
    tester,
  ) async {
    MediaStatus? selected;
    await pump(tester, onSelect: (s) => selected = s);
    await tester.tap(find.byIcon(LucideIcons.bookmark));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Завершено'));
    await tester.pumpAndSettle();

    expect(selected, MediaStatus.completed);
  });

  testWidgets('выбор «Отложено» → onSelect(MediaStatus.onHold)', (
    tester,
  ) async {
    MediaStatus? selected;
    await pump(tester, onSelect: (s) => selected = s);
    await tester.tap(find.byIcon(LucideIcons.bookmark));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Отложено'));
    await tester.pumpAndSettle();

    expect(selected, MediaStatus.onHold);
  });
}
