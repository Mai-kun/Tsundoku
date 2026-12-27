import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart' as i18n;
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/index.dart';
import 'package:tsundoku_flutter/shared/ui/button.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_image.dart';
import 'package:tsundoku_flutter/widgets/media-detail/relation_grid.dart';
import 'package:tsundoku_flutter/widgets/media-detail/relation_load_button.dart';

class _RelationApi extends TsundokuApi {
  _RelationApi() : super(Dio());

  @override
  Future<List<SourceInfo>> getSources({bool forceRefresh = false}) async =>
      const [
        SourceInfo(
          id: 'tmdb',
          name: 'TMDB',
          description: '',
          mediaTypes: ['movie'],
          requiresApiKey: false,
          optionalApiKey: false,
          isConfigured: true,
          hasKey: false,
          maskedKey: null,
          isEnabled: true,
          isScraper: false,
          isProxied: false,
        ),
      ];
}

class _RetryApi extends _RelationApi {
  int attempts = 0;

  @override
  Future<List<SourceInfo>> getSources({bool forceRefresh = false}) async {
    if (++attempts == 1) throw StateError('provider list unavailable');
    final template = (await super.getSources()).single;
    return [
      for (final name in ['Kitsu', 'AniList'])
        template.copyWith(
          id: name.toLowerCase(),
          name: name,
          mediaTypes: const ['manga'],
        ),
    ];
  }
}

void main() {
  testWidgets(
    'source retry restores selection and requests the chosen provider',
    (tester) async {
      final t = i18n.translationsFor(i18n.Locale.en);
      final api = _RetryApi();
      final calls = <(String, bool)>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiClientProvider.overrideWithValue(api),
            i18n.tProvider.overrideWithValue(t),
          ],
          child: MaterialApp(
            theme: buildTsundokuTheme(),
            home: Material(
              child: RelationLoadButton(
                media: MediaItem.fromJson({
                  'id': 'm1',
                  'type': 'manga',
                  'title': 'First',
                  'status': 1,
                  'createdAt': '2024-01-01T00:00:00Z',
                  'externalSource': 'anilist',
                }),
                kind: 'related',
                currentSource: null,
                loading: false,
                onLoad: (source, {force = false}) => calls.add((source, force)),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(t.recoFlow.sourcesFailed), findsOneWidget);
      expect(calls, isEmpty);
      await tester.tap(find.text(t.common.retry));
      await tester.pumpAndSettle();
      expect(api.attempts, 2);
      final labels = t.mediaDetailUi.relations;
      await tester.tap(find.text(labels.sourceValue(name: 'AniList')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kitsu'));
      await tester.pumpAndSettle();
      expect(calls, [('kitsu', true)]);
      expect(find.text(labels.sourceValue(name: 'Kitsu')), findsOneWidget);
      expect(find.text(t.recoFlow.sourcesFailed), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('relation cards stay aligned and open by click and keyboard', (
    tester,
  ) async {
    final opened = <int>[];
    const providerUrl = 'https://example.invalid/fixture.jpg';
    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiClientProvider.overrideWithValue(_RelationApi())],
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: Material(
            child: SingleChildScrollView(
              child: RelationGrid(
                children: [
                  for (var i = 0; i < 2; i++)
                    RelationCard(
                      title: i == 0 ? 'Title' : 'Long title ' * 10,
                      cover: i == 0 ? null : providerUrl,
                      subtitle: 'Source $i',
                      onOpen: () => opened.add(i),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<TsundokuImage>(find.byType(TsundokuImage)).imageUrl,
      providerUrl,
    );
    final first = find.text('Source 0');
    final second = find.text('Source 1');
    expect(tester.getTopLeft(first).dy, tester.getTopLeft(second).dy);
    await tester.tap(first);
    Focus.of(tester.element(second)).requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(opened, [0, 1]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('related load wraps, supports Enter and locks during a request', (
    tester,
  ) async {
    final t = i18n.translationsFor(i18n.Locale.ru);
    final calls = <(String, bool)>[];
    final loading = ValueNotifier(false);
    addTearDown(loading.dispose);
    final media = MediaItem.fromJson({
      'id': 'm1',
      'type': 'movie',
      'title': 'Solaris',
      'status': 1,
      'createdAt': '2024-01-01T00:00:00Z',
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiClientProvider.overrideWithValue(_RelationApi()),
          i18n.tProvider.overrideWithValue(t),
        ],
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: Material(
            child: Center(
              child: SizedBox(
                width: 288,
                child: MediaQuery(
                  data: const MediaQueryData(textScaler: TextScaler.linear(2)),
                  child: ValueListenableBuilder<bool>(
                    valueListenable: loading,
                    builder: (context, busy, _) => RelationLoadButton(
                      media: media,
                      kind: 'related',
                      currentSource: 'tmdb',
                      loading: busy,
                      onLoad: (source, {force = false}) {
                        calls.add((source, force));
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final label = find.text(t.mediaDetailUi.relations.loadRelated);
    expect(label.hitTestable(), findsOneWidget);
    Focus.of(tester.element(label)).requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(calls, [('tmdb', true)]);
    loading.value = true;
    await tester.pump();
    expect(find.text(t.common.loading), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    final button = find.bySubtype<TsundokuButton>();
    expect(tester.widget<TsundokuButton>(button).onPressed, isNull);
    expect(tester.takeException(), isNull);
  });
}
