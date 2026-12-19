import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/features/update-progress/status_promotion_toast.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/toast.dart';
import 'package:tsundoku_flutter/widgets/layout/toast_container.dart';

void main() {
  Future<void> tabTo(WidgetTester tester, Finder target) async {
    for (var i = 0; i < 8; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      if (Focus.maybeOf(tester.element(target))?.hasPrimaryFocus ?? false) {
        return;
      }
    }
    fail('Tab could not reach $target');
  }

  Future<ProviderContainer> showPromotion(
    WidgetTester tester,
    List<String> calls,
  ) async {
    final container = ProviderContainer.test();
    final store = container.read(toastStoreProvider.notifier);
    notifyAutoInProgress(
      MediaItem.fromJson({
        'id': 'first',
        'type': 'book',
        'title': 'First',
        'status': 1,
        'createdAt': '2024-01-01T00:00:00Z',
      }),
      MediaStatus.planned,
      handlers: StatusPromotionHandlers(
        undo: () => calls.add('undo'),
        keepStatus: () => calls.add('keep'),
      ),
      show: (spec) => store.show(statusPromotionOptions(spec)),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Material(child: ToastContainer())),
      ),
    );
    await tester.pump();
    return container;
  }

  for (final expanded in [false, true]) {
    for (final undo in [true, false]) {
      final label = undo ? 'Откатить' : 'Не менять статус';
      testWidgets('F17a Tab activates $label, expanded=$expanded', (
        tester,
      ) async {
        final calls = <String>[];
        await showPromotion(tester, calls);
        if (expanded) {
          await tester.tap(find.byIcon(LucideIcons.chevronDown));
          await tester.pumpAndSettle();
        }
        final button = expanded
            ? find.text(label)
            : find.byIcon(undo ? LucideIcons.rotateCw : LucideIcons.tag);
        await tabTo(tester, button);
        await tester.pump(const Duration(seconds: 9));
        expect(button, findsOneWidget);
        expect(
          tester.getSemantics(find.bySemanticsLabel(label)),
          containsSemantics(isButton: true, hasTapAction: true),
        );
        expect(calls, isEmpty);
        await tester.sendKeyEvent(
          undo ? LogicalKeyboardKey.enter : LogicalKeyboardKey.space,
        );
        await tester.pump();
        expect(calls, [undo ? 'undo' : 'keep']);
        expect(button, findsNothing);
      });
    }
  }

  testWidgets('F17a profile reset invalidates the focused action immediately', (
    tester,
  ) async {
    final calls = <String>[];
    final container = await showPromotion(tester, calls);
    await tabTo(tester, find.byIcon(LucideIcons.rotateCw));
    container.invalidate(toastStoreProvider);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(calls, isEmpty);
    expect(find.byIcon(LucideIcons.rotateCw), findsNothing);
  });

  testWidgets('F17a card focus pauses expiry until focus leaves', (
    tester,
  ) async {
    final calls = <String>[];
    await showPromotion(tester, calls);
    final expand = find.byIcon(LucideIcons.chevronDown);
    await tabTo(tester, expand);
    await tester.pump(const Duration(seconds: 9));
    expect(expand, findsOneWidget);
    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    expect(expand, findsNothing);
    expect(calls, isEmpty);
  });
}
