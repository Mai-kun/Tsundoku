import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/theme/visual_preferences.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_header.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_synopsis_tab.dart';

/// Тесты `DetailHeader.svelte`: заголовок/оригинал, рейтинги (score
/// + голоса), синопсис clamp/раскрытие.
void main() {
  testWidgets(
    'a long selected synopsis fits the strip and exposes its full title',
    (tester) async {
      const title = '2. The Lighthouse at the End of the Northern Line';
      var selected = 1;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTsundokuTheme(),
          home: Scaffold(
            body: SizedBox(
              width: 356,
              child: DetailSynopsisTabs(
                selectedIndex: selected,
                tabs: const [
                  (key: ValueKey('part1'), label: '1. The Gardens of Glass'),
                  (key: ValueKey('part2'), label: title),
                  (key: ValueKey('parts'), label: 'All'),
                ],
                onSelect: (index) => selected = index,
              ),
            ),
          ),
        ),
      );
      final strip = tester.getRect(find.byType(DetailSynopsisTabs));
      final marker = tester.getRect(
        find.byKey(const ValueKey('synopsis-tab-underline')),
      );
      expect(marker.right, lessThanOrEqualTo(strip.right));
      // The visible label already supplies the full screen-reader name.
      // Inspect material_ui's tooltip directly, since RawTooltip omits it.
      final hint = tester.widget<Tooltip>(
        find.descendant(
          of: find.byKey(const ValueKey('part2')),
          matching: find.byType(Tooltip),
        ),
      );
      expect(hint.message, title);
      expect(hint.excludeFromSemantics, isTrue);
      expect(find.text(title), findsOneWidget);
      final all = find.byKey(const ValueKey('parts'));
      expect(
        tester.getSize(all).shortestSide,
        greaterThanOrEqualTo(Workspace.touch),
      );
      await tester.tap(all);
      expect(selected, 2);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  Future<void> pumpHeader(
    WidgetTester tester, {
    String title = 'Норагами',
    String? originalTitle = 'ノラガミ',
    List<String> alternateTitles = const [],
    List<RatingBadge> ratings = const [
      RatingBadge(source: 'AniList', score: 8.6, votes: 1317),
      RatingBadge(source: 'Shikimori', score: null, votes: null),
    ],
    String? synopsis,
    TsundokuTheme? tokens,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildTsundokuTheme(tokens: tokens),
          home: Material(
            child: SingleChildScrollView(
              child: DetailHeader(
                title: title,
                originalTitle: originalTitle,
                alternateTitles: alternateTitles,
                ratings: ratings,
                synopsisText: synopsis,
                synopsisTranslated: false,
                translatedSynopsis: null,
                translatingSynopsis: false,
                onToggleTranslate: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('заголовок + оригинальное название', (tester) async {
    await pumpHeader(tester, synopsis: 'Длинное описание синопсиса. ' * 40);
    expect(find.text('Норагами'), findsOneWidget);
    expect(find.text('ノラガミ'), findsOneWidget);
  });

  testWidgets('без оригинального названия строки нет', (tester) async {
    await pumpHeader(tester, originalTitle: null);
    expect(find.text('ノラガミ'), findsNothing);
  });

  testWidgets('рейтинг: score 8.6 + hover-голоса 1.3k', (tester) async {
    await pumpHeader(tester);
    expect(find.text('ANILIST'), findsOneWidget);
    expect(find.text('8.6'), findsOneWidget);
    expect(find.text('SHIKIMORI'), findsOneWidget);
    expect(find.text('—'), findsOneWidget); // score null → прочерк
  });

  testWidgets('light score and vote ink remain readable on the badge', (
    tester,
  ) async {
    final theme = TsundokuTheme.resolve(
      const VisualPreferences(),
      Brightness.light,
    );
    await pumpHeader(tester, tokens: theme);
    for (final value in ['ANILIST', '8.6', '1.3k', '—']) {
      final label = tester.widget<Text>(find.text(value));
      final a = label.style!.color!.computeLuminance() + .05;
      final b = theme.bgHover.computeLuminance() + .05;
      expect(b / a, greaterThanOrEqualTo(4.5));
    }
  });

  testWidgets('формат голосов: 1317 → 1.3k (formatVotes)', (tester) async {
    expect(formatVotes(1317), '1.3k');
    expect(formatVotes(5), '5');
    expect(formatVotes(999), '999');
  });

  testWidgets('синопсис: clamp 4 строки без expanded, кнопка Read more', (
    tester,
  ) async {
    await pumpHeader(tester, synopsis: 'Длинное описание синопсиса. ' * 40);
    // Кнопка разворота есть (expandable).
    expect(find.textContaining('Читать далее'), findsOneWidget);
    // Секция синопсиса с заголовком.
    expect(find.text('Синопсис'), findsOneWidget);
  });

  testWidgets('synopsis text has a top gap and actions hover without a fill', (
    tester,
  ) async {
    final synopsis = 'Длинное описание синопсиса. ' * 60;
    await pumpHeader(
      tester,
      alternateTitles: ['First title', 'Second title', 'Third title'],
      synopsis: synopsis,
    );
    final translate = find.text('Перевести');
    final toggle = find.text('Читать далее');
    final body = find.byKey(const ValueKey('detail-synopsis-body'));
    final underline = find.byKey(const ValueKey('synopsis-tab-underline'));

    expect(
      tester.getTopLeft(body).dy - tester.getBottomLeft(underline).dy,
      inInclusiveRange(16, 20),
    );
    expect(
      tester.getBottomLeft(translate).dy,
      lessThan(tester.getTopLeft(body).dy),
    );
    expect(
      tester.getTopLeft(toggle).dy,
      greaterThan(tester.getBottomLeft(body).dy),
    );
    expect(tester.getTopLeft(toggle).dx, tester.getTopLeft(body).dx);

    const hover = {WidgetState.hovered};
    for (final finder in [find.text('Названия (3)'), translate, toggle]) {
      final style = tester
          .element(finder)
          .findAncestorWidgetOfExactType<TextButton>()!
          .style!;
      expect(
        style.foregroundColor!.resolve(hover),
        isNot(style.foregroundColor!.resolve({})),
      );
      expect(style.backgroundColor!.resolve(hover), Colors.transparent);
      expect(style.overlayColor!.resolve(hover), Colors.transparent);
    }

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    final collapse = find.text('Свернуть');
    expect(
      tester.getTopLeft(collapse).dy,
      greaterThan(tester.getBottomLeft(body).dy),
    );
    expect(tester.getTopLeft(collapse).dx, tester.getTopLeft(body).dx);
  });

  testWidgets('короткий синопсис → без кнопки разворота', (tester) async {
    await pumpHeader(tester, synopsis: 'Короткое описание');
    expect(find.textContaining('Читать далее'), findsNothing);
    expect(find.text('Короткое описание'), findsOneWidget);
  });

  testWidgets('пустой синопсис → noSynopsis', (tester) async {
    await pumpHeader(tester, synopsis: null);
    expect(find.text('Описание отсутствует.'), findsOneWidget);
  });

  testWidgets('the underline slides between stable 14px synopsis tabs', (
    tester,
  ) async {
    await pumpHeader(
      tester,
      alternateTitles: ['First title', 'Second title', 'Third title'],
      synopsis: 'A short description.',
    );
    final titleTab = find.text('Названия (3)');
    final titleRect = tester.getRect(titleTab);
    final titleStyle = tester
        .element(titleTab)
        .findAncestorWidgetOfExactType<TextButton>()!
        .style!
        .textStyle!
        .resolve({});
    expect(titleStyle?.fontSize, 14);
    expect(titleStyle?.fontWeight, FontWeight.w500);

    final indicator = find.byKey(const ValueKey('synopsis-tab-underline'));
    expect(
      tester.getRect(indicator).top -
          tester.getRect(find.text('Синопсис')).bottom,
      greaterThanOrEqualTo(10),
    );
    final start = tester.getTopLeft(indicator).dx;
    await tester.tap(titleTab);
    await tester.pump();
    expect(tester.getTopLeft(indicator).dx, start);
    await tester.pump(const Duration(milliseconds: 100));
    final moving = tester.getTopLeft(indicator).dx;
    await tester.pumpAndSettle();
    final end = tester.getTopLeft(indicator).dx;
    expect(moving, greaterThan(start));
    expect(moving, lessThan(end));
    expect(tester.getRect(titleTab), titleRect);
    expect(
      tester.getRect(indicator).top - tester.getRect(titleTab).bottom,
      greaterThanOrEqualTo(10),
    );
  });

  testWidgets('the outgoing synopsis cannot take focus during a tab switch', (
    tester,
  ) async {
    await pumpHeader(
      tester,
      alternateTitles: ['First title', 'Second title', 'Third title'],
      synopsis: 'A long description of the story. ' * 60,
    );
    await tester.tap(find.text('Читать далее'));
    await tester.pumpAndSettle();
    expect(find.text('Свернуть'), findsOneWidget);
    final outgoingFocus = find.byWidgetPredicate(
      (widget) => widget is ExcludeFocus && widget.child is ExcludeSemantics,
      skipOffstage: false,
    );
    expect(outgoingFocus, findsNothing);

    await tester.tap(find.text('Названия (3)'));
    await tester.pump();
    expect(tester.widget<ExcludeFocus>(outgoingFocus).excluding, isTrue);
    await tester.pumpAndSettle();
    expect(outgoingFocus, findsNothing);
  });

  for (final (label, synopsis) in [
    ('a long synopsis', 'Длинное описание синопсиса. ' * 40),
    ('no synopsis', null),
  ]) {
    testWidgets('short titles match the height of $label on a narrow screen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpHeader(
        tester,
        alternateTitles: ['First title', 'Second title', 'Third title'],
        synopsis: synopsis,
      );
      final header = find.byType(DetailHeader);
      final height = tester.getSize(header).height;
      expect(tester.getSize(find.text('Second title')).width, greaterThan(0));
      if (synopsis != null) {
        expect(find.text('Читать далее').hitTestable(), findsOneWidget);
        expect(find.byTooltip('Перевести').hitTestable(), findsOneWidget);
      }

      await tester.tap(find.text('Названия (3)'));
      await tester.pumpAndSettle();
      expect(find.text('Third title'), findsOneWidget);
      expect(tester.getSize(header).height, closeTo(height, 1));
      expect(tester.takeException(), isNull);
    });
  }
}
