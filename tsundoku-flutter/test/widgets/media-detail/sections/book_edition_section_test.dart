import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart' as i18n;
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/index.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/book_edition_section.dart';

/// Тесты `BookEditionSection.svelte`: строки издания, ISBN-копирование.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  MediaDetail media(Map<String, Object?> extra) => MediaDetail.fromJson({
    'id': 'm1',
    'type': 'book',
    'title': 'Book',
    'status': 1,
    'createdAt': '2024-01-01T00:00:00Z',
    ...extra,
  });

  Future<void> pumpEdition(
    WidgetTester tester, {
    required MediaDetail media,
    i18n.Locale locale = i18n.Locale.ru,
    double width = 1440,
  }) async {
    tester.view.physicalSize = Size(width, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          i18n.tProvider.overrideWithValue(i18n.translationsFor(locale)),
        ],
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: Material(
            child: SingleChildScrollView(
              child: BookEditionSection(media: media),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('строки: издатель, страницы, год, язык, формат', (tester) async {
    await pumpEdition(
      tester,
      media: media({
        'studio': 'Азбука',
        'totalPages': 320,
        'releaseYear': 2018,
        'originalLanguage': 'en',
      }),
    );

    expect(find.text('Об издании'), findsOneWidget);
    expect(find.text('Издатель'), findsOneWidget);
    expect(find.text('Азбука'), findsOneWidget);
    expect(find.text('320 стр.'), findsOneWidget);
    expect(find.text('2018'), findsOneWidget);
    expect(find.text('EN'), findsOneWidget);
    expect(
      find.text('Электронная книга'),
      findsOneWidget,
    ); // format book → дефолт
  });

  testWidgets('ISBN: строка col-span-2 с кнопкой «Копировать»', (tester) async {
    await pumpEdition(
      tester,
      media: media({'isbn': '978-5-17-012345-6'}),
      width: 288,
    );
    final button = find.bySubtype<TextButton>();
    expect(button.hitTestable(), findsOneWidget);
    expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
    expect(tester.takeException(), isNull);

    expect(find.text('ISBN'), findsOneWidget);
    expect(find.text('978-5-17-012345-6'), findsOneWidget);
    expect(find.text('Копировать'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('renders book metadata and copy action in English', (
    tester,
  ) async {
    await pumpEdition(
      tester,
      media: media({'totalPages': 320, 'isbn': '978-5-17-012345-6'}),
      locale: i18n.Locale.en,
    );

    expect(find.text('Publication'), findsOneWidget);
    expect(find.text('320 pages'), findsOneWidget);
    expect(find.text('Copy'), findsOneWidget);
    expect(find.byTooltip('Copy ISBN'), findsOneWidget);
  });

  testWidgets('userPlatform переопределяет формат', (tester) async {
    await pumpEdition(tester, media: media({'userPlatform': 'Печатная'}));

    expect(find.text('Печатная'), findsOneWidget);
    expect(find.text('Электронная книга'), findsNothing);
  });

  testWidgets('формат из provider format ≠ book показывается как есть', (
    tester,
  ) async {
    await pumpEdition(tester, media: media({'format': 'paperback'}));

    expect(find.text('paperback'), findsOneWidget);
  });
}
