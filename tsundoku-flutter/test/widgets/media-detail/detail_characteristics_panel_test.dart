import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/ui/badge.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_characteristics_panel.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_types.dart';

void main() {
  testWidgets('large text stacks pairs and skips missing values', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Material(
            child: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(2)),
              child: Center(
                child: SizedBox(
                  width: 280,
                  child: DetailCharacteristicsPanel(
                    rows: [
                      SpecRow(label: 'Format', value: 'Novel'),
                      SpecRow(label: 'Status', value: 'Ongoing'),
                      null,
                      SpecRow(label: 'Author', value: 'Author name'),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final format = tester.getTopLeft(find.text('Format'));
    final status = tester.getTopLeft(find.text('Status'));
    final author = tester.getTopLeft(find.text('Author'));
    expect(status.dx, format.dx);
    expect(author.dx, format.dx);
    expect(status.dy, greaterThan(tester.getBottomLeft(find.text('Novel')).dy));
    expect(author.dy - status.dy, closeTo(status.dy - format.dy, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'genre chips keep padding without outlines and the facts divider has breathing room',
    (tester) async {
      SharedPreferences.setMockInitialValues({});

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Material(
              child: DetailCharacteristicsPanel(
                genres: ['adventure', 'fantasy'],
                rows: [SpecRow(label: 'Format', value: 'Game')],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final chips = find.byType(TsundokuBadge);
      expect(chips, findsNWidgets(2));
      for (final chip in chips.evaluate()) {
        final box = tester.widget<Container>(
          find.descendant(
            of: find.byElementPredicate((element) => element == chip),
            matching: find.byType(Container),
          ),
        );
        final decoration = box.decoration! as BoxDecoration;
        expect(decoration.border, isNull);
        expect(decoration.color, isNull);
        expect(
          box.padding,
          const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        );
      }

      final wrap = find.ancestor(of: chips.first, matching: find.byType(Wrap));
      final divider = find.byType(Divider);
      expect(tester.getTopLeft(divider).dy - tester.getBottomLeft(wrap).dy, 14);
      expect(
        tester.getTopLeft(find.text('Format')).dy -
            tester.getBottomLeft(divider).dy,
        14,
      );
    },
  );
}
