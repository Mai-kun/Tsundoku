import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';

void main() {
  testWidgets('a read-only TsundokuTextField uses the basic mouse cursor', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTsundokuTheme(),
        home: const Scaffold(
          body: Center(child: TsundokuTextField(readOnly: true)),
        ),
      ),
    );

    final editable = find.byType(EditableText);
    final mouse = await tester.createGesture(kind: ui.PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(editable));
    addTearDown(mouse.removePointer);
    await tester.pump();

    expect(
      RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
      SystemMouseCursors.basic,
    );
  });

  testWidgets(
    'TsundokuTextField: renders with density-aware minimum height, collapsed InputDecoration, and 0px inset',
    (tester) async {
      final controller = TextEditingController(text: 'Initial');

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTsundokuTheme(),
          home: Scaffold(
            body: Center(
              child: TsundokuTextField(
                controller: controller,
                placeholder: 'Search here...',
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      final fieldRect = tester.getRect(find.byType(TsundokuTextField));
      final containerRect = tester.getRect(
        find
            .descendant(
              of: find.byType(TsundokuTextField),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(fieldRect.height, greaterThanOrEqualTo(32.0));
      expect(containerRect, fieldRect);

      final textField = tester.widget<TextField>(find.byType(TextField));
      expect(textField.style?.fontSize, 13);
      expect(textField.decoration, isNull);
      expect(
        find.descendant(
          of: find.byType(TsundokuTextField),
          matching: find.byType(InputDecorator),
        ),
        findsNothing,
      );
      expect(textField.textAlignVertical, TextAlignVertical.center);

      // Test text editing
      await tester.enterText(find.byType(TextField), 'Updated text');
      expect(controller.text, 'Updated text');
    },
  );

  testWidgets('TsundokuTextField: multiline removes fixed height constraint', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTsundokuTheme(),
        home: const Scaffold(
          body: Center(
            child: TsundokuTextField(multiline: true, placeholder: 'Notes...'),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final textField = tester.widget<TextField>(find.byType(TextField));
    expect(textField.minLines, 3);
    expect(textField.maxLines, null);
    expect(
      tester.getRect(find.byType(TsundokuTextField)).height,
      greaterThan(36.0),
    );
  });

  testWidgets('TsundokuTextField: prefixIcon and suffix render properly', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTsundokuTheme(),
        home: const Scaffold(
          body: TsundokuTextField(
            prefixIcon: Icon(Icons.search, key: Key('prefix-search')),
            suffix: Icon(Icons.clear, key: Key('suffix-clear')),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.byKey(const Key('prefix-search')), findsOneWidget);
    expect(find.byKey(const Key('suffix-clear')), findsOneWidget);
  });

  testWidgets(
    'TsundokuTextField: custom 40px height paints outer Container border with 0px inset and updates on focus',
    (tester) async {
      final focusNode = FocusNode();
      addTearDown(focusNode.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTsundokuTheme(),
          home: Scaffold(
            body: Center(
              child: TsundokuTextField(
                height: 40,
                focusNode: focusNode,
                placeholder: 'Search...',
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(tester.getRect(find.byType(TsundokuTextField)).height, 40.0);

      final containerFinder = find
          .descendant(
            of: find.byType(TsundokuTextField),
            matching: find.byType(Container),
          )
          .first;
      final idleContainer = tester.widget<Container>(containerFinder);
      final idleDecoration = idleContainer.decoration! as BoxDecoration;
      expect(idleDecoration.color, TsundokuTheme.obsidian.bgCanvas);
      Border boundary() {
        final box = tester.widget<DecoratedBox>(
          find.descendant(
            of: find.byType(TsundokuTextField),
            matching: find.byWidgetPredicate(
              (w) =>
                  w is DecoratedBox &&
                  w.position == DecorationPosition.foreground &&
                  w.child is AnimatedContainer,
            ),
          ),
        );
        return (box.decoration as BoxDecoration).border! as Border;
      }

      final idle = boundary();
      expect(idle.bottom.color, TsundokuTheme.obsidian.roles.input);
      expect(idle.top, BorderSide.none);
      expect(idle.left, BorderSide.none);
      expect(idle.right, BorderSide.none);
      final before = tester.getRect(find.byType(EditableText));
      focusNode.requestFocus();
      await tester.pumpAndSettle();
      expect(boundary().isUniform, isTrue);
      expect(boundary().top.color, TsundokuTheme.obsidian.roles.ring);
      expect(boundary().top.width, Workspace.focusWidth);
      expect(tester.getRect(find.byType(EditableText)), before);
    },
  );

  testWidgets(
    'TsundokuTextField: EditableText and placeholder are optically vertically centered (pixel-verified <= 1px)',
    (tester) async {
      tester.view.physicalSize = const Size(400, 120);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = TextEditingController();
      addTearDown(controller.dispose);
      final boundaryKey = GlobalKey();
      const hintText = 'Search';

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
          home: Scaffold(
            backgroundColor: const Color(0xFF000000),
            body: Center(
              child: RepaintBoundary(
                key: boundaryKey,
                child: TsundokuTextField(
                  controller: controller,
                  width: 280,
                  placeholder: hintText,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final textField = tester.widget<TextField>(find.byType(TextField));
      expect(textField.strutStyle, isNotNull);
      expect(textField.strutStyle?.forceStrutHeight, isTrue);
      expect(textField.decoration, isNull);

      Future<({int topMargin, int bottomMargin, int topRow, int bottomRow})>
      measureInkBounds() async {
        final boundary =
            boundaryKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final ui.Image image = await boundary.toImage(pixelRatio: 1.0);
        final byteData = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        image.dispose();
        final bytes = byteData!;
        final width = image.width;
        final height = image.height;
        // Interior background is #0F1219 (R=15, G=18, B=25), borders sit at y=0 and y=height-1.
        int? topInkRow;
        int? bottomInkRow;
        for (int y = 2; y < height - 2; y++) {
          for (int x = 10; x < width - 10; x++) {
            final offset = (y * width + x) * 4;
            final r = bytes.getUint8(offset);
            final g = bytes.getUint8(offset + 1);
            final b = bytes.getUint8(offset + 2);
            if ((r - 15).abs() > 20 ||
                (g - 18).abs() > 20 ||
                (b - 25).abs() > 20) {
              topInkRow ??= y;
              bottomInkRow = y;
            }
          }
        }
        expect(
          topInkRow,
          isNotNull,
          reason: 'Expected visible text ink pixels inside 36px field',
        );
        expect(bottomInkRow, isNotNull);
        final topMargin = topInkRow! - 1;
        final bottomMargin = (height - 2) - bottomInkRow!;
        return (
          topMargin: topMargin,
          bottomMargin: bottomMargin,
          topRow: topInkRow,
          bottomRow: bottomInkRow,
        );
      }

      final placeholderMetrics = await tester.runAsync(measureInkBounds);
      expect(
        (placeholderMetrics!.topMargin - placeholderMetrics.bottomMargin).abs(),
        lessThanOrEqualTo(1),
        reason: 'Placeholder optical centering mismatch: $placeholderMetrics',
      );

      await tester.enterText(find.byType(TextField), 'Tsundoku');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      final filledMetrics = await tester.runAsync(measureInkBounds);
      expect(
        (filledMetrics!.topMargin - filledMetrics.bottomMargin).abs(),
        lessThanOrEqualTo(1),
        reason: 'Filled text optical centering mismatch: $filledMetrics',
      );
    },
  );

  testWidgets(
    'TsundokuTextField: prefixIcon center aligns with rendered text/placeholder glyphs within <= 0.5px',
    (tester) async {
      tester.view.physicalSize = const Size(400, 120);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = TextEditingController();
      addTearDown(controller.dispose);
      final boundaryKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
          home: Scaffold(
            backgroundColor: const Color(0xFF000000),
            body: Center(
              child: RepaintBoundary(
                key: boundaryKey,
                child: TsundokuTextField(
                  controller: controller,
                  width: 280,
                  placeholder: 'Search',
                  prefixIcon: const Icon(
                    Icons.search,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final iconCenterY = tester.getCenter(find.byType(Icon)).dy;
      final boundaryTop = tester.getTopLeft(find.byKey(boundaryKey)).dy;
      final iconLocalCenterY = iconCenterY - boundaryTop;
      final editableRightOfIcon =
          tester.getTopLeft(find.byType(EditableText)).dx -
          tester.getTopLeft(find.byKey(boundaryKey)).dx;

      Future<double> measureTextInkCenterY() async {
        final boundary =
            boundaryKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final ui.Image image = await boundary.toImage(pixelRatio: 1.0);
        final byteData = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        image.dispose();
        final bytes = byteData!;
        final width = image.width;
        final height = image.height;
        int? topInkRow;
        int? bottomInkRow;
        final startX = editableRightOfIcon.ceil();
        for (int y = 2; y < height - 2; y++) {
          for (int x = startX; x < width - 10; x++) {
            final offset = (y * width + x) * 4;
            final r = bytes.getUint8(offset);
            final g = bytes.getUint8(offset + 1);
            final b = bytes.getUint8(offset + 2);
            if ((r - 15).abs() > 20 ||
                (g - 18).abs() > 20 ||
                (b - 25).abs() > 20) {
              topInkRow ??= y;
              bottomInkRow = y;
            }
          }
        }
        expect(
          topInkRow,
          isNotNull,
          reason: 'Expected visible text ink pixels',
        );
        expect(bottomInkRow, isNotNull);
        return (topInkRow! + bottomInkRow! + 1) / 2.0;
      }

      final editableCenterY = tester.getCenter(find.byType(EditableText)).dy;
      expect(
        (iconCenterY - editableCenterY).abs(),
        lessThanOrEqualTo(0.5),
        reason: 'iconCenterY=$iconCenterY vs editableCenterY=$editableCenterY',
      );

      final placeholderCenterY = await tester.runAsync(measureTextInkCenterY);
      expect(
        (iconLocalCenterY - placeholderCenterY!).abs(),
        lessThanOrEqualTo(0.5),
        reason:
            'iconCenterY=$iconLocalCenterY vs placeholderCenterY=$placeholderCenterY',
      );

      await tester.enterText(find.byType(TextField), 'Tsundoku');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      final filledCenterY = await tester.runAsync(measureTextInkCenterY);
      expect(
        (iconLocalCenterY - filledCenterY!).abs(),
        lessThanOrEqualTo(0.5),
        reason: 'iconCenterY=$iconLocalCenterY vs filledCenterY=$filledCenterY',
      );
    },
  );

  testWidgets(
    'TsundokuTextField: raster pixel scan confirms hint, typed text, and Lucide search icon share exact vertical center',
    (tester) async {
      tester.view.physicalSize = const Size(420, 120);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = TextEditingController();
      addTearDown(controller.dispose);
      final boundaryKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
          home: Scaffold(
            backgroundColor: const Color(0xFF000000),
            body: Center(
              child: RepaintBoundary(
                key: boundaryKey,
                child: TsundokuTextField(
                  controller: controller,
                  width: 320,
                  height: 36,
                  placeholder: 'Поиск на главной...',
                  prefixIcon: Icon(
                    LucideIcons.search,
                    size: 16,
                    color: TsundokuTheme.obsidian.textMuted,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Future<
        ({
          int topBorderY,
          int bottomBorderY,
          double iconMidY,
          int textTopY,
          int textBottomY,
          double textMidY,
          int topGap,
          int bottomGap,
        })
      >
      scanFieldPixels() async {
        final boundary =
            boundaryKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final ui.Image image = await boundary.toImage(pixelRatio: 1.0);
        final byteData = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        final width = image.width;
        final height = image.height;
        image.dispose();
        final bytes = byteData!;

        bool isInteriorBg(int r, int g, int b) =>
            (r - 15).abs() <= 10 &&
            (g - 18).abs() <= 10 &&
            (b - 25).abs() <= 10;

        // A resting field has one bottom rule. Measure against its actual
        // surface bounds, independently of any text crossing the midpoint.
        const topBorderY = 0;
        final bottomBorderY = height - 1;
        bool filledAt(int y) {
          final offset = (y * width + width - 20) * 4;
          expect(bytes.getUint8(offset + 3), 255);
          return isInteriorBg(
            bytes.getUint8(offset),
            bytes.getUint8(offset + 1),
            bytes.getUint8(offset + 2),
          );
        }

        expect(filledAt(topBorderY), isTrue);
        expect(filledAt(bottomBorderY - 1), isTrue);
        expect(filledAt(bottomBorderY), isFalse);

        // 2. Prefix search icon ink rows (x = 10..30, inside top/bottom border)
        int? iconTopY;
        int? iconBottomY;
        for (int y = topBorderY + 2; y <= bottomBorderY - 2; y++) {
          for (int x = 10; x <= 30; x++) {
            final offset = (y * width + x) * 4;
            final r = bytes.getUint8(offset);
            final g = bytes.getUint8(offset + 1);
            final b = bytes.getUint8(offset + 2);
            if (!isInteriorBg(r, g, b)) {
              iconTopY ??= y;
              iconBottomY = y;
            }
          }
        }
        expect(iconTopY, isNotNull, reason: 'Expected search icon ink pixels');
        expect(iconBottomY, isNotNull);

        // 3. Text ink rows (x = 40..180, inside top/bottom border)
        int? textTopY;
        int? textBottomY;
        for (int y = topBorderY + 2; y <= bottomBorderY - 2; y++) {
          for (int x = 40; x <= 180; x++) {
            final offset = (y * width + x) * 4;
            final r = bytes.getUint8(offset);
            final g = bytes.getUint8(offset + 1);
            final b = bytes.getUint8(offset + 2);
            if (!isInteriorBg(r, g, b)) {
              textTopY ??= y;
              textBottomY = y;
            }
          }
        }
        expect(textTopY, isNotNull, reason: 'Expected text ink pixels');
        expect(textBottomY, isNotNull);

        final iconMidY = (iconTopY! + iconBottomY!) / 2.0;
        final textMidY = (textTopY! + textBottomY!) / 2.0;
        return (
          topBorderY: topBorderY,
          bottomBorderY: bottomBorderY,
          iconMidY: iconMidY,
          textTopY: textTopY,
          textBottomY: textBottomY,
          textMidY: textMidY,
          topGap: textTopY - topBorderY,
          bottomGap: bottomBorderY - textBottomY,
        );
      }

      final hintScan = await tester.runAsync(scanFieldPixels);
      expect(
        (hintScan!.textMidY - hintScan.iconMidY).abs(),
        lessThanOrEqualTo(1.0),
        reason: 'Hint text vs icon mismatch: $hintScan',
      );
      expect(
        (hintScan.topGap - hintScan.bottomGap).abs(),
        lessThanOrEqualTo(1.5),
        reason: 'Hint topGap vs bottomGap mismatch: $hintScan',
      );

      controller.text = 'Поиск на главной...';
      await tester.pumpAndSettle();

      final typedScan = await tester.runAsync(scanFieldPixels);
      expect(
        (typedScan!.textMidY - typedScan.iconMidY).abs(),
        lessThanOrEqualTo(1.0),
        reason: 'Typed text vs icon mismatch: $typedScan',
      );
      expect(
        (typedScan.topGap - typedScan.bottomGap).abs(),
        lessThanOrEqualTo(1.5),
        reason: 'Typed topGap vs bottomGap mismatch: $typedScan',
      );
      expect(
        (typedScan.textMidY - hintScan.textMidY).abs(),
        lessThanOrEqualTo(1.0),
        reason:
            'Typed text jumped relative to hint: typed=$typedScan hint=$hintScan',
      );
    },
  );

  testWidgets(
    'TsundokuTextField: EditableText rect (cursor and input) matches hint Text rect within <= 0.5px center and <= 1.0px top',
    (tester) async {
      final controller = TextEditingController();
      final focusNode = FocusNode();
      addTearDown(controller.dispose);
      addTearDown(focusNode.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
          home: Scaffold(
            body: Center(
              child: TsundokuTextField(
                controller: controller,
                focusNode: focusNode,
                autofocus: true,
                width: 320,
                height: 36,
                prefixIcon: const Icon(LucideIcons.search, size: 16),
                placeholder: 'Поиск на главной...',
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      focusNode.requestFocus();
      await tester.pump();

      final Rect boxRect = tester.getRect(find.byType(TsundokuTextField));
      final Rect iconRect = tester.getRect(find.byIcon(LucideIcons.search));
      final Rect hintRect = tester.getRect(find.text('Поиск на главной...'));
      final Rect editableRect = tester.getRect(find.byType(EditableText));
      final editableState = tester.state<EditableTextState>(
        find.byType(EditableText),
      );
      final caretGlobal = editableState.renderEditable
          .getLocalRectForCaret(const TextPosition(offset: 0))
          .shift(editableRect.topLeft);

      expect(
        (hintRect.center.dy - boxRect.center.dy).abs(),
        lessThanOrEqualTo(0.5),
        reason: 'hintRect=$hintRect boxRect=$boxRect',
      );
      expect(
        (hintRect.center.dy - iconRect.center.dy).abs(),
        lessThanOrEqualTo(0.5),
        reason: 'hintRect=$hintRect iconRect=$iconRect',
      );
      expect(
        (editableRect.center.dy - hintRect.center.dy).abs(),
        lessThanOrEqualTo(0.5),
        reason:
            'editableRect=$editableRect hintRect=$hintRect boxRect=$boxRect',
      );
      expect(
        (editableRect.top - hintRect.top).abs(),
        lessThanOrEqualTo(1.0),
        reason:
            'editableRect=$editableRect hintRect=$hintRect boxRect=$boxRect',
      );
      expect(
        (caretGlobal.center.dy - hintRect.center.dy).abs(),
        lessThanOrEqualTo(0.5),
        reason: 'caretGlobal=$caretGlobal hintRect=$hintRect boxRect=$boxRect',
      );
      expect(
        (caretGlobal.top - hintRect.top).abs(),
        lessThanOrEqualTo(1.0),
        reason: 'caretGlobal=$caretGlobal hintRect=$hintRect boxRect=$boxRect',
      );

      await tester.enterText(find.byType(TextField), 'ававававава');
      await tester.pump();
      final Rect typedEditableRect = tester.getRect(find.byType(EditableText));
      expect(
        (typedEditableRect.center.dy - boxRect.center.dy).abs(),
        lessThanOrEqualTo(0.5),
        reason: 'typedEditableRect=$typedEditableRect boxRect=$boxRect',
      );
    },
  );

  testWidgets(
    'TsundokuTextField: textAlign center centers glyphs horizontally and vertically',
    (tester) async {
      tester.view.physicalSize = const Size(400, 120);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = TextEditingController(text: '2.0');
      addTearDown(controller.dispose);
      final boundaryKey = GlobalKey();

      await tester.pumpWidget(
        MaterialApp(
          theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
          home: Scaffold(
            backgroundColor: const Color(0xFF000000),
            body: Center(
              child: RepaintBoundary(
                key: boundaryKey,
                child: TsundokuTextField(
                  width: 120,
                  controller: controller,
                  textAlign: TextAlign.center,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Future<ByteData> pixels() async {
        final boundary =
            boundaryKey.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        final image = await boundary.toImage(pixelRatio: 1.0);
        try {
          return (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
        } finally {
          image.dispose();
        }
      }

      final size = tester.getSize(find.byKey(boundaryKey));
      final width = size.width.toInt();
      final height = size.height.toInt();
      final ink = await tester.runAsync(pixels);
      controller.clear();
      await tester.pumpAndSettle();
      final blank = await tester.runAsync(pixels);
      // Subtract the same empty field so even the antialiased corners of
      // the resting rule cannot be mistaken for text ink.
      final metrics = (() {
        int? topInk, bottomInk, leftInk, rightInk;
        for (int y = 0; y < height; y++) {
          for (int x = 0; x < width; x++) {
            final offset = (y * width + x) * 4;
            if (ink!.getUint32(offset) != blank!.getUint32(offset)) {
              topInk ??= y;
              bottomInk = y;
              if (leftInk == null || x < leftInk) leftInk = x;
              if (rightInk == null || x > rightInk) rightInk = x;
            }
          }
        }
        return (
          left: leftInk!,
          right: rightInk!,
          top: topInk!,
          bottom: bottomInk!,
          leftMargin: leftInk - 1,
          rightMargin: (width - 2) - rightInk,
          topMargin: topInk - 1,
          bottomMargin: (height - 2) - bottomInk,
        );
      })();

      expect(
        (metrics.leftMargin - metrics.rightMargin).abs(),
        lessThanOrEqualTo(2),
        reason: 'Horizontal centering mismatch: $metrics',
      );
      expect(
        (metrics.topMargin - metrics.bottomMargin).abs(),
        lessThanOrEqualTo(2),
        reason: 'Vertical centering mismatch: $metrics',
      );
    },
  );
}
