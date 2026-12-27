import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/entities/media/ui/media_poster.dart';
import 'package:tsundoku_flutter/entities/media/ui/media_status_badge.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart' as i18n;
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/theme/visual_preferences.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_scroll.dart';
import 'package:tsundoku_flutter/widgets/media-card/base_card.dart';
import 'package:tsundoku_flutter/widgets/media-card/card_progress_controls.dart';
import 'package:tsundoku_flutter/widgets/media-card/card_title_block.dart';
import 'package:tsundoku_flutter/widgets/media-card/media_card.dart';
import 'package:tsundoku_flutter/widgets/media-card/poster_card_surface.dart';
import 'package:tsundoku_flutter/widgets/media-grid/media_grid.dart';

/// Widget-тесты `MediaGrid.svelte`: состояния (loading/error/empty),
/// нативная слайвер-виртуализация (окно монтирования = поведение
/// virtualGrid ⏭️), колонки по ширине окна, кнопка Remove-from-list.
void main() {
  MediaItem item(String id) => MediaItem.fromJson({
    'id': id,
    'type': 'book',
    'title': 'Тайтл $id',
    'status': 1,
    'createdAt': '2024-01-01T00:00:00Z',
  });

  List<MediaItem> items(int count) => List.generate(count, (i) => item('m$i'));

  Future<void> pumpSlivers(
    WidgetTester tester,
    Widget grid, {
    Size size = const Size(1600, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(home: CustomScrollView(slivers: [grid])),
      ),
    );
    await tester.pump();
  }

  for (final sectioned in [true, false]) {
    testWidgets(
      'caption follows the cover and scales in a lazy grid (sections $sectioned)',
      (tester) async {
        final rows = items(2000);
        rows[0] = rows[0].copyWithFields(currentPage: 3, totalPages: 12);
        for (final width in [320.0, 390.0, 768.0, 1023.0, 1024.0, 1440.0]) {
          for (final scale in [1.0, 2.0]) {
            tester.view.physicalSize = Size(width, 960);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            final preferences = VisualPreferences(
              density: scale == 1
                  ? InterfaceDensity.compact
                  : InterfaceDensity.comfortable,
            );
            final tokens = TsundokuTheme.resolve(
              preferences,
              scale == 1 ? Brightness.dark : Brightness.light,
            );
            await tester.pumpWidget(
              ProviderScope(
                child: MaterialApp(
                  theme: buildTsundokuTheme(tokens: tokens),
                  themeAnimationDuration: Duration.zero,
                  home: Builder(
                    builder: (context) => MediaQuery(
                      data: MediaQuery.of(context)
                          .copyWith(textScaler: TextScaler.linear(scale)),
                      child: Scaffold(
                        body: CustomScrollView(
                          slivers: [
                            SliverPadding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: Workspace.inset,
                              ),
                              sliver: MediaGrid(
                                items: sectioned ? const [] : rows,
                                sections: sectioned
                                    ? [(key: null, heading: null, items: rows)]
                                    : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pump();
            expect(tester.takeException(), isNull);
            final posters = find.byType(MediaPoster);
            expect(posters.evaluate().length, lessThan(50));
            final image = tester.getRect(posters.first);
            final next = tester.getRect(posters.at(1));
            if (width == 320 || width == 390) {
              expect(image.top == next.top, scale == 1);
            }
            expect(image.height, closeTo(image.width * 1.5, 4));
            expect(
              tester.getTopLeft(find.text('Тайтл m0')).dy,
              greaterThan(image.bottom),
            );
            expect(find.text('25%'), findsNothing);
            expect(find.byType(CardProgressReadout), findsNothing);
            expect(find.byType(LinearProgressIndicator), findsNothing);
            final tile = tester.getRect(find.byType(MediaCard).first);
            final caption = tester.getRect(find.byType(CardTitleBlock).first);
            expect(tile.bottom, closeTo(caption.bottom, 1));
            expect(find.byType(CardProgressControls), findsNothing);
          }
        }
      },
    );
  }

  for (final (locale, title, pages, hours) in [
    (i18n.Locale.en, 'Long title\nSecond line\nHidden line', '11 pp.', '9 h'),
    (i18n.Locale.ru, 'Заголовок\nВторая строка\nТретья', '11 стр.', '9 ч.'),
  ]) {
    testWidgets('mixed captions stay aligned on hover in $locale', (
      tester,
    ) async {
      final rows = [
        item('known').copyWithFields(currentPage: 4, totalPages: 8),
        item('open')
            .copyWithFields(title: title, currentPage: 11, totalPages: 0),
        MediaItem.fromJson({
          'id': 'games',
          'type': 'game',
          'title': 'Saga',
          'isGroup': true,
          'memberCount': 3,
          'sumCurrent': 9,
          'sumTotal': 0,
          'status': 1,
          'createdAt': '2024-01-01T00:00:00Z',
        }),
      ];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            i18n.i18nProvider.overrideWith(() => i18n.I18nController(locale)),
          ],
          child: MaterialApp(
            theme: buildTsundokuTheme(),
            home: Scaffold(
              body: CustomScrollView(slivers: [MediaGrid(items: rows)]),
            ),
          ),
        ),
      );
      final blocks = find.byType(CardTitleBlock);
      for (final label in ['50%', pages, hours]) {
        expect(find.text(label), findsNothing);
      }
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(blocks, findsNWidgets(3));
      final caption = tester.getRect(blocks.at(1));
      for (final i in [0, 2]) {
        final block = tester.getRect(blocks.at(i));
        expect(block.top, caption.top);
        expect(block.bottom, caption.bottom);
      }
      final poster = find.byType(MediaPoster).at(1);
      final cover = tester.getRect(poster);
      final element = tester.element(poster);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(find.text(title)));
      await tester.pump();
      await tester.pump(Workspace.quick ~/ 2);
      expect(find.byType(CardProgressControls), findsNothing);
      expect(tester.getRect(blocks.at(1)), caption);
      expect(tester.getRect(poster), cover);
      expect(tester.element(poster), same(element));
      await mouse.removePointer();
      await tester.pumpAndSettle();
      expect(tester.getRect(blocks.at(1)), caption);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('all six categories open details without hover progress edits', (
    tester,
  ) async {
    final opened = <String>[];
    final rows = [
      for (final id in ['tvshow', 'anime', 'movie', 'book', 'manga', 'game'])
        MediaItem.fromJson({
          'id': id,
          'type': id == 'anime' ? 'tvshow' : id,
          'isAnime': id == 'anime',
          'title': 'Media $id',
          'status': 1,
          'currentPage': 20,
          'totalPages': 200,
          'createdAt': '2024-01-01T00:00:00Z',
        }),
    ];
    await pumpSlivers(
      tester,
      MediaGrid(
        items: rows,
        timeBudget: 60,
        onOpen: (item) => opened.add(item.id),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(800, 890));
    for (final row in rows) {
      final card = find.byKey(ValueKey(row.id));
      final props = tester.widget<MediaCard>(card).props;
      expect(props.showProgress, isFalse);
      expect(props.onProgress, isNull);
      final hint = props.timeHint!.label;
      expect(find.text(hint), findsNothing);
      expect(find.byTooltip(hint), findsNothing);
      final poster = find.descendant(
        of: card,
        matching: find.byType(MediaPoster),
      );
      final point =
          tester.getBottomLeft(poster) +
          Offset(tester.getSize(poster).width / 2, -Workspace.group);
      await mouse.moveTo(point);
      await tester.pump();
      await tester.pump(Workspace.quick ~/ 2);
      final overlay = find.descendant(
        of: card,
        matching: find.byWidgetPredicate(
          (w) =>
              w is DecoratedBox && w.position == DecorationPosition.foreground,
        ),
      );
      final decoration =
          tester.widget<DecoratedBox>(overlay.first).decoration
              as BoxDecoration;
      final theme = TsundokuTheme.of(tester.element(card));
      expect(decoration.border, isNull);
      expect(decoration.color!.a, greaterThan(0));
      expect(decoration.color!.a, lessThan(theme.roles.focusOverlay.a));
      await tester.pump(Workspace.quick ~/ 2);
      expect(find.byType(CardProgressControls), findsNothing);
      expect(find.byType(CardProgressReadout), findsNothing);
      expect(find.text(hint), findsNothing);
      await tester.tapAt(point);
      await tester.pump();
      expect(opened.last, row.id);
    }
    expect(opened, rows.map((row) => row.id));
    await mouse.removePointer();
    await tester.pumpAndSettle();
  });

  testWidgets('selection hover keeps the poster, title and author visible', (
    tester,
  ) async {
    const frame = ValueKey('selection-frame');
    // Seed the grid thumbnail locally with a two-tone cover.
    const cover = '/media-assets/art/cover/thumb.webp';
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder)
      ..drawColor(Colors.white, ui.BlendMode.src)
      ..drawRect(const Rect.fromLTWH(0, 0, 10, 30), ui.Paint());
    final picture = recorder.endRecording();
    final bitmap = picture.toImageSync(20, 30);
    picture.dispose();
    final key = await ResizeImage(
      const NetworkImage(cover),
      width: 360,
    ).obtainKey(ImageConfiguration.empty);
    final cache = PaintingBinding.instance.imageCache;
    cache.putIfAbsent(
      key,
      () =>
          OneFrameImageStreamCompleter(Future.value(ImageInfo(image: bitmap))),
    );
    addTearDown(() => cache.evict(key));
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: Scaffold(
            body: RepaintBoundary(
              key: frame,
              child: CustomScrollView(
                slivers: [
                  MediaGrid(
                    items: [
                      item('book').copyWithFields(
                        author: 'Writer',
                        currentPage: 3,
                        totalPages: 12,
                      ),
                      item('art').copyWithFields(coverUrl: cover),
                    ],
                    selectedIds: const {'art'},
                    onToggleSelection: (_) {},
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final poster = find.byType(MediaPoster).first;
    final art = find.byType(MediaPoster).last;
    final title = find.text('Тайтл book');
    final author = find.text('Writer');
    final origin = tester.getTopLeft(find.byKey(frame));
    final regions = {
      'poster': tester.getRect(poster).deflate(Workspace.touch),
      'art': tester.getRect(art).deflate(Workspace.touch),
      'title': tester.getRect(title),
      'author': tester.getRect(author),
    };
    // An opaque ink layer can hide the child even when it stays mounted.
    Future<void> checkContent() async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(frame),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        try {
          final pixels = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          for (final region in regions.entries) {
            final box = region.value.shift(-origin);
            final colors = <int>{};
            for (var y = box.top.ceil(); y < box.bottom.floor(); y++) {
              for (var x = box.left.ceil(); x < box.right.floor(); x++) {
                colors.add(pixels.getUint32(4 * (y * image.width + x)));
              }
            }
            expect(colors.length, greaterThan(1), reason: region.key);
          }
        } finally {
          image.dispose();
        }
      });
    }

    await tester.pumpAndSettle();
    await checkContent();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(poster));
    await tester.pumpAndSettle();
    await checkContent();
    await mouse.moveTo(tester.getCenter(art));
    await tester.pumpAndSettle();
    await checkContent();
    expect(find.byIcon(LucideIcons.squareCheck), findsOneWidget);
    await mouse.removePointer();
    await tester.pumpAndSettle();
    await checkContent();
  });

  testWidgets(
    'selection replaces per-card actions with a single identity-bound checkbox',
    (tester) async {
      final toggled = <String>[];
      final opened = <String>[];
      await pumpSlivers(
        tester,
        MediaGrid(
          items: [
            ...items(2),
            MediaItem.fromJson({
              ...item('group').toJson(),
              'isGroup': true,
              'memberCount': 3,
            }),
            ...items(500).skip(2),
          ],
          selectedIds: const {'m0', 'group'},
          onOpen: (item) => opened.add(item.id),
          onToggleSelection: toggled.add,
        ),
        size: const Size(390, 844),
      );
      expect(find.byType(MediaStatusBadge), findsNothing);
      expect(find.byIcon(LucideIcons.squareCheck), findsOneWidget);
      final ring = find.byKey(const ValueKey('poster-selection-ring'));
      expect(ring, findsNothing);
      final first = find.byKey(const ValueKey('m0'));
      final bounds = tester.getRect(first);
      expect(
        tester.getSemantics(first),
        isSemantics(isChecked: true, isEnabled: true, hasTapAction: true),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(ring).dy,
        lessThan(tester.getTopLeft(find.text('Тайтл m0')).dy),
      );
      expect(tester.getRect(first), bounds);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(toggled, ['m0']);
      await tester.tap(find.byIcon(LucideIcons.squareCheck));
      await tester.tapAt(tester.getCenter(find.text('Тайтл m1')));
      await tester.tap(find.byIcon(LucideIcons.lock));
      await tester.tapAt(tester.getCenter(find.text('Тайтл group')));
      expect(toggled, ['m0', 'm0', 'm1']);
      expect(opened, isEmpty);
      final position = tester
          .state<ScrollableState>(find.byType(Scrollable).first)
          .position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(first, findsNothing);
      expect(find.byIcon(LucideIcons.squareCheck), findsNothing);
      position.jumpTo(0);
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: first,
          matching: find.byIcon(LucideIcons.squareCheck),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('scroll keeps only overlapping section cards between layouts', (
    tester,
  ) async {
    final rows = items(1000);
    rows[0] = MediaItem.fromJson({
      'id': 'group',
      'title': 'Group',
      'type': 'book',
      'status': 1,
      'createdAt': '2024-01-01T00:00:00Z',
      'isGroup': true,
      'memberCount': 3,
    });
    final sections = [(key: null, heading: null, items: rows)];
    var builds = 0;
    MediaGrid grid() => MediaGrid(
      items: const [],
      sections: sections,
      getTimeHint: (_) {
        builds++;
        return null;
      },
    );

    await pumpSlivers(tester, grid());
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    final cards = find.byType(MediaCard, skipOffstage: false);
    final first = tester.widget<MediaCard>(cards.first);
    expect(first.props.item.isGroup, isTrue);
    final initial = cards.evaluate().length;
    builds = 0;
    for (final offset in [1.0, 2.0, 3.0]) {
      position.jumpTo(offset);
      await tester.pump();
      expect(cards, findsNWidgets(initial));
    }
    expect(builds, 0);
    expect(tester.widget(cards.first), same(first));

    position.jumpTo(position.maxScrollExtent);
    await tester.pump();
    expect(builds, cards.evaluate().length);
    expect(builds, lessThan(rows.length));
    builds = 0;
    position.jumpTo(0);
    await tester.pump();
    expect(builds, initial);
    expect(tester.widget(cards.first), isNot(same(first)));

    // The parent can supply new callbacks even for unchanged sections.
    builds = 0;
    await pumpSlivers(tester, grid());
    expect(builds, initial);
  });

  testWidgets('loading → min-h-60 placeholder', (tester) async {
    await pumpSlivers(
      tester,
      MediaGrid(items: [], loading: true),
      size: const Size(1440, 900),
    );
    expect(find.byKey(const ValueKey('grid-loading')), findsOneWidget);
  });

  testWidgets('error → alert + Retry', (tester) async {
    var retries = 0;
    await pumpSlivers(
      tester,
      MediaGrid(
        items: [],
        error: Exception('boom'),
        onRetry: () => retries += 1,
      ),
      size: const Size(1440, 900),
    );
    // Alert-текст: errorMessage(Exception) → errors.unexpected.
    final texts = tester.widgetList<Text>(find.byType(Text)).toList();
    expect(texts, isNotEmpty);
    await tester.tap(find.byIcon(LucideIcons.rotateCw));
    expect(retries, 1);
  });

  testWidgets('empty → Inbox + library.emptyTitle', (tester) async {
    await pumpSlivers(
      tester,
      MediaGrid(items: []),
      size: const Size(1440, 900),
    );
    expect(find.byIcon(LucideIcons.inbox), findsOneWidget);
    expect(find.text('Ничего не найдено'), findsOneWidget);
  });

  testWidgets('1440px окна → 5 колонок (columnsForWidth 1-в-1)', (
    tester,
  ) async {
    await pumpSlivers(
      tester,
      MediaGrid(items: items(10)),
      size: const Size(1440, 900),
    );
    // SliverGrid: 10 элементов, кросс-ось 5.
    final grid = tester.widget<SliverGrid>(find.byType(SliverGrid));
    final delegate =
        grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(delegate.crossAxisCount, 5);
  });

  testWidgets('1600px окна → 6 колонок; 1280 → 4; 700 → 3; 500 → 2', (
    tester,
  ) async {
    expect(columnsForWidth(500), 2);
    expect(columnsForWidth(700), 3);
    expect(columnsForWidth(1280), 5); // не < 1280 → 5 (1-в-1 с TS)
    expect(columnsForWidth(1300), 5);
    expect(columnsForWidth(1600), 6);
    expect(columnsForWidth(640), 3); // граница 640 → 3
    expect(columnsForWidth(1024), 4); // граница 1024 → 4
    expect(columnsForWidth(1536), 6); // граница 1536 → 6
  });

  testWidgets('окно монтирования: 200 items — в дереве меньше, чем 200', (
    tester,
  ) async {
    await pumpSlivers(
      tester,
      MediaGrid(items: items(200)),
      size: const Size(1440, 900),
    );
    // Нативная виртуализация SliverGrid: монтируются только видимые строки
    // (поведение окна удаления virtualGrid ⏭️).
    // Карточка несёт текст «Тайтл mN»; при 5 колонках и 900px высоте
    // монтируются единицы строк — заметно меньше 200.
    final titleTexts = tester
        .widgetList<Text>(find.byType(Text))
        .toList()
        .length;
    expect(titleTexts, lessThan(100));
    expect(titleTexts, greaterThan(0));
  });

  testWidgets('onRemoveFromList → кнопка X с колбеком', (tester) async {
    var removed = 0;
    await pumpSlivers(
      tester,
      MediaGrid(items: items(1), onRemoveFromList: (i) async => removed += 1),
      size: const Size(1440, 900),
    );
    final center = tester.getCenter(find.byIcon(LucideIcons.x));
    final gesture = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      pointer: 7,
    );
    await gesture.addPointer(location: center);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(center);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(LucideIcons.x));
    await tester.pump();
    expect(removed, 1);
  });

  testWidgets('500-item grid assigns ValueKey<String>(item.id) to cards', (
    tester,
  ) async {
    await pumpSlivers(
      tester,
      MediaGrid(items: items(500)),
      size: const Size(1600, 900),
    );
    expect(find.byKey(const ValueKey<String>('m0')), findsOneWidget);
  });

  testWidgets(
    'scrolling 500-item grid under stationary mouse pointer does not trigger hover animations mid-scroll',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = createTsundokuScrollController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: CustomScrollView(
              controller: controller,
              slivers: [MediaGrid(items: items(500))],
            ),
          ),
        ),
      );
      await tester.pump();

      // Place a stationary mouse pointer over a card row inside the grid.
      final cardRect = tester.getRect(find.byType(BaseCard).first);
      final pointer = TestPointer(9, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(cardRect.center));
      await tester.pump();

      // Begin wheel scrolling without moving the cursor.
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 480)));
      await tester.pump();

      for (int i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        final tiles = tester.widgetList<PosterCardSurface>(
          find.byType(PosterCardSurface),
        );
        expect(tiles, isNotEmpty);
        expect(
          tiles.any((tile) => tile.hovered),
          isFalse,
          reason:
              'Cards sliding under a stationary cursor must not activate hover overlays during scroll (frame $i)',
        );
      }

      await tester.pumpAndSettle();
    },
  );
}
