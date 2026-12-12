import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/ui/modal.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_scroll.dart';

void main() {
  test(
    'createTsundokuScrollController uses unified motion and scale config',
    () {
      expect(kTsundokuWheelScale, 1.00);
      expect(
        kTsundokuWheelMotion,
        const WheelMotion.spring(
          duration: Duration(milliseconds: 400),
          bounce: 0.0,
        ),
      );

      final controller = createTsundokuScrollController(
        initialScrollOffset: 24.0,
        keepScrollOffset: false,
        debugLabel: 'test-scroll',
      );
      addTearDown(controller.dispose);

      expect(controller, isA<SmoothScrollController>());
      expect(controller.initialScrollOffset, 24.0);
      expect(controller.keepScrollOffset, isFalse);
      expect(controller.debugLabel, 'test-scroll');
      expect(
        controller.motion,
        const WheelMotion.spring(
          duration: Duration(milliseconds: 400),
          bounce: 0.0,
        ),
      );
    },
  );

  testWidgets(
    'createTsundokuScrollController smoothly scrolls ListView on PointerScrollEvent',
    (tester) async {
      final controller = createTsundokuScrollController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: ListView.builder(
            controller: controller,
            itemCount: 40,
            itemExtent: 50,
            itemBuilder: (_, index) =>
                SizedBox(height: 50, child: Text('Item $index')),
          ),
        ),
      );

      expect(controller.offset, 0.0);

      final center = tester.getCenter(find.byType(ListView));
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(center));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));

      // Начальный тик тикера (dt = 0) не прыгает сразу на 120 px.
      await tester.pump();
      expect(controller.offset, 0.0);

      // Через 16 мс (~1 кадр 60 Гц) позиция сдвигается плавно, без мгновенного прыжка на 120 px.
      await tester.pump(const Duration(milliseconds: 16));
      expect(controller.offset, greaterThan(0.0));
      expect(controller.offset, lessThan(120.0));

      final afterOneFrame = controller.offset;
      await tester.pump(const Duration(milliseconds: 32));
      expect(controller.offset, greaterThan(afterOneFrame));

      await tester.pumpAndSettle();
      expect(controller.offset, closeTo(120.0, 0.01));
    },
  );

  testWidgets(
    'createTsundokuScrollController accumulates rapid wheel events and cancels on jumpTo',
    (tester) async {
      final controller = createTsundokuScrollController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              height: 200,
              child: ListView.builder(
                controller: controller,
                itemCount: 10,
                itemExtent: 50,
                itemBuilder: (_, index) =>
                    SizedBox(height: 50, child: Text('Item $index')),
              ),
            ),
          ),
        ),
      );

      final center = tester.getCenter(find.byType(ListView));
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(center));

      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 100)));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 100)));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 500)));

      await tester.pumpAndSettle();
      expect(controller.offset, closeTo(300.0, 0.01));

      await tester.sendEventToBinding(pointer.scroll(const Offset(0, -150)));
      await tester.pump(const Duration(milliseconds: 16));
      controller.jumpTo(10.0);
      await tester.pumpAndSettle();
      expect(controller.offset, 10.0);
    },
  );

  testWidgets(
    'TsundokuSmoothScrollView attaches SmoothScrollController and interpolates wheel scroll',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SizedBox(
            height: 200,
            child: TsundokuSmoothScrollView(
              child: Column(
                children: [
                  for (int i = 0; i < 30; i++)
                    SizedBox(height: 50, child: Text('Row $i')),
                ],
              ),
            ),
          ),
        ),
      );

      final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
      expect(scrollable.widget.controller, isA<SmoothScrollController>());

      final center = tester.getCenter(find.byType(SingleChildScrollView));
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(center));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));

      await tester.pump();
      expect(scrollable.position.pixels, 0.0);

      await tester.pump(const Duration(milliseconds: 16));
      expect(scrollable.position.pixels, greaterThan(0.0));
      expect(scrollable.position.pixels, lessThan(120.0));

      await tester.pumpAndSettle();
      expect(scrollable.position.pixels, closeTo(120.0, 0.01));
    },
  );

  testWidgets(
    'TsundokuSmoothScrollScope provides SmoothScrollController via PrimaryScrollController on desktop',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.linux),
          home: TsundokuSmoothScrollScope(
            child: ListView.builder(
              itemCount: 40,
              itemExtent: 50,
              itemBuilder: (_, index) =>
                  SizedBox(height: 50, child: Text('Row $index')),
            ),
          ),
        ),
      );

      final scrollable = tester.state<ScrollableState>(find.byType(Scrollable));
      expect(scrollable.widget.controller, isA<SmoothScrollController>());

      final center = tester.getCenter(find.byType(ListView));
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(center));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));

      await tester.pump();
      expect(scrollable.position.pixels, 0.0);

      await tester.pump(const Duration(milliseconds: 16));
      expect(scrollable.position.pixels, greaterThan(0.0));
      expect(scrollable.position.pixels, lessThan(120.0));

      await tester.pumpAndSettle();
      expect(scrollable.position.pixels, closeTo(120.0, 0.01));
    },
  );

  testWidgets(
    'overscroll-behavior: contain prevents nested vertical scroll from scrolling outer page even past edge',
    (tester) async {
      final outerController = createTsundokuScrollController();
      final innerController = createTsundokuScrollController();
      addTearDown(outerController.dispose);
      addTearDown(innerController.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: SizedBox(
            width: 400,
            height: 500,
            child: SingleChildScrollView(
              controller: outerController,
              child: Column(
                children: [
                  const SizedBox(height: 100),
                  SizedBox(
                    key: const Key('nested-box'),
                    height: 200,
                    child: TsundokuSmoothScrollView(
                      controller: innerController,
                      child: Column(
                        children: [
                          for (int i = 0; i < 12; i++)
                            SizedBox(height: 50, child: Text('Nested $i')),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 1200),
                ],
              ),
            ),
          ),
        ),
      );

      final innerCenter = tester.getCenter(find.byKey(const Key('nested-box')));
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(innerCenter));

      // Scroll rapidly beyond maxScrollExtent (content 600 - viewport 200 = 400).
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 300)));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 300)));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 300)));
      await tester.pumpAndSettle();

      expect(innerController.offset, closeTo(400.0, 0.01));
      expect(outerController.offset, 0.0);

      // Additional wheel tick while sitting at maxScrollExtent still stays contained.
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 200)));
      await tester.pumpAndSettle();
      expect(outerController.offset, 0.0);
    },
  );

  testWidgets(
    'TsundokuModal blocks PointerScrollEvent from leaking to background page',
    (tester) async {
      final backgroundController = createTsundokuScrollController();
      addTearDown(backgroundController.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTsundokuTheme(),
          home: SizedBox(
            width: 800,
            height: 600,
            child: Stack(
              children: [
                SingleChildScrollView(
                  controller: backgroundController,
                  child: const SizedBox(height: 2000, width: 800),
                ),
                TsundokuModal(
                  isOpen: true,
                  onClose: () {},
                  child: const SizedBox(
                    key: Key('modal-inner'),
                    width: 300,
                    height: 200,
                    child: Text('Modal content'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      final modalCenter = tester.getCenter(
        find.byKey(const Key('modal-inner')),
      );
      final pointer = TestPointer(2, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(modalCenter));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 250)));
      await tester.pumpAndSettle();

      expect(backgroundController.offset, 0.0);

      // Also over backdrop area.
      await tester.sendEventToBinding(pointer.hover(const Offset(20, 20)));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 250)));
      await tester.pumpAndSettle();

      expect(backgroundController.offset, 0.0);
    },
  );

  testWidgets(
    'retargeting wheel scroll mid-flight keeps frame step continuous without velocity spike',
    (tester) async {
      final controller = createTsundokuScrollController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: ListView.builder(
            controller: controller,
            itemCount: 100,
            itemExtent: 50,
            itemBuilder: (_, index) =>
                SizedBox(height: 50, child: Text('Item $index')),
          ),
        ),
      );

      final center = tester.getCenter(find.byType(ListView));
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(center));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));

      await tester.pump();
      // Advance ~240ms (15 frames) so an easeOut curve has decelerated sharply.
      var prevOffset = controller.offset;
      var stepBefore = 0.0;
      for (int i = 0; i < 15; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        stepBefore = controller.offset - prevOffset;
        prevOffset = controller.offset;
      }

      // Trigger another wheel tick mid-motion and measure the very next 16ms frame step.
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
      await tester.pump(const Duration(milliseconds: 16));
      final stepAfter = controller.offset - prevOffset;

      expect(stepBefore, greaterThan(0.0));
      expect(
        stepAfter,
        lessThan(stepBefore * 2.5),
        reason:
            'Velocity should accelerate smoothly from current velocity instead of '
            'spiking on retarget (before=$stepBefore, after=$stepAfter)',
      );

      await tester.pumpAndSettle();
      expect(controller.offset, closeTo(240.0, 0.01));
    },
  );

  testWidgets(
    'single stalled frame clamps wheel animation dt so scroll does not leap forward',
    (tester) async {
      final controller = createTsundokuScrollController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: ListView.builder(
            controller: controller,
            itemCount: 100,
            itemExtent: 50,
            itemBuilder: (_, index) =>
                SizedBox(height: 50, child: Text('Item $index')),
          ),
        ),
      );

      final center = tester.getCenter(find.byType(ListView));
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(center));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 200)));

      await tester.pump();
      // Simulate a stalled 200ms frame; without dt clamping the spring would
      // jump almost directly to target (~180+ px) in one frame.
      await tester.pump(const Duration(milliseconds: 200));
      expect(controller.offset, lessThan(80.0));

      await tester.pumpAndSettle();
      expect(controller.offset, closeTo(200.0, 0.01));
    },
  );
}
