import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/ui/segmented_control.dart';

void main() {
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
