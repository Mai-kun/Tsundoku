import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart' as i18n;
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/types/index.dart';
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

void main() {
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
    final button = find.bySubtype<OutlinedButton>();
    expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
    expect(tester.takeException(), isNull);
  });
}
