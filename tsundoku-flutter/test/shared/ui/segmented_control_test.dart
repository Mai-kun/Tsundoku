import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/ui/segmented_control.dart';

void main() {
  testWidgets(
    'checking a segment and moving focus keep both touch targets stable',
    (tester) async {
      var selected = 1;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTsundokuTheme(),
          home: Scaffold(
            body: MediaQuery(
              data: const MediaQueryData(disableAnimations: true),
              child: StatefulBuilder(
                builder: (context, update) => TsundokuSegmentedControl<int>(
                  expand: true,
                  showCheckmark: true,
                  value: selected,
                  options: const [
                    SegmentedOption(value: 1, label: 'One'),
                    SegmentedOption(value: 2, label: 'Two'),
                  ],
                  onChanged: (value) => update(() => selected = value),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final options = find.byType(InkWell);
      final first = tester.getRect(options.first);
      final second = tester.getRect(options.last);
      final initialLabel = tester.getRect(find.text('Two'));
      expect(first.height, greaterThanOrEqualTo(Workspace.touch));
      expect(first.height, second.height);
      BoxDecoration? outline(Finder option) {
        final box = find.descendant(
          of: option,
          matching: find.byType(Container),
        );
        return tester.widget<Container>(box.first).foregroundDecoration
            as BoxDecoration?;
      }

      expect(outline(options.first), isNull);
      for (var i = 0; i < 2; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
      }
      expect(outline(options.last)?.border?.top.width, Workspace.focusWidth);
      expect(tester.getRect(find.text('Two')), initialLabel);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(selected, 2);
      expect(find.text('✓ Two'), findsOneWidget);
      expect(tester.getRect(options.first), first);
      expect(tester.getRect(options.last), second);
      expect(find.byType(AnimatedPositioned), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('pending methods expose disabled segments without activation', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TsundokuSegmentedControl<String>(
            value: 'a',
            enabled: false,
            options: const [
              SegmentedOption(value: 'a', label: 'One'),
              SegmentedOption(value: 'b', label: 'Two'),
            ],
            onChanged: (_) => fail('disabled option changed'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Two'), warnIfMissed: false);
    expect(
      tester.getSemantics(find.text('Two')),
      isSemantics(
        isEnabled: false,
        hasTapAction: false,
        label: 'Two',
        isButton: true,
        hasEnabledState: true,
        hasSelectedState: true,
      ),
    );
  });

  testWidgets('instant selection moves the visible highlight in one frame', (
    tester,
  ) async {
    var selected = 'first';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => TsundokuSegmentedControl<String>(
              animateSelection: false,
              activeColor: Colors.indigo,
              value: selected,
              options: const [
                SegmentedOption(value: 'first', label: 'First'),
                SegmentedOption(value: 'second', label: 'Second'),
              ],
              onChanged: (value) => setState(() => selected = value),
            ),
          ),
        ),
      ),
    );

    final active = find.byWidgetPredicate(
      (widget) =>
          widget is DecoratedBox &&
          widget.decoration is BoxDecoration &&
          (widget.decoration as BoxDecoration).color == Colors.indigo,
    );
    expect(
      find.ancestor(of: find.text('First'), matching: active),
      findsOneWidget,
    );
    await tester.tap(find.text('Second'));
    await tester.pump();
    expect(
      find.ancestor(of: find.text('Second'), matching: active),
      findsOneWidget,
    );
    expect(
      find.ancestor(of: find.text('First'), matching: active),
      findsNothing,
    );
  });

  testWidgets(
    'TsundokuSegmentedControl: selects item and stays compact by default',
    (tester) async {
      String selected = 'opt1';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: StatefulBuilder(
                builder: (context, setState) {
                  return TsundokuSegmentedControl<String>(
                    value: selected,
                    options: const [
                      SegmentedOption(value: 'opt1', label: 'First'),
                      SegmentedOption(value: 'opt2', label: 'Second'),
                    ],
                    onChanged: (val) {
                      setState(() => selected = val);
                    },
                  );
                },
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify both items rendered
      expect(find.text('First'), findsOneWidget);
      expect(find.text('Second'), findsOneWidget);

      BoxBorder? marker(String label) {
        final option = find.ancestor(
          of: find.text(label),
          matching: find.byType(InkWell),
        );
        final box = tester.firstWidget<Container>(
          find.descendant(of: option, matching: find.byType(Container)),
        );
        return (box.foregroundDecoration as BoxDecoration?)?.border;
      }

      expect(marker('First')?.top, BorderSide.none);
      expect(marker('First')?.bottom.style, BorderStyle.solid);
      expect(marker('Second'), isNull);

      // Verify root Row of segmented control has MainAxisSize.min (expand is false)
      final rootRow = tester.widget<Row>(
        find
            .descendant(
              of: find.byType(TsundokuSegmentedControl<String>),
              matching: find.byType(Row),
            )
            .first,
      );
      expect(rootRow.mainAxisSize, MainAxisSize.min);

      // Tap Second
      await tester.tap(find.text('Second'));
      await tester.pumpAndSettle();

      expect(selected, 'opt2');
      expect(marker('First'), isNull);
      expect(marker('Second')?.bottom.style, BorderStyle.solid);
    },
  );

  testWidgets(
    'TsundokuSectionHeader: preserves casing and uses the section text style',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: TsundokuSectionHeader('Navigation tools')),
        ),
      );

      await tester.pumpAndSettle();

      final heading = find.text('Navigation tools');
      final text = tester.widget<Text>(heading);
      expect(
        text.style,
        Theme.of(tester.element(heading)).textTheme.titleMedium,
      );
    },
  );
}
