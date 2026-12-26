import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/entities/media/ui/media_score_badge.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/widgets/media-card/card_title_block.dart';
import 'package:tsundoku_flutter/widgets/media-card/card_types.dart';
import 'package:tsundoku_flutter/widgets/media-card/franchise_group_card.dart';
import 'package:tsundoku_flutter/widgets/media-card/media_card.dart';
import 'package:tsundoku_flutter/widgets/media-card/poster_card_surface.dart';

void main() {
  for (final rated in [false, true]) {
    testWidgets(
      'a layered poster keeps blur, count and rating clear (rated $rated)',
      (tester) async {
        final item = MediaItem.fromJson({
          'id': 'adcd7d0e-33a0-4b17-bb77-3dae39dd0025',
          'franchiseId': 'adcd7d0e-33a0-4b17-bb77-3dae39dd0025',
          'title': 'A reading cycle',
          'type': 'book',
          'status': 1,
          'createdAt': '2026-01-01T00:00:00Z',
          'isGroup': true,
          'memberCount': 13,
          if (rated) 'userRating': 10.0,
          'isCoverBlurred': true,
          'coverMediaId': '54cfb11c-8f4b-4ee9-8077-841dc665c122',
        });
        MediaItem? opened;
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: buildTsundokuTheme(),
              home: Scaffold(
                body: SizedBox(
                  width: rated ? 136 : 150,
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
        final control = find.byIcon(LucideIcons.eyeOff).hitTestable();
        expect(control, findsNothing);
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(
          location: tester.getCenter(find.byType(FranchiseGroupCard)),
        );
        await tester.pumpAndSettle();
        expect(control, findsOneWidget);
        if (rated) {
          expect(
            tester.getTopLeft(control).dy,
            greaterThan(tester.getBottomLeft(find.text('13')).dy),
          );
          expect(
            tester.getTopLeft(control).dy,
            greaterThan(tester.getBottomLeft(find.byType(MediaScoreBadge)).dy),
          );
        } else {
          expect(
            tester.getTopRight(control).dx,
            lessThan(tester.getTopLeft(find.byIcon(LucideIcons.layers)).dx),
          );
        }
        await mouse.removePointer();
        await tester.pumpAndSettle();
        await tester.tap(find.text('A reading cycle'));
        expect(opened, same(item));
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }

  testWidgets(
    'group and regular posters align artwork and titles, with metadata directly below each title',
    (tester) async {
      MediaItem book(String title, Map<String, Object?> details) =>
          MediaItem.fromJson({
            'id': title,
            'type': 'book',
            'title': title,
            'status': 1,
            'createdAt': '2026-01-01T00:00:00Z',
            ...details,
          });
      final items = [
        book('Cycle', {
          'isGroup': true,
          'memberCount': 3,
          'userRating': 7.5,
          'sumCurrent': 4,
          'sumTotal': 12,
        }),
        book('Long book title\nSecond line\nHidden third line', {
          'author': 'An author',
          'score': 8,
          'currentPage': 7,
          'totalPages': 9,
        }),
      ];
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final item in items)
                    SizedBox(
                      width: 160,
                      child: MediaCard(
                        props: MediaCardProps(item: item, showProgress: true),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );

      final surfaces = find.byType(PosterCardSurface);
      expect(
        tester.getRect(surfaces.first).top,
        tester.getRect(surfaces.last).top,
      );
      expect(
        tester.getRect(surfaces.first).bottom,
        tester.getRect(surfaces.last).bottom,
      );
      final titles = items.map((item) => find.text(item.title)).toList();
      expect(
        tester.getTopLeft(titles.first).dy,
        tester.getTopLeft(titles.last).dy,
      );
      final scores = find.byType(MediaScoreBadge);
      expect(scores, findsNWidgets(2));
      expect(
        tester.getCenter(scores.first).dy,
        tester.getCenter(scores.last).dy,
      );
      final readouts = find.byType(CardProgressReadout);
      final meters = find.byType(LinearProgressIndicator);
      for (final pair in [readouts, meters]) {
        expect(pair, findsNWidgets(2));
        expect(
          tester.getTopLeft(pair.first).dy,
          tester.getTopLeft(pair.last).dy,
        );
        expect(tester.getSize(pair.first), tester.getSize(pair.last));
      }
      expect(
        tester.getTopLeft(find.text('33%')).dy,
        tester.getTopLeft(find.text('77%')).dy,
      );
      final before = tester.getRect(readouts.last);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(surfaces.last));
      await tester.pumpAndSettle();
      final plus = find.byIcon(LucideIcons.plus).hitTestable();
      expect(plus, findsOneWidget);
      expect(
        tester.getBottomLeft(plus).dy,
        lessThan(tester.getTopLeft(titles.last).dy),
      );
      expect(tester.getRect(readouts.last), before);
      expect(find.text('77%').hitTestable(), findsOneWidget);
      await mouse.removePointer();
      await tester.pumpAndSettle();
      expect(plus, findsNothing);
      expect(tester.getRect(readouts.last), before);
      final count = tester
          .widget<CardTitleBlock>(find.byType(CardTitleBlock).first)
          .subtitle;
      expect(
        tester.getTopLeft(find.text('4 / 12')).dy,
        tester.getTopLeft(find.text('33%')).dy,
      );
      for (final (index, label) in [count, 'An author'].indexed) {
        expect(
          tester.getTopLeft(find.text(label)).dy -
              tester.getBottomLeft(titles[index]).dy,
          closeTo(2, 0.001),
        );
      }
    },
  );
}
