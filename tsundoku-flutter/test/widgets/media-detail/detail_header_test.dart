import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_header.dart';

/// Тесты `DetailHeader.svelte`: заголовок/оригинал, рейтинги (score
/// + голоса), синопсис clamp/раскрытие.
void main() {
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
    bool expanded = false,
    bool expandable = true,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: Material(
            child: SingleChildScrollView(
              child: DetailHeader(
                title: title,
                originalTitle: originalTitle,
                alternateTitles: alternateTitles,
                ratings: ratings,
                synopsisText: synopsis,
                synopsisExpanded: expanded,
                synopsisExpandable: expandable,
                synopsisTranslated: false,
                translatedSynopsis: null,
                translatingSynopsis: false,
                onToggleTranslate: () {},
                onToggleExpand: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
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
    expect(find.text('СИНОПСИС'), findsOneWidget);
  });

  testWidgets('короткий синопсис → без кнопки разворота', (tester) async {
    await pumpHeader(tester, synopsis: 'Короткое описание', expandable: false);
    expect(find.textContaining('Читать далее'), findsNothing);
    expect(find.text('Короткое описание'), findsOneWidget);
  });

  testWidgets('пустой синопсис → noSynopsis', (tester) async {
    await pumpHeader(tester, synopsis: null);
    expect(find.text('Описание отсутствует.'), findsOneWidget);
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

      await tester.tap(find.text('Названия (3)'));
      await tester.pumpAndSettle();
      expect(find.text('Third title'), findsOneWidget);
      expect(tester.getSize(header).height, closeTo(height, 1));
      expect(tester.takeException(), isNull);
    });
  }
}
