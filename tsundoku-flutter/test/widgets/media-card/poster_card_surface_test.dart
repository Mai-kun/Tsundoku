import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/widgets/media-card/poster_card_surface.dart';

void main() {
  for (final scale in [1.25, 1.5]) {
    testWidgets(
      'keeps the bottom of bright artwork intact and the separate caption clear at ${scale}x',
      (tester) async {
        const frame = ValueKey('poster-surface-frame');
        await tester.pumpWidget(
          const MaterialApp(
            home: Center(
              child: RepaintBoundary(
                key: frame,
                child: SizedBox(
                  width: 96.5,
                  height: 144.5,
                  child: PosterCardSurface(
                    borderRadius: BorderRadius.all(Radius.circular(12)),
                    poster: ColoredBox(color: Colors.white),
                    footer: SizedBox(
                      height: 42,
                      child: ColoredBox(color: Colors.black),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(frame),
        );
        final cover = tester.getRect(
          find.descendant(
            of: find.byType(PosterCardSurface),
            matching: find.byType(ClipRRect),
          ),
        );
        final origin = tester.getTopLeft(find.byKey(frame));
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: scale);
          try {
            final pixels = (await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            ))!;
            int red(int x, int y) => pixels.getUint8(4 * (y * image.width + x));
            final center = image.width ~/ 2;
            final bottom = ((cover.bottom - origin.dy) * scale).floor();
            expect(red(center, (10 * scale).round()), 255);
            expect(red(center, bottom - 2), 255);
            expect(red(0, bottom - 2), 0);
            expect(red(image.width - 1, bottom - 2), 0);
            for (var y = bottom + 2; y < image.height; y++) {
              for (var x = 0; x < image.width; x++) {
                expect(
                  red(x, y),
                  0,
                  reason: 'Artwork leaked into the caption at ($x,$y)',
                );
              }
            }
          } finally {
            image.dispose();
          }
        });
      },
    );
  }
}
