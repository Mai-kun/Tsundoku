import 'package:dio/dio.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/features/settings/tabs/import_tab.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';

class _CapturingAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final path = options.path;
    if (path.contains('/api/lists')) {
      return ResponseBody.fromString(
        '[]',
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    if (path.contains('/api/sources')) {
      return ResponseBody.fromString(
        '[]',
        200,
        headers: {
          Headers.contentTypeHeader: ['application/json'],
        },
      );
    }
    return ResponseBody.fromString(
      '{}',
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  testWidgets(
    'ImportTab shows enabled providers and the AniList profile form',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final dio = Dio()..httpClientAdapter = _CapturingAdapter();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
          child: MaterialApp(
            theme: buildTsundokuTheme(tokens: TsundokuTheme.obsidian),
            home: const Scaffold(body: ImportTab()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final provider in [
        'AniList',
        'MangaLib',
        'Steam',
        'Anixart',
        'Свой файл',
      ]) {
        expect(find.text(provider), findsOneWidget);
      }

      // No duplicate submit button next to AniList username input
      expect(find.text('Начать импорт'), findsOneWidget);
      expect(find.text('Импортировать'), findsNothing);

      // Clean section headers without decorative numbering
      expect(find.text('Выберите источник'), findsOneWidget);
      expect(find.text('По никнейму профиля'), findsOneWidget);
      expect(find.text('Никнейм AniList'), findsOneWidget);
      expect(find.text('Загрузить JSON-файл'), findsNothing);
      expect(find.textContaining('1. '), findsNothing);
      expect(find.textContaining('2. '), findsNothing);

      // Let subtitles grow beyond two lines when text scaling requires it.
      final subtitleText = tester.widget<Text>(
        find.text('Профиль пользователя'),
      );
      expect(subtitleText.maxLines, isNull);
      final paragraph = tester.renderObject<RenderParagraph>(
        find.text('Профиль пользователя'),
      );
      expect(paragraph.didExceedMaxLines, isFalse);
      expect(subtitleText.overflow, isNull);
      await tester.tap(find.text('Свой файл'));
      await tester.pumpAndSettle();
      for (final name in [
        'MyAnimeList',
        'Shikimori',
        'Letterboxd',
        'Goodreads',
      ]) {
        expect(find.text(name), findsOneWidget);
      }
    },
  );

  testWidgets('a settings search can open the Goodreads file form', (
    tester,
  ) async {
    final dio = Dio()..httpClientAdapter = _CapturingAdapter();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: const Scaffold(body: ImportTab(initialProviderId: 'goodreads')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Goodreads: My Books'), findsOneWidget);
    expect(find.text('Поддерживаемые форматы: .csv'), findsOneWidget);
    expect(find.text('Никнейм AniList'), findsNothing);
  });
}
