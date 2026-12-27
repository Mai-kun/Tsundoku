import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/ui/popover_menu.dart';

void main() {
  testWidgets('menu fades both ways and closing options stop accepting taps', (
    tester,
  ) async {
    final chosen = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: TsundokuPopoverMenu<int>(
              id: 'motion',
              label: 'Motion',
              selected: 1,
              options: const [PopoverOption(value: 1, label: 'Choice')],
              onSelect: chosen.add,
              trigger: (_, _) => const Text('Open'),
            ),
          ),
        ),
      ),
    );
    final item = find.text('Choice');
    double opacity() => tester
        .widget<FadeTransition>(
          find.ancestor(of: item, matching: find.byType(FadeTransition)).first,
        )
        .opacity
        .value;
    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 45));
    expect(opacity(), inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(opacity(), 1);
    final center = tester.getCenter(item);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 45));
    expect(opacity(), inExclusiveRange(0, 1));
    await tester.tapAt(center);
    expect(chosen, isEmpty);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(item);
    await tester.pumpAndSettle();
    expect(chosen, [1]);
    expect(item, findsNothing);
  });

  for (final replace in [false, true]) {
    testWidgets('one popover tab stop and focus return, replace=$replace', (
      tester,
    ) async {
      final child = FocusNode();
      final next = FocusNode();
      addTearDown(child.dispose);
      addTearDown(next.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                TsundokuPopoverMenu<int>(
                  id: 'choices',
                  label: 'Choices',
                  selected: 1,
                  options: const [PopoverOption(value: 1, label: 'First')],
                  onSelect: (_) {},
                  trigger: (_, state) => replace && state.isOpen
                      ? const Text('Close')
                      : Focus(focusNode: child, child: const Text('Open')),
                ),
                Focus(focusNode: next, child: const Text('Next')),
              ],
            ),
          ),
        ),
      );
      final trigger = tester.widget<InkWell>(find.byType(InkWell)).focusNode!;
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(trigger.hasPrimaryFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(next.hasPrimaryFocus, isTrue);

      child.requestFocus();
      await tester.pumpAndSettle();
      expect(child.hasPrimaryFocus, isTrue);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('First'), findsOneWidget);
      expect(child.hasFocus, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('First'), findsNothing);
      expect(trigger.hasPrimaryFocus, replace);
      expect(child.hasPrimaryFocus, !replace);
    });
  }
}
