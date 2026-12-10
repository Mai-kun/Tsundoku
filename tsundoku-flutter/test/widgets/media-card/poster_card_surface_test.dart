import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/widgets/media-card/poster_card_surface.dart';

void main() {
  for (final scale in [1.25, 1.5]) {
    testWidgets(
      'keeps bright artwork out of rounded bottom corners at ${scale}x',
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
                    footer: SizedBox(height: 42),
                  ),
                ),
              ),
            ),
          ),
        );

        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(frame),
        );
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: scale);
          try {
            final pixels = (await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            ))!;
            int red(int x, int y) => pixels.getUint8(4 * (y * image.width + x));
            final center = image.width ~/ 2;
            expect(red(center, (10 * scale).round()), 255);
            expect(
              red(center, (72 * scale).round()),
              inInclusiveRange(240, 255),
            );
            expect(
              red(center, (107 * scale).round()),
              inInclusiveRange(130, 155),
            );
            expect(
              red(center, (142 * scale).round()),
              inInclusiveRange(31, 40),
            );
            for (
              var y = image.height - (12 * scale).ceil();
              y < image.height;
              y++
            ) {
              for (var x = 0; x < image.width; x++) {
                expect(
                  red(x, y),
                  lessThanOrEqualTo(red(center, y) + 8),
                  reason: 'Pixel ($x, $y)',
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
