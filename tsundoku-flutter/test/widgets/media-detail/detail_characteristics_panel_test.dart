import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/ui/badge.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_characteristics_panel.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_types.dart';

void main() {
  testWidgets(
    'genre chips use outlines and the facts divider has breathing room',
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
        expect(decoration.border, isNotNull);
        expect(decoration.color, isNull);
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
