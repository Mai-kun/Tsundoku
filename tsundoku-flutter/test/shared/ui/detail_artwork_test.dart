import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/ui/detail_artwork.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_image.dart';

Uint8List _pixels(List<int> pixel, [int count = 1024]) =>
    Uint8List.fromList([for (var i = 0; i < count; i++) ...pixel]);

void main() {
  const red = [255, 0, 0, 255];
  const blue = [0, 0, 255, 255];

  test(
    'low information, tiny, malformed and unbounded samples are rejected',
    () {
      for (final p in [
        [0, 0, 0, 255],
        [255, 255, 255, 255],
        [188, 190, 191, 255],
        [255, 0, 0, 223],
        [22, 0, 0, 255],
        [250, 255, 200, 255],
      ]) {
        expect(artworkColor(_pixels(p)), isNull);
      }
      expect(artworkColor(Uint8List(17)), isNull);
      expect(artworkColor(_pixels(red, 15)), isNull);
      expect(artworkColor(_pixels(red, 1025)), isNull);
      final tinyLogo = _pixels(red, 30);
      expect(artworkColor(Uint8List(4096)..setAll(0, tinyLogo)), isNull);
    },
  );

  test('equal saturated bins resolve by hue independent of pixel order', () {
    final a = _pixels(red, 512);
    final b = _pixels(blue, 512);
    final winner = artworkColor(_pixels(red));
    expect(winner, isNotNull);
    expect(winner, isNot(0xffff0000));
    expect(artworkColor(_pixels(blue)), isNot(winner));
    expect(artworkColor(Uint8List.fromList([...a, ...b])), winner);
    expect(artworkColor(Uint8List.fromList([...b, ...a])), winner);
    expect(artworkColor(_pixels([128, 178, 225, 255])), isNotNull);
  });

  testWidgets(
    'native readback accepts a full poster and retains the original',
    (tester) async {
      final seed = await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        ui.Canvas(recorder).drawColor(const Color(0xffff0000), BlendMode.src);
        final picture = recorder.endRecording();
        final image = await picture.toImage(480, 720);
        try {
          expect(await readArtwork(image, () => false), isNull);
          final value = await readArtwork(image, () => true);
          image.clone().dispose();
          return value;
        } finally {
          image.dispose();
          picture.dispose();
        }
      });
      expect(seed, artworkColor(_pixels(red)));
    },
  );

  testWidgets('warm labelled poster observes its existing resize key once', (
    tester,
  ) async {
    const base = 'https://covers.invalid';
    const src = '/media-assets/work/cover/thumb.webp?rev=9';
    final cache = PaintingBinding.instance.imageCache;
    final frame = (await tester.runAsync(() => createTestImage()))!;
    addTearDown(frame.dispose);
    Future<Object> seed(String suffix) async {
      final key = await ResizeImage(
        NetworkImage('$base$src$suffix'),
        width: 147,
      ).obtainKey(ImageConfiguration.empty);
      cache.putIfAbsent(
        key,
        () => OneFrameImageStreamCompleter(
          Future.value(ImageInfo(image: frame.clone())),
        ),
      );
      addTearDown(() {
        cache.evict(key);
      });
      return key;
    }

    final initial = await seed('');
    final reload = await seed('&v=1');
    final container = ProviderContainer.test(
      overrides: [
        apiBaseUrlProvider.overrideWith(() => ApiBaseUrlController(base)),
        apiTokenProvider.overrideWith(() => ApiTokenController('')),
      ],
    );
    var samples = 0;
    final observer = DetailArtwork(
      current: () => true,
      rebuild: () {},
      sample: (image, valid) async {
        samples++;
        expect(image.isCloneOf(frame), isTrue);
        return 0xff123456;
      },
    );
    addTearDown(observer.dispose);
    Future<void> pump({
      bool blur = false,
      bool eligible = true,
      int trigger = 0,
    }) async {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: TsundokuImage(
              src: src,
              cacheWidth: 147,
              semanticLabel: 'Sample poster',
              blurred: blur,
              reloadTrigger: trigger,
              detailArtwork: eligible ? observer : null,
            ),
          ),
        ),
      );
      await tester.pump();
    }

    await pump(eligible: false);
    await pump(blur: true);
    expect(samples, 0);
    await pump();
    await pump();
    expect(find.bySemanticsLabel('Sample poster'), findsOneWidget);
    expect(cache.statusForKey(initial).live, isTrue);
    expect(samples, 1);
    expect(observer.color, const Color(0xff123456));
    await pump(trigger: 1);
    expect(cache.statusForKey(reload).live, isTrue);
    expect(samples, 2);
  });

  testWidgets(
    'hidden, replaced and disposed details cannot publish late results',
    (tester) async {
      final image = (await tester.runAsync(() => createTestImage()))!;
      addTearDown(image.dispose);
      final frame = RawImage(image: image);
      final first = Completer<int?>();
      var attempts = 0;
      var writes = 0;
      var active = true;
      final observer = DetailArtwork(
        current: () => active,
        rebuild: () {
          writes++;
        },
        sample: (image, valid) {
          attempts++;
          return first.future;
        },
      );
      observer.observe(frame, null);
      observer.observe(frame, 1);
      observer.observe(const SizedBox(), 0);
      observer.observe(frame, 0);
      observer.didChangeAppLifecycleState(AppLifecycleState.hidden);
      await tester.pump();
      expect(attempts, 0);
      observer.observe(frame, 0);
      tester.binding.scheduleFrame();
      await tester.pump();
      expect(attempts, 1);
      observer.invalidate();
      active = false;
      first.complete(0xffabcdef);
      await tester.pump();
      expect(writes, 0);
      expect(observer.color, isNull);
      active = true;
      observer.observe(frame, 0);
      observer.dispose();
      tester.binding.scheduleFrame();
      await tester.pump();
      expect(attempts, 1);
    },
  );
}
