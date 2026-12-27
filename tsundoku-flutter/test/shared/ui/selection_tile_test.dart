import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/ui/selection_tile.dart';

void main() {
  final tiles = find.byType(SelectionTile);
  final roles = TsundokuTheme.obsidian.roles;

  Material surface(WidgetTester tester, int index) => tester.widget<Material>(
    find.descendant(of: tiles.at(index), matching: find.byType(Material)).first,
  );

  Future<void> pumpTiles(
    WidgetTester tester,
    VoidCallback onTap, {
    double width = 720,
    double scale = 1,
    bool equalHeights = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: width,
                child: SelectionTileGroup(
                  equalHeights: equalHeights,
                  children: [
                    SelectionTile(
                      title: 'MangaLib',
                      description: 'Read',
                      selected: true,
                      multiple: true,
                      onTap: onTap,
                    ),
                    SelectionTile(
                      title: 'AnimeLib',
                      description: 'A much longer description that wraps on several lines',
                      selected: false,
                      multiple: true,
                      onTap: onTap,
                    ),
                    const SelectionTile(
                      title: 'Disabled',
                      icon: LucideIcons.archive,
                      selected: false,
                      onTap: null,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('source grids align wrapped labels across partial rows', (
    tester,
  ) async {
    int taps = 0;
    for (final width in [460.0, 300.0]) {
      await pumpTiles(tester, () => taps++, width: width, equalHeights: true);
      expect(
        tester.getTopLeft(tiles.last).dy,
        greaterThan(tester.getTopLeft(tiles.first).dy),
      );
      final height = tester.getSize(tiles.at(1)).height;
      expect(tester.getSize(tiles.first).height, height);
      expect(tester.getSize(tiles.last).height, height);
      expect(tester.takeException(), isNull);
      await tester.tap(tiles.at(1));
      await tester.tap(tiles.last);
      await tester.pumpAndSettle();
    }
    expect(taps, 2);
  });

  testWidgets(
    'selection persists through hover, focus and keyboard activation',
    (tester) async {
      int taps = 0;
      await pumpTiles(tester, () => taps++);
      final initial = tester.getRect(tiles.first);
      expect(initial.height, tester.getSize(tiles.at(1)).height);
      expect(initial.height, tester.getSize(tiles.last).height);
      expect(surface(tester, 0).color, roles.selected);
      expect(surface(tester, 1).color, roles.card);
      expect(
        tester.getSemantics(find.text('MangaLib')),
        isSemantics(
          isInMutuallyExclusiveGroup: false,
          isChecked: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.text('Disabled')),
        isSemantics(
          isInMutuallyExclusiveGroup: true,
          isChecked: false,
          isEnabled: false,
          hasTapAction: false,
        ),
      );
      expect(find.byIcon(LucideIcons.squareCheck), findsOneWidget);
      expect(find.byIcon(LucideIcons.square), findsOneWidget);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(tester.getCenter(tiles.at(1)));
      await tester.pumpAndSettle();
      expect(surface(tester, 0).color, roles.selected);
      expect(surface(tester, 1).color, roles.subtle);
      BorderSide edge(int index) =>
          (surface(tester, index).shape! as RoundedRectangleBorder).side;
      expect(edge(0), BorderSide.none);
      expect(edge(1).color, roles.line);
      expect(find.byIcon(LucideIcons.squareCheck), findsOneWidget);
      await mouse.moveTo(tester.getCenter(tiles.first));
      await tester.pumpAndSettle();
      expect(surface(tester, 0).color, roles.selected);
      expect(edge(0), BorderSide.none);
      expect(surface(tester, 1).color, roles.card);
      await mouse.moveTo(tester.getCenter(tiles.last));
      await tester.pumpAndSettle();
      expect(surface(tester, 2).color, roles.card);
      expect(
        tester.widget<Text>(find.text('Disabled')).style?.color,
        roles.disabled,
      );
      await mouse.removePointer();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final shape = surface(tester, 0).shape! as RoundedRectangleBorder;
      expect(shape.side.color, roles.ring);
      expect(shape.side.width, Workspace.focusWidth);
      expect(tester.getRect(tiles.first), initial);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(taps, 1);
      await tester.tap(tiles.last);
      await tester.pumpAndSettle();
      expect(taps, 1);
    },
  );

  testWidgets('large text reflows into content-sized touch targets', (
    tester,
  ) async {
    int taps = 0;
    await pumpTiles(tester, () => taps++, width: 288, scale: 2);
    final first = tester.getRect(tiles.first);
    final second = tester.getRect(tiles.at(1));
    expect(first.height, greaterThanOrEqualTo(Workspace.touch));
    expect(second.top, greaterThan(first.bottom));
    expect(second.height, greaterThan(first.height));
    expect(second.left, first.left);
    await tester.ensureVisible(tiles.at(1));
    await tester.tap(tiles.at(1));
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
