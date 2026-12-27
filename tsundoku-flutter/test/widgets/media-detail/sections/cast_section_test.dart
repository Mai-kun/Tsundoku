import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/types/index.dart';
import 'package:tsundoku_flutter/shared/ui/image_lightbox.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_image.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/cast_section.dart';

/// Тесты `CastSection.svelte`: три режима (voice/manga/flat), portrait-сетка
/// главных, secondary-сворачивание, lightbox по тапу.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  MediaDetail media(
    String type,
    List<Map<String, Object?>> cast, {
    bool? isAnime,
  }) => MediaDetail.fromJson({
    'id': 'm1',
    'type': type,
    'title': 'X',
    'status': 1,
    'createdAt': '2024-01-01T00:00:00Z',
    'isAnime': isAnime,
    'cast': cast,
  });

  Future<void> pumpCast(
    WidgetTester tester, {
    required MediaDetail media,
  }) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Material(
            child: Stack(
              children: [
                SingleChildScrollView(child: CastSection(media: media)),
                const ImageLightbox(),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('аниме-сэйю: группировка по voiceActorName, заголовок сэйю', (
    tester,
  ) async {
    await pumpCast(
      tester,
      media: media('tvshow', [
        {
          'name': 'Kana Hanazawa',
          'character': 'Nadeko',
          'characterRole': 'MAIN',
          'voiceActorName': 'Kana Hanazawa',
        },
        {
          'name': 'Yuki Kaji',
          'character': 'Araragi',
          'characterRole': 'SUPPORTING',
          'voiceActorName': 'Hiroshi Kamiya',
        },
      ], isAnime: true),
    );

    expect(find.textContaining('сэйю'), findsWidgets); // заголовок
    expect(find.text('Nadeko'), findsOneWidget);
    expect(find.text('Главный'), findsOneWidget); // roleMain
    expect(find.text('Kana Hanazawa'), findsOneWidget); // sub
    expect(find.text('сэйю'), findsWidgets); // подпись справа (у обоих рядов)
  });

  testWidgets('voice portrait fades on hover and opens the actor lightbox', (
    tester,
  ) async {
    const url = '/qa/voice.png';
    await pumpCast(
      tester,
      media: media('tvshow', [
        for (var i = 1; i <= 3; i++)
          {
            'name': 'Actor $i',
            'character': 'Character $i',
            'characterRole': 'MAIN',
            'voiceActorName': 'Actor $i',
            if (i == 1) 'voiceActorImageUrl': url,
          },
      ], isAnime: true),
    );
    final badge = find.descendant(
      of: find.byType(ClipOval),
      matching: find.byType(TsundokuImage),
    );
    final overlay = find.byWidgetPredicate(
      (widget) => widget is AnimatedOpacity && widget.child is TsundokuImage,
    );
    double opacity() => tester
        .widget<FadeTransition>(
          find
              .descendant(of: overlay, matching: find.byType(FadeTransition))
              .first,
        )
        .opacity
        .value;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    expect(opacity(), 0);
    await mouse.moveTo(tester.getCenter(badge));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(opacity(), inExclusiveRange(0, 1));
    await tester.pumpAndSettle();
    expect(opacity(), 1);
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(opacity(), 0);

    await tester.tap(badge);
    await tester.pumpAndSettle();
    final viewer = find.byType(ImageLightbox);
    expect(
      find.descendant(of: viewer, matching: find.text('Actor 1')),
      findsOneWidget,
    );
    final image = find.descendant(
      of: viewer,
      matching: find.byType(TsundokuImage),
    );
    expect(tester.widget<TsundokuImage>(image).imageUrl, url);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(image, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('манга: режим «Персонажи», flat-карточки', (tester) async {
    await pumpCast(
      tester,
      media: media('manga', [
        {'name': 'Author A', 'character': 'Guts', 'characterRole': 'MAIN'},
        {
          'name': 'Author B',
          'character': 'Griffith',
          'characterRole': 'SUPPORTING',
        },
      ]),
    );

    expect(
      find.textContaining(RegExp('Персонажи', caseSensitive: false)),
      findsOneWidget,
    );
    expect(find.text('Guts'), findsOneWidget);
    expect(find.text('Griffith'), findsOneWidget);
    expect(find.text('Главный'), findsOneWidget);
    expect(find.text('Второстепенный'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Griffith')).dy,
      closeTo(tester.getTopLeft(find.text('Guts')).dy, 2),
    );
    expect(
      tester.getTopLeft(find.text('Griffith')).dx,
      greaterThan(tester.getTopLeft(find.text('Guts')).dx),
    );
  });

  testWidgets('легаси-плоский: «В главных ролях», actor + роль', (
    tester,
  ) async {
    await pumpCast(
      tester,
      media: media('movie', [
        {'name': 'Jane Doe', 'character': 'Detective'},
      ]),
    );

    expect(
      find.textContaining(RegExp('В главных ролях', caseSensitive: false)),
      findsOneWidget,
    );
    expect(find.text('Jane Doe'), findsOneWidget);
    expect(find.text('Detective'), findsOneWidget);
  });

  testWidgets('пустой cast → секция не рендерится', (tester) async {
    await pumpCast(tester, media: media('movie', []));
    expect(find.textContaining('В главных ролях'), findsNothing);
  });

  testWidgets('сворачивание secondary: шеврон скрывает supporting', (
    tester,
  ) async {
    await pumpCast(
      tester,
      media: media('manga', [
        {'name': 'A', 'character': 'Main Char', 'characterRole': 'MAIN'},
        {'name': 'C', 'character': 'Promoted A', 'characterRole': 'SUPPORTING'},
        {'name': 'D', 'character': 'Promoted B', 'characterRole': 'SUPPORTING'},
        {
          'name': 'B',
          'character': 'Support Char',
          'characterRole': 'SUPPORTING',
        },
      ]),
    );

    expect(find.text('Support Char'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Скрыть второстепенных'));
    await tester.pumpAndSettle();

    expect(find.text('Support Char'), findsNothing);
    expect(find.text('Promoted A'), findsOneWidget);
    expect(find.text('Promoted B'), findsOneWidget);
    // Показать обратно.
    await tester.tap(find.bySemanticsLabel('Показать второстепенных'));
    await tester.pumpAndSettle();
    expect(find.text('Support Char'), findsOneWidget);
  });

  for (final mainCount in [0, 1, 2, 4, 6]) {
    testWidgets(
      'prefers main characters and fills three portraits ($mainCount main)',
      (tester) async {
        final supportingCount = mainCount >= 4 ? 1 : 5 - mainCount;
        await pumpCast(
          tester,
          media: media('manga', [
            for (var index = 0; index < supportingCount; index++)
              {'name': 'Support $index', 'characterRole': 'SUPPORTING'},
            for (var index = 0; index < mainCount; index++)
              {'name': 'Main $index', 'characterRole': 'MAIN'},
          ]),
        );

        final ordered = [
          for (var index = 0; index < mainCount; index++) 'Main $index',
          for (var index = 0; index < supportingCount; index++)
            'Support $index',
        ];
        for (final name in ordered) {
          expect(find.text(name), findsOneWidget);
        }
        final positions = [
          for (final name in ordered) tester.getTopLeft(find.text(name)),
        ];
        expect(positions[1].dy, closeTo(positions[0].dy, 2));
        expect(positions[2].dy, closeTo(positions[0].dy, 2));
        expect(positions[1].dx, greaterThan(positions[0].dx));
        expect(positions[2].dx, greaterThan(positions[1].dx));
        expect(positions[3].dy, greaterThan(positions[0].dy));
        expect(positions[4].dy, closeTo(positions[3].dy, 2));
        expect(positions[4].dx, greaterThan(positions[3].dx));
      },
    );
  }

  testWidgets('манга в колонке 420px: персонажи отображаются в 2 столбца', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Material(
            child: Center(
              child: SizedBox(
                width: 420,
                child: SingleChildScrollView(
                  child: CastSection(
                    media: media('manga', [
                      {
                        'name': 'A',
                        'character': 'Guts',
                        'characterRole': 'MAIN',
                      },
                      {
                        'name': 'B',
                        'character': 'Casca',
                        'characterRole': 'MAIN',
                      },
                      {
                        'name': 'C',
                        'character': 'Griffith',
                        'characterRole': 'SUPPORTING',
                      },
                      {
                        'name': 'D',
                        'character': 'Puck',
                        'characterRole': 'SUPPORTING',
                      },
                      {
                        'name': 'E',
                        'character': 'Judeau',
                        'characterRole': 'SUPPORTING',
                      },
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    final gutsPos = tester.getTopLeft(find.text('Guts'));
    final cascaPos = tester.getTopLeft(find.text('Casca'));
    expect(cascaPos.dy, closeTo(gutsPos.dy, 2.0));
    expect(cascaPos.dx, greaterThan(gutsPos.dx + 100));

    final griffithPos = tester.getTopLeft(find.text('Griffith'));
    expect(griffithPos.dy, closeTo(gutsPos.dy, 2.0));
    expect(griffithPos.dx, greaterThan(cascaPos.dx + 100));
    final puckPos = tester.getTopLeft(find.text('Puck'));
    final judeauPos = tester.getTopLeft(find.text('Judeau'));
    expect(puckPos.dy, greaterThan(griffithPos.dy));
    expect(judeauPos.dy, closeTo(puckPos.dy, 2.0));
    expect(judeauPos.dx, greaterThan(puckPos.dx + 100));

    await tester.tap(find.byIcon(LucideIcons.list));
    await tester.pumpAndSettle();
    final list = [
      for (final name in ['Guts', 'Casca', 'Griffith', 'Puck', 'Judeau'])
        tester.getTopLeft(find.text(name)),
    ];
    for (var i = 1; i < list.length; i++) {
      expect(list[i].dx, list.first.dx);
      expect(list[i].dy, greaterThan(list[i - 1].dy));
    }
    await tester.tap(find.byIcon(LucideIcons.layoutGrid));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Casca')), cascaPos);

    tester.view.physicalSize = const Size(320, 900);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text('Casca')).dy,
      greaterThan(tester.getTopLeft(find.text('Guts')).dy),
    );
    expect(tester.takeException(), isNull);
  });
}
