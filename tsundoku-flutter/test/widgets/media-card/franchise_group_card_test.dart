import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/widgets/media-card/card_types.dart';
import 'package:tsundoku_flutter/widgets/media-card/franchise_group_card.dart';
import 'package:tsundoku_flutter/widgets/media-card/media_card.dart';

void main() {
  testWidgets('a group renders a layered poster and opens its own card', (
    tester,
  ) async {
    final item = MediaItem.fromJson({
      'id': 'adcd7d0e-33a0-4b17-bb77-3dae39dd0025',
      'franchiseId': 'adcd7d0e-33a0-4b17-bb77-3dae39dd0025',
      'title': 'A reading cycle',
      'type': 'book',
      'status': 1,
      'createdAt': '2026-01-01T00:00:00Z',
      'isGroup': true,
      'memberCount': 13,
    });
    MediaItem? opened;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: Scaffold(
            body: SizedBox(
              width: 150,
              child: MediaCard(
                props: MediaCardProps(
                  item: item,
                  onOpen: (item) => opened = item,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.byType(FranchiseGroupCard), findsOneWidget);
    expect(
      find.byKey(const ValueKey('franchise-poster-layer-0')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('franchise-poster-layer-1')),
      findsOneWidget,
    );
    expect(find.byIcon(LucideIcons.layers), findsOneWidget);
    expect(find.text('13'), findsOneWidget);
    await tester.tap(find.text('A reading cycle'));
    expect(opened, same(item));
  });
}
