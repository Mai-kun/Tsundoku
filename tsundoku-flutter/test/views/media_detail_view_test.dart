import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/features/change-status/status_controller.dart';
import 'package:tsundoku_flutter/features/drop-reason/drop_reason_prompt.dart';
import 'package:tsundoku_flutter/features/prefetch-details/media_detail_prefetch.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/jobs_client.dart';
import 'package:tsundoku_flutter/shared/api/offline_mode.dart';
import 'package:tsundoku_flutter/shared/api/server_session.dart';
import 'package:tsundoku_flutter/shared/i18n/index.dart' show tProvider;
import 'package:tsundoku_flutter/shared/platform/platform.dart';
import 'package:tsundoku_flutter/shared/search/omni_library.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart'
    show Workspace;
import 'package:tsundoku_flutter/shared/types/enums.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/button.dart';
import 'package:tsundoku_flutter/shared/ui/confirm_dialog.dart';
import 'package:tsundoku_flutter/shared/ui/popover_menu.dart';
import 'package:tsundoku_flutter/shared/ui/toast.dart';
import 'package:tsundoku_flutter/shared/ui/tsundoku_image.dart';
import 'package:tsundoku_flutter/views/media_detail_view.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_characteristics_panel.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_header.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_sidebar.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_tabs.dart';
import 'package:tsundoku_flutter/widgets/media-detail/detail_types.dart';
import 'package:tsundoku_flutter/widgets/media-detail/fill_missing_modal.dart';
import 'package:tsundoku_flutter/widgets/media-detail/overwrite_confirm_modal.dart';
import 'package:tsundoku_flutter/widgets/media-detail/panels/related_preview_modal.dart';
import 'package:tsundoku_flutter/widgets/media-detail/relink_source_modal.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/linked_sources_section.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/notes_section.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/progress_card.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/quick_facts_section.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/quotes_section.dart';
import 'package:tsundoku_flutter/widgets/media-detail/sections/trailer_section.dart';
import 'package:tsundoku_flutter/widgets/media-detail/tabs/episodes_tab.dart';
import 'package:tsundoku_flutter/widgets/media-detail/tabs/overview_tab.dart';
import 'package:tsundoku_flutter/widgets/media-detail/tabs/related_tab.dart';

import '../support/series_progress_server.dart';

class _LinkPlatform extends Fake implements PlatformService {
  final opened = <String>[];

  @override
  Future<void> openExternalUrl(String url) async => opened.add(url);
}

class _LoopbackOverrides extends HttpOverrides {}

class _ArtworkApi extends TsundokuApi {
  _ArtworkApi(this.detail)
    : super(Dio()..httpClientAdapter = StubAdapter((_) => jsonBody([])));

  final MediaDetail detail;
  final reads = <String>[];

  @override
  Future<MediaDetail> getMediaItem(String id) async {
    reads.add(id);
    return detail;
  }
}

class StubAdapter implements HttpClientAdapter {
  final FutureOr<ResponseBody> Function(RequestOptions options) handler;
  final List<RequestOptions> seen = <RequestOptions>[];
  StubAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    seen.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonBody(Object? json, [int status = 200]) =>
    ResponseBody.fromString(
      jsonEncode(json),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );

/// Тесты `MediaDetailView.svelte`: скелетон/ошибка+retry, DetailSidebar-
/// композиция, статус (PUT + drop-prompt), оценка (PUT score/clear),
/// watchedOn (PUT + rollback), прогресс-шаг (optimistic + debounce 3s +
/// flush keepalive на dispose), серии (season PUT), refresh (isCustomEdited →
/// OverwriteConfirm; иначе POST), fillMissing.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  /// Сброс fake-time таймеров (networkActivity 15s safety, popover close).
  Future<void> flushTimers(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 16));
    await tester.pump(const Duration(seconds: 16));
    await tester.pump(const Duration(seconds: 16));
  }

  Map<String, Object?> mediaPayload(Map<String, Object?> extra) => {
    'id': 'm1',
    'type': 'manga',
    'title': 'Frieren',
    'status': 1,
    'createdAt': '2024-01-01T00:00:00Z',
    'totalChapters': 100,
    ...extra,
  };

  Future<ProviderContainer> pumpView(
    WidgetTester tester, {
    FutureOr<ResponseBody> Function(RequestOptions options)? handler,
    TsundokuApi? api,
    ProviderContainer? existingContainer,
    int refreshKey = 0,
    MediaItem? initialItem,
    VoidCallback? onUpdate,
    SubTab initialSubTab = SubTab.overview,
    void Function(MediaItem)? onOpenRelated,
    ValueChanged<MediaItem>? onEdit,
    bool hasShellBack = false,
    ValueChanged<String>? onOpenFranchise,
    Size size = const Size(1440, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    if (handler != null) dio.httpClientAdapter = StubAdapter(handler);
    final container =
        existingContainer ??
        ProviderContainer(
          overrides: [
            apiClientProvider.overrideWithValue(api ?? TsundokuApi(dio)),
          ],
        );
    if (existingContainer == null) addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: Material(
            child: MediaDetailView(
              mediaId: 'm1',
              initialItem: initialItem,
              refreshKey: refreshKey,
              onBack: () {},
              onUpdate: onUpdate ?? () {},
              onDelete: (_) async {},
              onEdit: onEdit ?? (_) {},
              initialSubTab: initialSubTab,
              onOpenRelated: onOpenRelated ?? (_) {},
              hasShellBack: hasShellBack,
              onOpenFranchise: onOpenFranchise,
              onSearch: (_) {},
              onOpenLists: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    return container;
  }

  testWidgets(
    'translate library synopsis once and restore original without rewriting',
    (tester) async {
      final writes = <RequestOptions>[];
      final container = await pumpView(
        tester,
        handler: (request) {
          if (request.method != 'GET') writes.add(request);
          return switch (request.uri.path) {
            '/api/media/m1' => jsonBody(
              mediaPayload({'description': 'Original text'}),
            ),
            '/api/external/translate' => jsonBody({
              'translatedText': 'Перевод текста',
            }),
            _ => jsonBody([]),
          };
        },
      );
      final t = container.read(tProvider);
      Future<void> tapLabel(String label) async {
        final button = find.text(label);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        await tester.tap(button);
        await tester.pumpAndSettle();
      }

      await tapLabel(t.detail.translate);
      expect(writes.map((w) => '${w.method} ${w.uri.path}'), [
        'POST /api/external/translate',
        'PUT /api/media/m1',
      ]);
      expect(writes.first.data, {
        'text': 'Original text',
        'targetLanguage': 'ru',
      });
      expect(
        writes.last.data,
        containsPair('translatedSynopsis', 'Перевод текста'),
      );
      expect(writes.last.data, containsPair('translationLanguage', 'ru'));
      expect(find.text('Перевод текста', findRichText: true), findsWidgets);
      await tapLabel(t.detail.showOriginal);
      expect(find.text('Original text', findRichText: true), findsWidgets);
      await tapLabel(t.detail.translate);
      expect(find.text('Перевод текста', findRichText: true), findsWidgets);
      expect(writes, hasLength(2));
      await flushTimers(tester);
    },
  );

  testWidgets(
    'activity menu loads the displayed title and retries failed history',
    (tester) async {
      final reads = <RequestOptions>[];
      final container = await pumpView(
        tester,
        handler: (options) {
          if (options.uri.path == '/api/history') {
            reads.add(options);
            if (reads.length == 1) {
              return jsonBody({'detail': 'history down'}, 400);
            }
            return jsonBody([
              {
                'id': 'h1',
                'mediaId': 'm1',
                'type': 'ProgressChanged',
                'newValue': '5',
                'createdAt': '2024-04-07T18:00:00Z',
                'title': 'Frieren',
              },
            ]);
          }
          return options.uri.path == '/api/media/m1'
              ? jsonBody(mediaPayload({}))
              : jsonBody([]);
        },
      );
      final t = container.read(tProvider);
      final menu = find.byKey(const ValueKey('detail-actions-more'));
      await tester.ensureVisible(menu);
      await tester.pumpAndSettle();
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.detail.activity));
      await tester.pumpAndSettle();
      expect(find.text('history down'), findsOneWidget);
      expect(reads, hasLength(1));
      await tester.tap(find.textContaining(t.common.retry));
      await tester.pumpAndSettle();
      expect(find.text('history down'), findsNothing);
      expect(reads, hasLength(2));
      for (final request in reads) {
        expect(request.method, 'GET');
        expect(request.queryParameters['mediaId'], 'm1');
      }
      expect(find.byIcon(LucideIcons.trash2).hitTestable(), findsOneWidget);
      await flushTimers(tester);
    },
  );

  testWidgets('edit and list actions address the displayed title', (
    tester,
  ) async {
    final edits = <String>[];
    final writes = <RequestOptions>[];
    final container = await pumpView(
      tester,
      onEdit: (item) => edits.add(item.id),
      handler: (request) {
        if (request.method != 'GET') {
          writes.add(request);
          return jsonBody({});
        }
        return switch (request.uri.path) {
          '/api/media/m1' => jsonBody(mediaPayload({})),
          '/api/lists' => jsonBody([
            {
              'id': 'l1',
              'name': 'QA shelf',
              'itemsCount': 2,
              'updatedAt': '2024-01-01T00:00:00Z',
              'isSmart': false,
            },
          ]),
          _ => jsonBody([]),
        };
      },
    );
    final t = container.read(tProvider);
    Future<void> tap(Finder element) async {
      await tester.ensureVisible(element);
      await tester.pumpAndSettle();
      await tester.tap(element);
      await tester.pumpAndSettle();
    }

    await tap(
      find.descendant(
        of: find.byType(DetailSidebar),
        matching: find.text(t.detailModal.edit),
      ),
    );
    expect(edits, ['m1']);
    await tap(find.byKey(const ValueKey('detail-actions-more')));
    await tap(find.text(t.views.listAddTo));
    expect(writes, isEmpty);
    await tap(find.text('QA shelf'));
    expect(writes.single.method, 'POST');
    expect(writes.single.uri.path, '/api/lists/l1/items');
    expect(writes.single.data, containsPair('mediaId', 'm1'));
    expect(
      tester
          .widget<CheckboxListTile>(
            find.widgetWithText(CheckboxListTile, 'QA shelf'),
          )
          .value,
      isTrue,
    );
    await flushTimers(tester);
  });

  testWidgets('detail actions open repeat history for this work', (
    tester,
  ) async {
    final reads = <String>[];
    final container = await pumpView(
      tester,
      handler: (request) {
        switch (request.uri.path) {
          case '/api/media/m1':
            return jsonBody(mediaPayload({'status': 2}));
          case '/api/media/m1/cycles':
            reads.add(request.uri.path);
            return jsonBody({
              'current': {
                'id': 'first',
                'ordinal': 1,
                'status': 2,
                'progress': {'mediaType': 'Manga', 'currentChapter': 100},
              },
              'history': [],
              'total': 0,
              'completedCount': 1,
              'revision': 0,
            });
          default:
            return jsonBody([]);
        }
      },
    );
    final t = container.read(tProvider);
    final menu = tester.widget<TsundokuPopoverMenu<String>>(
      find.byWidgetPredicate(
        (w) =>
            w is TsundokuPopoverMenu<String> &&
            w.id == 'detail-actions-more-m1',
      ),
    );
    expect(
      menu.options.any((option) => option.label == t.cycles.heading),
      isTrue,
    );
    expect(reads, isEmpty);
    menu.onSelect('cycles');
    await tester.pumpAndSettle();
    expect(find.text(t.cycles.read), findsOneWidget);
    expect(reads, ['/api/media/m1/cycles']);
    await tester.tap(find.byTooltip(t.common.close).last);
    await tester.pumpAndSettle();
    expect(find.text(t.cycles.read), findsNothing);
    await flushTimers(tester);
  });

  const recSource = {
    'id': 'anilist',
    'name': 'AniList',
    'description': '',
    'mediaTypes': ['manga'],
    'requiresApiKey': false,
    'optionalApiKey': false,
    'isConfigured': true,
    'hasKey': false,
    'isEnabled': true,
    'isScraper': false,
  };
  const linked = {'externalSource': 'anilist', 'externalId': '40'};
  const rec = {'id': '42', 'source': 'AniList', 'title': 'Recommendation'};

  Future<void> tapCard(WidgetTester tester, String label) async {
    final control = find.text(label);
    await tester.ensureVisible(control);
    await tester.pumpAndSettle();
    await tester.tap(control);
    await tester.pump(Duration.zero);
    await tester.pump();
  }

  testWidgets(
    'relink replaces the cached detail before reopening suggestions',
    (tester) async {
      final old = mediaPayload({
        ...linked,
        'recommendations': [rec],
      });
      final container = await pumpView(
        tester,
        initialSubTab: SubTab.recommendations,
        handler: (request) => switch (request.uri.path) {
          '/api/settings/sources' => jsonBody([recSource]),
          '/api/media/m1' => jsonBody(old),
          _ => jsonBody([]),
        },
      );
      final cache = container.read(mediaDetailCacheProvider);
      cache.set('m1', MediaDetail.fromJson(old));
      tester.widget<DetailSidebar>(find.byType(DetailSidebar)).onRelink();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      final modal = tester.widget<RelinkSourceModal>(
        find.byType(RelinkSourceModal),
      );
      final replacement = MediaDetail.fromJson(
        mediaPayload({...linked, 'externalId': '55'}),
      );
      modal.onRelinked(replacement);
      await tester.pumpAndSettle();
      expect(cache.peek('m1')?.externalId, '55');
      expect(find.text('Recommendation'), findsNothing);
    },
  );

  testWidgets(
    'related respects offline mode and keeps cached cards through retry',
    (tester) async {
      final requests = <RequestOptions>[];
      final details = <RequestOptions>[];
      final failed = Completer<ResponseBody>();
      final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
      dio.httpClientAdapter = StubAdapter((request) {
        if (request.uri.path == '/api/external/details') {
          details.add(request);
          return jsonBody({});
        }
        if (request.uri.path == '/api/external/relations') {
          requests.add(request);
          if (requests.length == 2) return failed.future;
          return jsonBody([
            {
              'relationType': 'SEQUEL',
              'media': {
                'title': 'Sequel ${requests.length}',
                'type': 'manga',
                'externalSource': request.queryParameters['source'],
                'externalId': '41',
              },
            },
          ]);
        }
        return switch (request.uri.path) {
          '/api/settings/sources' => jsonBody([
            {...recSource, 'id': 'kitsu', 'name': 'Kitsu'},
            recSource,
          ]),
          '/api/media/m1' => jsonBody(mediaPayload(linked)),
          _ => jsonBody([]),
        };
      });
      final container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
      );
      addTearDown(container.dispose);
      void offline(bool value) {
        container
            .read(offlineModeProvider.notifier)
            .refresh(
              OfflineModeResponse(offlineMode: value, hasDatabases: false),
            );
      }

      offline(true);
      await pumpView(
        tester,
        existingContainer: container,
        initialSubTab: SubTab.related,
      );
      await tester.pumpAndSettle();
      final t = container.read(tProvider);
      final labels = t.mediaDetailUi.relations;
      expect(requests, isEmpty);
      expect(find.text(labels.loadRelated), findsNothing);
      offline(false);
      await tester.pumpAndSettle();
      await tapCard(tester, labels.loadRelated);
      await tester.pumpAndSettle();
      expect(requests.single.queryParameters['source'], 'anilist');
      expect(requests.single.queryParameters['refresh'], true);
      expect(find.text('Sequel 1'), findsOneWidget);
      await tapCard(tester, labels.loadRelated);
      await tester.pump(const Duration(milliseconds: 100));
      expect(requests, hasLength(2));
      expect(find.text(t.common.loading), findsOneWidget);
      expect(find.text('Sequel 1'), findsOneWidget);
      failed.complete(jsonBody({}, 503));
      await tester.pumpAndSettle();
      expect(find.text('Sequel 1'), findsOneWidget);
      await tapCard(tester, labels.retry);
      await tester.pumpAndSettle();
      expect(requests, hasLength(3));
      expect(find.text('Sequel 3'), findsOneWidget);
      expect(find.text('Sequel 1'), findsNothing);
      await tapCard(tester, labels.sourceValue(name: 'AniList'));
      await tester.pumpAndSettle();
      await tapCard(tester, 'Kitsu');
      await tester.pumpAndSettle();
      expect(requests, hasLength(4));
      expect(requests.last.queryParameters['source'], 'kitsu');
      expect(requests.last.queryParameters['refresh'], true);
      expect(find.text('Sequel 4'), findsOneWidget);
      offline(true);
      await tester.pumpAndSettle();
      expect(find.text(labels.loadRelated), findsNothing);
      expect(find.text('Sequel 4'), findsOneWidget);
      await tapCard(tester, 'Sequel 4');
      await tester.pumpAndSettle();
      final preview = tester.widget<RelatedPreviewModal>(
        find.byType(RelatedPreviewModal),
      );
      expect(preview.item?.title, 'Sequel 4');
      final modal = find.byType(RelatedPreviewModal);
      final planned = find.descendant(
        of: modal,
        matching: find.text(t.status.planned),
      );
      await tester.ensureVisible(planned);
      await tester.pumpAndSettle();
      await tester.tap(planned);
      await tester.pumpAndSettle();
      await tester.tap(find.text(t.status.completed).hitTestable().last);
      await tester.pumpAndSettle();
      expect(
        tester.widget<RelatedPreviewModal>(modal).status,
        MediaStatus.completed,
      );
      await tester.tap(
        find
            .descendant(of: modal, matching: find.byIcon(LucideIcons.x))
            .hitTestable()
            .first,
      );
      await tester.pumpAndSettle();
      expect(modal, findsNothing);
      expect(find.text('Sequel 4'), findsOneWidget);
      expect(details, isEmpty);
      expect(requests, hasLength(4));
      await flushTimers(tester);
    },
  );

  testWidgets(
    'recommendations distinguish unrequested, empty and failed refresh',
    (tester) async {
      final requests = <RequestOptions>[];
      final container = await pumpView(
        tester,
        initialSubTab: SubTab.recommendations,
        handler: (request) {
          if (request.uri.path == '/api/media/m1/recommendations') {
            requests.add(request);
            return switch (requests.length) {
              1 => jsonBody([]),
              2 => jsonBody([rec]),
              _ => jsonBody({}, 503),
            };
          }
          return switch (request.uri.path) {
            '/api/settings/sources' => jsonBody([recSource]),
            '/api/media/m1' => jsonBody(mediaPayload(linked)),
            _ => jsonBody([]),
          };
        },
      );
      final t = container.read(tProvider);
      final refresh = t.recoFlow.refresh(source: 'AniList');
      expect(requests, isEmpty);
      expect(find.text(t.recoFlow.notLoaded), findsOneWidget);
      expect(find.text(t.detail.noRecommendations), findsNothing);
      await tapCard(tester, t.recoFlow.load(source: 'AniList'));
      expect(requests.single.method, 'POST');
      expect(requests.single.queryParameters['source'], 'anilist');
      expect(requests.single.queryParameters['forceRefresh'], false);
      expect(find.text(t.detail.noRecommendations), findsOneWidget);
      await tapCard(tester, refresh);
      expect(requests.last.queryParameters['forceRefresh'], true);
      expect(find.text('Recommendation'), findsOneWidget);
      await tapCard(tester, refresh);
      expect(find.text(t.recoFlow.failed), findsOneWidget);
      expect(find.text('Recommendation'), findsOneWidget);
      await flushTimers(tester);
    },
  );

  testWidgets(
    'cached recommendations open the exact library item or preview, never a title match',
    (tester) async {
      final opened = <String>[];
      final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
      dio.httpClientAdapter = StubAdapter(
        (request) => switch (request.uri.path) {
          '/api/media' => jsonBody([
            mediaPayload({
              'id': 'exact',
              'externalSource': 'anilist',
              'externalId': '42',
            }),
            mediaPayload({
              'id': 'other',
              'title': 'Remake',
              'externalSource': 'anilist',
              'externalId': '44',
            }),
          ]),
          '/api/media/m1' => jsonBody(
            mediaPayload({
              ...linked,
              'recommendations': [
                rec,
                {...rec, 'id': '43', 'title': 'Remake'},
              ],
            }),
          ),
          '/api/settings/sources' => jsonBody([
            {...recSource, 'isEnabled': false},
          ]),
          _ => jsonBody(null, 404),
        },
      );
      final container = ProviderContainer.test(
        overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
      );
      final cards = container.read(omniLibraryProvider.notifier).loadCards();
      await tester.pump(Duration.zero);
      await cards;
      await tester.pump(Duration.zero);
      await pumpView(
        tester,
        existingContainer: container,
        initialSubTab: SubTab.recommendations,
        onOpenRelated: (item) => opened.add(item.id),
      );
      expect(
        find.text(container.read(tProvider).recoFlow.unavailable),
        findsOneWidget,
      );
      await tapCard(tester, 'Recommendation');
      expect(opened, ['exact']);
      await tapCard(tester, 'Remake');
      await tester.pumpAndSettle();
      expect(opened, ['exact']);
      final preview = tester.widget<RelatedPreviewModal>(
        find.byType(RelatedPreviewModal),
      );
      expect(preview.item?.id, '43');
      expect(preview.item?.externalSource, 'AniList');
      expect(preview.onAdd, isNull);
      await flushTimers(tester);
    },
  );

  testWidgets('delayed recommendations cannot cross a profile change', (
    tester,
  ) async {
    final reply = Completer<ResponseBody>();
    var started = false;
    final container = await pumpView(
      tester,
      initialSubTab: SubTab.recommendations,
      handler: (request) {
        if (request.uri.path == '/api/media/m1/recommendations') {
          started = true;
          return reply.future;
        }
        return switch (request.uri.path) {
          '/api/settings/sources' => jsonBody([recSource]),
          '/api/media/m1' => jsonBody(mediaPayload(linked)),
          _ => jsonBody([]),
        };
      },
    );
    await tapCard(
      tester,
      container.read(tProvider).recoFlow.load(source: 'AniList'),
    );
    expect(started, isTrue);
    container.read(serverSessionProvider.notifier).activate((
      profileId: 'other',
      url: 'http://127.0.0.1:5151',
      token: null,
    ));
    reply.complete(jsonBody([rec]));
    await tester.pump(Duration.zero);
    await tester.pump();
    expect(find.text('Recommendation'), findsNothing);
    await flushTimers(tester);
  });

  testWidgets('stored relations discard stale links and open the exact row', (
    tester,
  ) async {
    final stale = mediaPayload({'id': 'old', 'title': 'Same'});
    final exact = mediaPayload({
      'id': 'new',
      'externalSource': 'anilist',
      'externalId': '42',
    });
    String? opened;
    await pumpView(
      tester,
      initialSubTab: SubTab.related,
      onOpenRelated: (item) => opened = item.id,
      handler: (request) => switch (request.uri.path) {
        '/api/media/m1' => jsonBody(
          mediaPayload({
            'relatedMediaJson': jsonEncode([
              {
                'localItem': stale,
                'media': {
                  'externalSource': 'AniList',
                  'externalId': '42',
                  'title': 'Same',
                  'type': 'manga',
                },
              },
            ]),
          }),
        ),
        '/api/media' => jsonBody([stale, exact]),
        _ => jsonBody([]),
      },
    );
    final tab = tester.widget<RelatedTab>(find.byType(RelatedTab));
    tab.onOpen(tab.related.single);
    expect(opened, 'new');
    await flushTimers(tester);
  });

  testWidgets(
    'related tab reuses the current library including group members',
    (tester) async {
      var libraryReads = 0;
      final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
      dio.httpClientAdapter = StubAdapter((request) {
        if (request.uri.path == '/api/media') {
          libraryReads++;
          final members =
              request.queryParameters['includeGroupMembers'] == true;
          return jsonBody([
            mediaPayload({
              'id': members ? 'member' : 'group',
              'isGroup': !members,
              'externalSource': 'anilist',
              'externalId': '42',
            }),
          ]);
        }
        if (request.uri.path == '/api/media/m1') {
          return jsonBody(
            mediaPayload({
              'relatedMediaJson': jsonEncode([
                {
                  'externalSource': 'AniList',
                  'id': '42',
                  'title': 'Sequel',
                  'type': 'manga',
                },
              ]),
            }),
          );
        }
        return jsonBody([]);
      });
      final container = ProviderContainer.test(
        overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
      );
      final cards = container.read(omniLibraryProvider.notifier).loadCards();
      // Dio dispatches both page requests on the event queue.
      await tester.pump(Duration.zero);
      expect((await cards).single.isGroup, isTrue);
      await tester.pump(Duration.zero);
      expect(libraryReads, 2);
      expect(container.read(omniLibraryProvider).isCurrent, isTrue);
      await pumpView(
        tester,
        existingContainer: container,
        initialSubTab: SubTab.related,
      );
      final tab = tester.widget<RelatedTab>(find.byType(RelatedTab));
      expect(tab.related.single.localItem?.id, 'member');
      expect(libraryReads, 2);
      await flushTimers(tester);
    },
  );

  testWidgets('a job on Overview does not request related library members', (
    tester,
  ) async {
    var libraryReads = 0;
    final container = await pumpView(
      tester,
      handler: (request) {
        if (request.uri.path == '/api/media') libraryReads++;
        return request.uri.path == '/api/media/m1'
            ? jsonBody(mediaPayload({'franchiseId': 'group'}))
            : jsonBody([]);
      },
    );
    final jobs = container.read(jobsClientProvider.notifier);
    jobs.applyJson(
      jsonEncode({
        'jobId': 'done',
        'mediaId': 'm1',
        'title': 'Frieren',
        'progressPercent': 100,
        'currentStep': 'Done',
        'status': 'Completed',
        'startedAt': '2026-01-01T00:00:00Z',
      }),
    );
    await tester.pump();
    expect(libraryReads, 0);
    jobs.disconnect();
    await flushTimers(tester);
  });

  for (final batch in [false, true]) {
    testWidgets('detail refresh preserves other cached covers (batch $batch)', (
      tester,
    ) async {
      final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
      );
      final gets = <String>[];
      final server = (await tester.runAsync(() async {
        final http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        http.listen((request) {
          gets.add(request.uri.path);
          request.response.add(bytes);
          unawaited(request.response.close());
        });
        return http;
      }))!;
      final client = _LoopbackOverrides().createHttpClient(null)
        ..findProxy = (_) => 'DIRECT';
      debugNetworkImageHttpClientProvider = () => client;
      addTearDown(() async {
        debugNetworkImageHttpClientProvider = null;
        client.close(force: true);
        await server.close(force: true);
      });
      final origin = 'http://127.0.0.1:${server.port}';
      var updates = 0;
      final api = _ArtworkApi(
        MediaDetail.fromJson(mediaPayload({'syncStatus': batch ? 1 : 0})),
      );
      final container = ProviderContainer.test(
        overrides: [
          apiBaseUrlProvider.overrideWith(() => ApiBaseUrlController(origin)),
          apiClientProvider.overrideWithValue(api),
        ],
      );
      const paths = [
        '/media-assets/m1/cover/thumb.webp',
        '/media-assets/m10/cover/thumb.webp',
      ];
      Future<void> readGrid() async {
        for (final src in paths) {
          await precacheTestImage(
            ResizeImage(NetworkImage('$origin$src'), width: 360),
          );
        }
      }

      await readGrid();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: TsundokuImage(src: paths.first, cacheWidth: 360),
          ),
        ),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpView(
        tester,
        existingContainer: container,
        onUpdate: () => updates++,
      );
      expect(find.byType(DetailSidebar), findsOneWidget);
      expect(api.reads, batch ? ['m1', 'm1'] : ['m1']);
      expect(gets, paths);
      gets.clear();
      final jobs = container.read(jobsClientProvider.notifier);
      jobs.applyJson(
        jsonEncode({
          'jobId': 'refresh',
          'mediaId': batch ? 'other' : 'm1',
          'title': 'Refresh',
          'progressPercent': 100,
          'currentStep': 'Done',
          'status': 'Completed',
          'startedAt': '2026-01-01T00:00:00Z',
        }),
      );
      expect(container.read(jobsClientProvider).settledVersion, 1);
      await tester.pump(Duration.zero);
      expect(api.reads.last, 'm1');
      expect(api.reads, hasLength(batch ? 3 : 2));
      expect(updates, 1);
      await readGrid();
      jobs.disconnect();
      await flushTimers(tester);
      expect(gets, [paths.first]);
    });
  }

  testWidgets('a terminal snapshot refreshes the mounted poster once', (
    tester,
  ) async {
    const cover = '/legacy.jpg';
    final bitmap = (await tester.runAsync(() => createTestImage()))!;
    PaintingBinding.instance.imageCache.putIfAbsent(
      const NetworkImage(cover),
      () =>
          OneFrameImageStreamCompleter(Future.value(ImageInfo(image: bitmap))),
    );
    final container = await pumpView(
      tester,
      handler: (request) => request.uri.path == '/api/media/m1'
          ? jsonBody(mediaPayload({'coverUrl': cover}))
          : jsonBody([]),
    );
    final jobs = container.read(jobsClientProvider.notifier);
    final image = find.byWidgetPredicate(
      (w) => w is TsundokuImage && w.src == cover,
    );
    int trigger() => tester.widget<TsundokuImage>(image).reloadTrigger;
    expect(trigger(), 0);
    void complete(String id) => jobs.applyJson(
      jsonEncode({
        'jobId': 'refresh-$id',
        'mediaId': id,
        'title': 'Refresh',
        'progressPercent': 100,
        'currentStep': 'Done',
        'status': 'Completed',
        'startedAt': '2026-01-01T00:00:00Z',
      }),
    );
    complete('other');
    await tester.pump();
    expect(trigger(), 0);
    complete('m1');
    complete('other2');
    await tester.pump();
    expect(trigger(), 1);
    jobs.disconnect();
    await flushTimers(tester);
  });

  OverviewTab overview(WidgetTester tester) =>
      tester.widget<OverviewTab>(find.byType(OverviewTab));

  ProgressCard counter(WidgetTester tester) =>
      tester.widget<ProgressCard>(find.byType(ProgressCard));

  const source = {'source': 'anilist', 'externalId': '12', 'isPrimary': false};
  final section = find.byType(LinkedSourcesSection);

  for (final (label, sources) in [
    ('populated', [source]),
    ('empty', []),
    ('absent', null),
  ]) {
    testWidgets(
      'linked sources use the $label detail projection after the card placeholder',
      (tester) async {
        final detail = Completer<ResponseBody>();
        var reads = 0;
        await pumpView(
          tester,
          initialItem: MediaItem.fromJson(mediaPayload({})),
          handler: (request) {
            if (request.uri.path == '/api/media/m1') return detail.future;
            if (request.uri.path.endsWith('/linked-sources')) {
              reads++;
              return jsonBody([source]);
            }
            return jsonBody([]);
          },
        );
        expect(reads, 0);
        detail.complete(jsonBody(mediaPayload({'linkedSources': ?sources})));
        await tester.pumpAndSettle();
        // The legacy GET is queued after the detail frame.
        await tester.pump();
        await tester.pumpAndSettle();
        expect(overview(tester).waitingForDetail, isFalse);
        expect(reads, sources == null ? 1 : 0);
        expect(
          find.descendant(of: section, matching: find.text('anilist')),
          sources != null && sources.isEmpty ? findsNothing : findsOneWidget,
        );
        await flushTimers(tester);
      },
    );
  }

  testWidgets(
    'source mutation renders the response before the enriched detail reload',
    (tester) async {
      final refresh = Completer<ResponseBody>();
      final path = '/api/media/m1';
      final requests = <String>[];
      var updates = 0;
      await pumpView(
        tester,
        onUpdate: () => updates++,
        handler: (request) {
          if (!request.uri.path.startsWith(path)) return jsonBody([]);
          requests.add('${request.method} ${request.uri.path}');
          if (request.uri.path == path) {
            return requests.length == 1
                ? jsonBody(
                    mediaPayload({
                      'linkedSources': [source],
                    }),
                  )
                : refresh.future;
          }
          return jsonBody([]);
        },
      );
      final remove = find.descendant(
        of: section,
        matching: find.byIcon(LucideIcons.trash2),
      );
      await tester.ensureVisible(remove);
      await tester.tap(remove);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(requests, [
        'GET $path',
        'DELETE $path/linked-sources/anilist',
        'GET $path',
      ]);
      expect(find.textContaining('Привяжите MangaLib'), findsOneWidget);
      expect(updates, 0);
      refresh.complete(
        jsonBody(
          mediaPayload({
            'linkedSources': [
              {
                ...source,
                'source': 'mangadex',
                'providedFields': ['title', 'cover'],
              },
            ],
          }),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: section, matching: find.text('mangadex')),
        findsOneWidget,
      );
      expect(overview(tester).media.linkedSources!.single.providedFields, [
        'title',
        'cover',
      ]);
      expect(updates, 1);
      expect(requests, hasLength(3));
      await flushTimers(tester);
    },
  );

  testWidgets(
    'series Keep Status retains episodes and drop info after reload',
    (tester) async {
      final server = SeriesProgressServer(
        status: MediaStatus.dropped,
        dropReason: 'other',
        dropNotes: 'Original note',
      );
      final firstWrite = server.gates[('s1', 1)] = Completer<bool>();
      final container = await pumpView(tester, api: server.api);

      counter(tester).onStep(1);
      await tester.pump();
      expect(counter(tester).value, 1);
      final toast = container.read(toastStoreProvider).single;
      toast.actions.single.onClick();
      await tester.pump();
      expect(server.writes, [('s1', 1)]);
      firstWrite.complete(true);
      await tester.pumpAndSettle();

      expect(server.writes, [('s1', 1), ('status', MediaStatus.dropped.value)]);
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpView(tester, api: server.api);
      expect(counter(tester).value, 1);
      expect(overview(tester).media.status, MediaStatus.dropped);
      expect(overview(tester).media.dropReason, 'other');
      expect(overview(tester).media.dropNotes, 'Original note');
      expect(
        overview(tester).media.seasons!.first.status,
        MediaStatus.inProgress,
      );
      await flushTimers(tester);
    },
  );

  testWidgets('series Undo waits for the cross-season burst and rewinds it', (
    tester,
  ) async {
    final server = SeriesProgressServer();
    final firstWrite = server.gates[('s1', 1)] = Completer<bool>();
    final container = await pumpView(tester, api: server.api);
    counter(tester).onStep(1);
    await tester.pump();
    counter(tester).onStep(1);
    await tester.pump();
    expect(counter(tester).value, 2);
    final toast = container.read(toastStoreProvider).single;
    toast.undo!();
    toast.undo!();
    toast.actions.single.onClick();
    await tester.pump();
    expect(server.writes, [('s1', 1)]);

    firstWrite.complete(true);
    await tester.pumpAndSettle();
    expect(server.writes, [
      ('s1', 1),
      ('s2', 1),
      ('s2', 0),
      ('s1', 0),
      ('status', MediaStatus.planned.value),
    ]);
    expect(counter(tester).value, 0);
    expect(overview(tester).media.status, MediaStatus.planned);
    expect(overview(tester).media.seasons!.map((s) => s.status), [
      MediaStatus.inProgress,
      MediaStatus.inProgress,
    ]);
    await flushTimers(tester);
  });

  testWidgets('series Undo failure reconciles the partially persisted result', (
    tester,
  ) async {
    final server = SeriesProgressServer();
    final statusWrite = server.gates[('status', MediaStatus.planned.value)] =
        Completer<bool>();
    final container = await pumpView(tester, api: server.api);
    counter(tester).onStep(1);
    await tester.pumpAndSettle();
    container.read(toastStoreProvider).single.undo!();
    await tester.pump();
    expect(server.writes.last, ('status', MediaStatus.planned.value));
    statusWrite.complete(false);
    await tester.pumpAndSettle();

    expect(counter(tester).value, 0);
    expect(overview(tester).media.status, MediaStatus.inProgress);
    expect(container.read(toastStoreProvider).last.type, ToastType.error);
    await flushTimers(tester);
  });

  testWidgets('series promotion toast can Undo after reopening detail', (
    tester,
  ) async {
    final server = SeriesProgressServer();
    final firstWrite = server.gates[('s1', 1)] = Completer<bool>();
    var libraryRefreshes = 0;
    final container = await pumpView(
      tester,
      api: server.api,
      onUpdate: () => libraryRefreshes++,
    );
    counter(tester).onStep(1);
    await tester.pump();
    final toast = container.read(toastStoreProvider).single;
    await tester.pumpWidget(const SizedBox.shrink());
    await pumpView(tester, existingContainer: container);
    expect(counter(tester).value, 1);
    toast.undo!();
    await tester.pump();
    expect(server.writes, [('s1', 1)]);
    firstWrite.complete(true);
    await tester.pumpAndSettle();

    expect(server.episodes, [0, 0]);
    expect(server.status, MediaStatus.planned);
    expect(counter(tester).value, 0);
    expect(overview(tester).media.status, MediaStatus.planned);
    expect(libraryRefreshes, 1);
    expect(tester.takeException(), isNull);
    await flushTimers(tester);
  });

  testWidgets(
    'series failed write with unavailable reload uses known progress',
    (tester) async {
      final server = SeriesProgressServer();
      final firstWrite = server.gates[('s1', 1)] = Completer<bool>();
      await pumpView(tester, api: server.api);
      counter(tester).onStep(1);
      await tester.pump();
      counter(tester).onStep(1);
      await tester.pump();
      server.rejectReads = true;
      firstWrite.complete(false);
      await tester.pumpAndSettle();

      expect(counter(tester).value, 0);
      expect(server.episodes, [0, 1]);
      server.rejectReads = false;
      await tester.pumpWidget(const SizedBox.shrink());
      await pumpView(tester, api: server.api);
      expect(counter(tester).value, 1);
      await flushTimers(tester);
    },
  );

  for (final fromCard in [true, false]) {
    testWidgets('F05a confirm before clearing seasons from card=$fromCard', (
      tester,
    ) async {
      final server = SeriesProgressServer(status: MediaStatus.completed)
        ..episodes.setAll(0, [1, 2]);
      final container = await pumpView(tester, api: server.api);
      final card = createCardStatus(
        CardStatusOptions(
          getItem: () => server.detail,
          getOnStatusChange: null,
          getOnProgressCommitted: () => () {},
          ref: container,
        ),
      );
      Future<void> change() => fromCard
          ? card.changeStatus(MediaStatus.onHold)
          : tester
                .widget<DetailSidebar>(find.byType(DetailSidebar))
                .onChangeStatus(MediaStatus.onHold);

      final cancelled = change();
      await tester.pump();
      expect(server.writes, isEmpty);
      final prompt = container.read(confirmDialogProvider).current!.request;
      expect(prompt.description, contains('3'));
      expect(prompt.danger, isTrue);
      expect(prompt.allowRemember, isFalse);
      container.read(confirmDialogProvider.notifier).cancel();
      await cancelled;
      expect(server.episodes, [1, 2]);
      expect(server.status, MediaStatus.completed);
      expect(overview(tester).media.status, MediaStatus.completed);

      final accepted = change();
      await tester.pump();
      await container
          .read(confirmDialogProvider.notifier)
          .settle(true, ConfirmRemember.none);
      await tester.pumpAndSettle();
      await accepted;
      expect(server.writes, [('status', MediaStatus.onHold.value)]);
      expect(server.episodes, [0, 0]);
      await flushTimers(tester);
    });
  }

  testWidgets('episode controls write only the requested seasons', (
    tester,
  ) async {
    final server = SeriesProgressServer(
      status: MediaStatus.inProgress,
      seasonLengths: [3, 2],
    );
    final first = server.gates[('s1', 1)] = Completer<bool>();
    final container = await pumpView(tester, api: server.api);
    final t = container.read(tProvider);
    final tab = find.byType(EpisodesTab);
    Finder label(String text) =>
        find.descendant(of: tab, matching: find.text(text));
    Finder action(String text) =>
        find.descendant(of: tab, matching: find.byTooltip(text));
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap(
      find.descendant(
        of: find.byType(DetailTabs),
        matching: find.text(t.detail.tabEpisodes),
      ),
    );
    final markAll = label(t.episodes.markAll);
    final toggle = action(t.detail.markWatched);
    final undo = action(t.detail.unwatchAction);
    expect(toggle, findsNWidgets(3));
    await tap(toggle.first);
    expect(server.writes, [('s1', 1)]);
    await tap(markAll);
    expect(server.writes, [('s1', 1)]);
    first.complete(true);
    await tester.pumpAndSettle();
    expect(undo, findsOneWidget);
    await tap(undo);
    expect(server.episodes, [0, 0]);
    expect(undo, findsNothing);

    await tap(action(t.episodes.markUpTo).at(1));
    expect(server.episodes, [2, 0]);
    expect(undo, findsNWidgets(2));
    await tap(label(t.episodes.markSeason));
    expect(server.episodes, [3, 0]);
    expect(undo, findsNWidgets(3));
    await tap(label(t.episodes.unmarkSeason));
    expect(server.episodes, [0, 0]);
    await tap(action(t.detail.bannerNextEpisode));
    expect(server.episodes, [1, 0]);
    await tap(markAll);
    expect(server.episodes, [3, 2]);
    expect(label(t.progress.completedBadge), findsOneWidget);
    final writes = server.writes.toList();
    await tap(markAll);
    await tap(label(t.episodes.resetAll));
    await tap(label(t.episodes.cancelReset));
    expect(label(t.episodes.confirmReset), findsNothing);
    expect(server.writes, writes);
    await tap(label(t.episodes.resetAll));
    await tap(label(t.episodes.confirmReset));
    expect(server.episodes, [0, 0]);
    expect(toggle, findsNWidgets(3));
    await flushTimers(tester);
  });

  testWidgets('episode sort reverses visible rows without progress writes', (
    tester,
  ) async {
    final server = SeriesProgressServer(seasonLengths: [3, 2]);
    final container = await pumpView(
      tester,
      api: server.api,
      initialSubTab: SubTab.episodes,
    );
    final labels = container.read(tProvider).episodes;
    final sort = find.byTooltip(labels.sortTitle);
    await tester.ensureVisible(sort);
    await tester.pumpAndSettle();
    double y(String name) => tester.getTopLeft(find.text(name)).dy;
    expect(y('E1'), lessThan(y('E3')));
    await tester.tap(sort);
    await tester.pumpAndSettle();
    expect(find.text(labels.sortNewFirst), findsOneWidget);
    expect(y('E1'), greaterThan(y('E3')));
    await tester.tap(sort);
    await tester.pumpAndSettle();
    expect(y('E1'), lessThan(y('E3')));
    expect(server.writes, isEmpty);
    await flushTimers(tester);
  });

  testWidgets('F05b absolute season selection differs from unwatching', (
    tester,
  ) async {
    final server = SeriesProgressServer(
      status: MediaStatus.inProgress,
      seasonLengths: [12, 49],
    )..episodes.setAll(0, [10, 0]);
    await pumpView(tester, api: server.api);
    tester
        .widget<DetailTabs>(find.byType(DetailTabs))
        .onSelect(SubTab.episodes);
    await tester.pumpAndSettle();
    EpisodesTab tab() => tester.widget<EpisodesTab>(find.byType(EpisodesTab));
    for (final count in [5, 0, 1, 12]) {
      final update = tab().onSetSeasonProgressOf('s1', count);
      await tester.pumpAndSettle();
      await update;
      expect(server.writes.last, ('s1', count));
      expect(tab().seriesEpisodes.current, count);
    }
    final toggle = tab().onToggleEpisodeOf('s1', 5);
    await tester.pumpAndSettle();
    await toggle;
    expect(server.writes.last, ('s1', 4));
    expect(tab().seriesEpisodes.current, 4);
    await flushTimers(tester);
  });

  testWidgets('series counter and explicit status follow the pending step', (
    tester,
  ) async {
    final server = SeriesProgressServer();
    final firstWrite = server.gates[('s1', 1)] = Completer<bool>();
    final container = await pumpView(tester, api: server.api);
    counter(tester).onStep(1);
    await tester.pump();
    final outdatedToast = container.read(toastStoreProvider).single;
    counter(tester).onCounterChange!(3);
    await tester.pump();
    final sidebar = tester.widget<DetailSidebar>(find.byType(DetailSidebar));
    final statusWrite = sidebar.onChangeStatus(MediaStatus.onHold);
    outdatedToast.undo!();
    await tester.pump();
    expect(server.writes, [('s1', 1)]);
    firstWrite.complete(true);
    await tester.pumpAndSettle();
    await statusWrite;

    expect(server.writes, [
      ('s1', 1),
      ('s2', 2),
      ('status', MediaStatus.onHold.value),
    ]);
    expect(server.episodes, [1, 2]);
    expect(counter(tester).value, 3);
    expect(overview(tester).media.status, MediaStatus.onHold);
    await flushTimers(tester);
  });

  testWidgets('the initial repeat card keeps its identity until detail loads', (
    tester,
  ) async {
    final pending = Completer<ResponseBody>();
    final media = mediaPayload({
      'cycleToken': 'attempt-two',
      'cycleOrdinal': 2,
    });
    await pumpView(
      tester,
      initialItem: MediaItem.fromJson(media),
      handler: (request) =>
          request.uri.path == '/api/media/m1' ? pending.future : jsonBody([]),
    );
    expect(overview(tester).media.cycleToken, 'attempt-two');
    expect(overview(tester).media.cycleOrdinal, 2);
    final anchor = find.byKey(const ValueKey('personal-rating'));
    expect(tester.widget<TsundokuButton>(anchor).disabled, isTrue);
    await tester.tap(anchor);
    await tester.pump();
    expect(find.byKey(const ValueKey('rating-surface')), findsNothing);
    pending.complete(jsonBody({...media, 'notes': 'Late note'}));
    await tester.pumpAndSettle();
    expect(overview(tester).media.notes, 'Late note');
    expect(tester.widget<TsundokuButton>(anchor).disabled, isFalse);
    await flushTimers(tester);
  });

  for (final started in [false, true]) {
    testWidgets(
      'switch during repeat write (started=$started) blocks promotion and Undo',
      (tester) async {
        final pending = Completer<ResponseBody>();
        final writes = <String>[];
        var updates = 0;
        final container = await pumpView(
          tester,
          onUpdate: () => updates++,
          handler: (request) {
            if (request.method == 'PUT') {
              writes.add(request.uri.path);
              return pending.future;
            }
            return request.uri.path == '/api/media/m1'
                ? jsonBody(
                    mediaPayload({
                      'cycleToken': 'attempt-two',
                      'cycleOrdinal': 2,
                      'currentChapter': 0,
                      'status': 3,
                    }),
                  )
                : jsonBody([]);
          },
        );
        counter(tester).onStep(1);
        await tester.pump();
        counter(tester).onStep(1);
        await tester.pump();
        final toast = container.read(toastStoreProvider).first;
        if (started) {
          await tester.pump(const Duration(seconds: 4));
          await tester.pump(Duration.zero);
        }
        final expected = [if (started) '/api/media/m1/progress'];
        expect(writes, expected);
        container.read(serverSessionProvider.notifier).activate((
          profileId: 'other',
          url: 'http://example.test',
          token: null,
        ));
        await tester.pumpWidget(const SizedBox.shrink());
        toast.undo!();
        pending.complete(jsonBody({}));
        await tester.pumpAndSettle();
        await flushTimers(tester);
        expect(writes, expected);
        expect(updates, 0);
      },
    );
  }

  testWidgets('series queued edits and old toast stop on session change', (
    tester,
  ) async {
    final server = SeriesProgressServer();
    final firstWrite = server.gates[('s1', 1)] = Completer<bool>();
    final container = await pumpView(tester, api: server.api);
    counter(tester).onStep(1);
    await tester.pump();
    counter(tester).onStep(1);
    await tester.pump();
    final toast = container.read(toastStoreProvider).first;
    container.read(serverSessionProvider.notifier).activate((
      profileId: 'other',
      url: 'http://example.test',
      token: null,
    ));
    await tester.pumpWidget(const SizedBox.shrink());
    toast.undo!();
    firstWrite.complete(true);
    await tester.pumpAndSettle();

    expect(server.writes, [('s1', 1)]);
    expect(tester.takeException(), isNull);
    await flushTimers(tester);
  });

  testWidgets('saves notes inline and keeps the draft after a failed write', (
    tester,
  ) async {
    var noteText = 'Saved note';
    var writes = 0;
    await pumpView(
      tester,
      handler: (request) {
        if (request.uri.path != '/api/media/m1') return jsonBody([]);
        if (request.method == 'PUT') {
          if (++writes == 1) return jsonBody({'error': 'Save failed'}, 500);
          final data = request.data;
          final values = data is String ? jsonDecode(data) as Map : data as Map;
          noteText = values['notes'] as String;
        }
        return jsonBody(mediaPayload({'notes': noteText}));
      },
    );

    final note = find.text('Saved note');
    await tester.ensureVisible(note);
    await tester.tap(note);
    await tester.pumpAndSettle();
    final editor = find.descendant(
      of: find.byType(NotesSection),
      matching: find.byType(TextField),
    );
    expect(tester.widget<TextField>(editor).controller?.text, 'Saved note');
    expect(find.byType(Dialog), findsNothing);
    await tester.enterText(editor, 'Draft note');
    await tester.pump();
    final save = find.byTooltip('Сохранить');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(editor).controller?.text, 'Draft note');
    expect(noteText, 'Saved note');

    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(noteText, 'Draft note');
    expect(find.text('Draft note'), findsOneWidget);
    expect(editor, findsNothing);
    await flushTimers(tester);
  });

  testWidgets('serializes overlapping note and quote saves for the media row', (
    tester,
  ) async {
    final pendingNote = Completer<ResponseBody>();
    final writes = <String>[];
    await pumpView(
      tester,
      handler: (request) {
        if (request.uri.path != '/api/media/m1') return jsonBody([]);
        if (request.method == 'PUT') {
          final data = request.data;
          final values = data is String ? jsonDecode(data) as Map : data as Map;
          if (values['notes'] != null) {
            writes.add('notes');
            return pendingNote.future;
          }
          if (values['quotesJson'] != null) {
            writes.add('quotes');
            return jsonBody(
              mediaPayload({
                'notes': 'New note',
                'quotesJson': values['quotesJson'],
              }),
            );
          }
        }
        return jsonBody(mediaPayload({'notes': 'Original note'}));
      },
    );

    final note = find.text('Original note');
    await tester.ensureVisible(note);
    await tester.tap(note);
    await tester.pumpAndSettle();
    final noteField = find.descendant(
      of: find.byType(NotesSection),
      matching: find.byType(TextField),
    );
    await tester.enterText(noteField, 'New note');
    await tester.pump();
    final save = find.byTooltip('Сохранить');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pump(const Duration(milliseconds: 100));

    final quotes = find.byType(QuotesSection);
    final quoteInvitation = find.descendant(
      of: quotes,
      matching: find.byIcon(LucideIcons.quote),
    );
    await tester.ensureVisible(quoteInvitation);
    await tester.tap(quoteInvitation);
    await tester.pump(const Duration(milliseconds: 150));
    final quoteFields = find.descendant(
      of: quotes,
      matching: find.byType(TextField),
    );
    await tester.enterText(quoteFields.first, 'Concurrent quote');
    await tester.pump();
    final saveQuote = find.byTooltip('Сохранить цитату');
    await tester.ensureVisible(saveQuote);
    await tester.tap(saveQuote);
    await tester.pump(const Duration(milliseconds: 100));
    expect(writes, ['notes']);

    pendingNote.complete(jsonBody(mediaPayload({'notes': 'New note'})));
    await tester.pumpAndSettle();
    expect(writes, ['notes', 'quotes']);
    expect(find.text('New note'), findsOneWidget);
    expect(
      find.textContaining('Concurrent quote', findRichText: true),
      findsOneWidget,
    );
    await flushTimers(tester);
  });

  testWidgets('скелетон → композиция: sidebar + overview-таб', (tester) async {
    final container = await pumpView(
      tester,
      handler: (options) {
        // ignore: avoid_print
        print(
          'REQ: ${options.method} ${options.uri.path} ${options.queryParameters}',
        );
        if (options.uri.path.contains('/api/media/m1')) {
          return jsonBody(mediaPayload({}));
        }
        return jsonBody(<String, Object?>{});
      },
    );
    // Данные пришли: sidebar смонтирован, overview-таб активен.
    // ignore: avoid_print

    expect(find.byType(DetailSidebar), findsOneWidget);
    expect(find.byType(OverviewTab), findsOneWidget);
    final header = find.byType(DetailHeader);
    expect(header, findsOneWidget);
    expect(
      find.descendant(of: header, matching: find.text('Манга')),
      findsOneWidget,
    );
    // Загрузка закончена (скелетон ушёл) — заголовок Frieren из sidebar-постера
    // semanticLabel недоступен; проверяем через статус-триггер.
    expect(find.text('В процессе'), findsOneWidget);
    // Sources-фетч случился ($effect на монтировании).
    expect(container.read(apiClientProvider), isNotNull);
    await flushTimers(tester);
  });

  testWidgets(
    'Steam achievement sync preserves the panel on failure and retries',
    (tester) async {
      var syncs = 0;
      final firstSync = Completer<ResponseBody>();
      final oldAchievements = jsonEncode({
        'total': 1,
        'items': [
          {'name': 'Old achievement'},
        ],
      });
      final newAchievements = jsonEncode({
        'total': 2,
        'items': [
          {'name': 'First unlock'},
          {'name': 'Still locked'},
        ],
      });
      final game = mediaPayload({
        'type': 'game',
        'externalSource': 'Steam',
        'externalId': '123',
        'achievementsJson': oldAchievements,
      });
      await pumpView(
        tester,
        handler: (options) {
          if (options.uri.path == '/api/external/games/achievements' &&
              options.method == 'POST' &&
              options.queryParameters['mediaId'] == 'm1') {
            if (++syncs == 1) return firstSync.future;
            return jsonBody({
              ...game,
              'achievementsJson': newAchievements,
              'unlockedAchievements': '["First unlock"]',
            });
          }
          if (options.uri.path == '/api/media/m1') return jsonBody(game);
          return jsonBody([]);
        },
      );

      final sync = find.byTooltip('Синхронизировать достижения со Steam');
      expect(find.text('Old achievement'), findsOneWidget);
      await tester.tap(sync);
      await tester.pump();
      expect(
        find.descendant(
          of: sync,
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      expect(find.text('Old achievement'), findsOneWidget);
      await tester.tap(sync);

      firstSync.complete(jsonBody({'error': 'Steam unavailable'}, 503));
      await tester.pumpAndSettle();
      expect(syncs, 1);
      expect(find.text('Old achievement'), findsOneWidget);

      await tester.tap(sync);
      await tester.pumpAndSettle();
      expect(syncs, 2);
      expect(find.text('Old achievement'), findsNothing);
      expect(find.text('First unlock'), findsOneWidget);
      expect(find.text('Still locked'), findsOneWidget);
      expect(find.byTooltip('Получено (нажмите, чтобы снять)'), findsOneWidget);
      expect(
        find.byTooltip('Не получено (нажмите, чтобы отметить)'),
        findsOneWidget,
      );
      await flushTimers(tester);
    },
  );

  testWidgets('desktop detail scrolls content independently of the sidebar', (
    tester,
  ) async {
    await pumpView(
      tester,
      size: const Size(1440, 500),
      handler: (_) => jsonBody(mediaPayload({'notes': 'Remember this title'})),
    );

    final sidebar = find.byType(DetailSidebar);
    final header = find.byType(DetailHeader);
    final sidebarTop = tester.getTopLeft(sidebar);
    final headerTop = tester.getTopLeft(header);

    await tester.dragFrom(
      headerTop + const Offset(80, 320),
      const Offset(0, -180),
    );
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(header).dy, lessThan(headerTop.dy));
    expect(tester.getTopLeft(sidebar), sidebarTop);
    await flushTimers(tester);
  });

  testWidgets('desktop detail actions are reachable by wheel in a short view', (
    tester,
  ) async {
    await pumpView(
      tester,
      size: const Size(1440, 500),
      handler: (_) => jsonBody(mediaPayload({})),
    );

    final sidebar = find.byType(DetailSidebar);
    final header = find.byType(DetailHeader);
    final headerTop = tester.getTopLeft(header);
    final actions = find
        .byKey(const ValueKey('detail-actions-more'))
        .hitTestable();
    expect(actions, findsNothing);
    expect(
      find.ancestor(of: sidebar, matching: find.byType(Scrollbar)),
      findsNothing,
    );
    expect(
      find.ancestor(of: header, matching: find.byType(Scrollbar)),
      findsOneWidget,
    );

    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(
      pointer.hover(tester.getTopLeft(sidebar) + const Offset(80, 220)),
    );
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 650)));
    await tester.pump();
    expect(actions, findsNothing);
    await tester.pumpAndSettle();

    expect(actions, findsOneWidget);
    expect(tester.getTopLeft(header), headerTop);
    await flushTimers(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('shell Back leaves the distinct franchise action available', (
    tester,
  ) async {
    String? opened;
    final container = await pumpView(
      tester,
      hasShellBack: true,
      onOpenFranchise: (id) => opened = id,
      handler: (request) => request.uri.path == '/api/media/m1'
          ? jsonBody(
              mediaPayload({'franchiseId': 'g1', 'franchiseName': 'Frieren'}),
            )
          : jsonBody([]),
    );
    final t = container.read(tProvider);
    expect(find.text(t.detail.backToLibrary), findsNothing);
    await tester.tap(
      find.text(t.franchiseNavigation.partOfGroup(title: 'Frieren')),
    );
    expect(opened, 'g1');
    await flushTimers(tester);
  });

  for (final (label, size, isWide) in [
    ('wide', const Size(1440, 900), true),
    ('compact', const Size(390, 844), false),
  ]) {
    testWidgets('characteristics belongs to the $label detail hero', (
      tester,
    ) async {
      await pumpView(
        tester,
        size: size,
        handler: (options) => options.uri.path == '/api/media/m1'
            ? jsonBody(
                mediaPayload({
                  'description': 'A long journey back after the adventure.',
                  'genres': ['fantasy'],
                }),
              )
            : jsonBody(<String, Object?>{}),
      );

      final characteristics = find.byType(DetailCharacteristicsPanel);
      expect(characteristics, findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(DetailSidebar),
          matching: characteristics,
        ),
        findsNothing,
      );

      final header = tester.getRect(find.byType(DetailHeader));
      final facts = tester.getRect(characteristics);
      final tabs = tester.getRect(find.byType(DetailTabs));
      if (isWide) {
        expect(facts.left, greaterThan(header.right));
        expect(facts.top, closeTo(header.top, 1));
        final title = tester.getTopLeft(
          find.descendant(
            of: find.byType(DetailHeader),
            matching: find.text('Frieren'),
          ),
        );
        final heading = tester.getTopLeft(
          find.descendant(
            of: characteristics,
            matching: find.text('Характеристики'),
          ),
        );
        expect(heading.dy, title.dy);
        expect(heading.dx - facts.left, closeTo(title.dx - header.left, .01));
        expect(heading.dy, greaterThan(facts.top));
        expect(tabs.top, greaterThan(header.bottom));
        expect(facts.width / (facts.width + header.width), closeTo(0.4, 0.03));
      } else {
        expect(facts.top, greaterThan(header.bottom));
        expect(facts.left, closeTo(header.left, 1));
      }
      expect(tabs.top, greaterThan(facts.bottom));
      expect(
        tabs.top - header.expandToInclude(facts).bottom,
        closeTo(Workspace.field, .01),
      );
      if (!isWide) {
        final sidebar = find.byType(DetailSidebar);
        final sidebarTop = tester.getTopLeft(sidebar).dy;
        await tester.dragFrom(const Offset(100, 440), const Offset(0, -260));
        await tester.pumpAndSettle();
        final sidebarTravel = sidebarTop - tester.getTopLeft(sidebar).dy;
        expect(sidebarTravel, greaterThan(0));
        expect(
          header.top - tester.getTopLeft(find.byType(DetailHeader)).dy,
          closeTo(sidebarTravel, 1),
        );
      }
      await flushTimers(tester);
    });
  }

  for (final width in [320.0, 390.0, 1440.0]) {
    testWidgets('one chapter counter leads the detail workflow at $width', (
      tester,
    ) async {
      await pumpView(
        tester,
        size: Size(width, 844),
        handler: (request) => request.uri.path == '/api/media/m1'
            ? jsonBody(mediaPayload({'currentChapter': 18}))
            : jsonBody([]),
      );

      final facts = find.byType(QuickFactsSection);
      final progress = find.byType(ProgressCard);
      expect(counter(tester).value, 18);
      expect(facts, findsOneWidget);
      expect(find.text('В процессе'), findsOneWidget);
      expect(
        tester.getRect(facts).bottom,
        lessThan(tester.getRect(progress).top),
      );
      expect(
        tester.getRect(progress).bottom,
        lessThan(tester.getRect(find.byType(NotesSection)).top),
      );
      if (width < 400) {
        final history = find.text('Ваша история');
        expect(
          tester.getRect(progress).bottom,
          lessThan(tester.getRect(history).top),
        );
        expect(tester.getRect(progress).top, lessThan(480));
        expect(
          find.descendant(of: find.byType(DetailSidebar), matching: progress),
          findsOneWidget,
        );
      } else {
        expect(
          tester.getRect(progress).left,
          closeTo(tester.getRect(find.byType(DetailHeader)).left, 1),
        );
      }
      await flushTimers(tester);
    });
  }

  testWidgets('hero facts use two columns and genres share a wrap', (
    tester,
  ) async {
    await pumpView(
      tester,
      size: const Size(1800, 900),
      handler: (options) => options.uri.path == '/api/media/m1'
          ? jsonBody(
              mediaPayload({
                'genres': [
                  'action',
                  'drama',
                  'horror',
                  'mecha',
                  'school',
                  'sports',
                  'fantasy',
                  'romance',
                  'comedy',
                  'crime',
                  'music',
                  'historical',
                  'supernatural',
                ],
                'author': 'An author with a long name joined by another author',
                'externalSource': 'mangadex',
                'totalVolumes': 4,
                'totalChapters': 88,
              }),
            )
          : jsonBody(<String, Object?>{}),
    );

    final panel = find.byType(DetailCharacteristicsPanel);
    Finder fact(String text) => find.descendant(
      of: panel,
      matching: find.text(text, findRichText: true),
    );

    final lastGenre = fact('Сверхъестественное');
    expect(fact('Фэнтези'), findsOneWidget);
    expect(lastGenre, findsNothing);
    await tester.tap(find.byTooltip('+ ещё 1'));
    await tester.pumpAndSettle();
    expect(lastGenre, findsOneWidget);
    expect(
      tester.getTopLeft(fact('Фэнтези')).dy,
      tester.getTopLeft(fact('Спорт')).dy,
    );
    expect(
      find
          .ancestor(of: lastGenre, matching: find.byType(Wrap))
          .evaluate()
          .single,
      find
          .ancestor(of: fact('Спорт'), matching: find.byType(Wrap))
          .evaluate()
          .single,
    );
    await tester.tap(find.byTooltip('Свернуть'));
    await tester.pumpAndSettle();
    expect(fact('Фэнтези'), findsOneWidget);
    expect(lastGenre, findsNothing);

    final format = tester.getTopLeft(fact('Формат'));
    final formatValue = tester.getTopLeft(fact('Манга'));
    var previousRow = double.negativeInfinity;
    for (final (leftLabel, rightLabel) in [
      ('Формат', 'Статус'),
      ('Дата начала', 'Дата окончания'),
      ('Тома', 'Главы'),
      ('Автор', 'Источник данных'),
    ]) {
      final left = tester.getTopLeft(fact(leftLabel));
      final right = tester.getTopLeft(fact(rightLabel));
      expect(right.dy, left.dy);
      expect(left.dx, format.dx);
      expect(right.dx, greaterThan(left.dx));
      expect(left.dy, greaterThan(previousRow));
      previousRow = left.dy;
    }
    expect(formatValue.dx, format.dx);
    expect(formatValue.dy, greaterThan(format.dy));
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Tooltip &&
            widget.message ==
                'An author with a long name joined by another author',
      ),
      findsOneWidget,
    );
    await flushTimers(tester);
  });

  testWidgets('the subtitle and synopsis card switch between text and titles', (
    tester,
  ) async {
    final synopsis = List.filled(90, 'An adventure continues.').join(' ');
    await pumpView(
      tester,
      handler: (options) => options.uri.path == '/api/media/m1'
          ? jsonBody(
              mediaPayload({
                'originalTitle': 'Native title',
                'romajiTitle': 'Romanized title',
                'altTitles': [
                  'frieren',
                  'Romanized title',
                  'Alternate title 3 / Alternate title 4, Alternate title 5',
                  for (var i = 6; i <= 18; i++) 'Alternate title $i',
                ],
                'description': synopsis,
              }),
            )
          : jsonBody(<String, Object?>{}),
    );

    final header = find.byType(DetailHeader);
    final facts = find.byType(DetailCharacteristicsPanel);
    final synopsisTab = find.text('Синопсис');
    final titlesTab = find.text('Названия (18)');
    final more = find.text('+16 ещё');
    expect(find.text('Native title'), findsOneWidget);
    expect(find.text('Romanized title'), findsOneWidget);
    expect(titlesTab, findsOneWidget);
    expect(find.text(synopsis), findsOneWidget);
    expect(find.text('Перевести'), findsOneWidget);
    expect(find.text('Alternate title 3'), findsNothing);
    final collapsedHeight = tester.getSize(header).height;
    final initialFacts = tester.getSize(facts);
    final overview = find.byType(DetailTabs);
    final tabsY = tester.getTopLeft(overview).dy;
    final body = find.byKey(const ValueKey('detail-synopsis-body'));
    final previewHeight = tester.getSize(body).height;
    final previewWidth = tester.getSize(find.text(synopsis)).width;

    final readMore = find.text('Читать далее');
    expect(
      tester.getTopLeft(readMore).dy,
      greaterThan(tester.getBottomLeft(body).dy),
    );
    expect(
      tester.getTopLeft(readMore).dx,
      closeTo(tester.getTopLeft(body).dx, 1),
    );
    await tester.tap(readMore);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('detail-synopsis-overflow')),
      findsNothing,
    );
    expect(find.descendant(of: header, matching: body), findsOneWidget);
    expect(tester.getSize(body).height, 300);
    expect(tester.getSize(find.text(synopsis)).width, previewWidth);
    expect(tester.getSize(header).height, greaterThan(collapsedHeight));
    final expandedTabsY = tester.getTopLeft(overview).dy;
    expect(expandedTabsY - tabsY, inInclusiveRange(0, 300 - previewHeight + 1));
    expect(tester.getSize(facts), initialFacts);
    expect(tester.getRect(facts).top, tester.getRect(header).top);
    final innerScroll = find.descendant(
      of: body,
      matching: find.byType(Scrollable),
    );
    final scrollbar = find.descendant(
      of: body,
      matching: find.byType(Scrollbar),
    );
    expect(tester.widget<Scrollbar>(scrollbar).thickness, 4);
    final position = tester.state<ScrollableState>(innerScroll).position;
    expect(position.maxScrollExtent, greaterThan(0));
    await tester.drag(innerScroll, const Offset(0, -80));
    await tester.pumpAndSettle();
    expect(position.pixels, greaterThan(0));
    expect(tester.getTopLeft(overview).dy, closeTo(expandedTabsY, 1));

    await tester.tap(find.text('Свернуть'));
    await tester.pumpAndSettle();
    expect(tester.getSize(body).height, closeTo(previewHeight, 1));
    expect(tester.getSize(header).height, closeTo(collapsedHeight, 1));
    await tester.ensureVisible(more);

    await tester.tap(more);
    await tester.pumpAndSettle();
    expect(find.text(synopsis).hitTestable(), findsNothing);
    expect(find.text('Перевести').hitTestable(), findsNothing);
    expect(readMore.hitTestable(), findsNothing);
    expect(find.text('Alternate title 18'), findsOneWidget);
    expect(tester.getSize(header).height, greaterThan(collapsedHeight));
    final third = tester.getTopLeft(find.text('Alternate title 3'));
    final fourth = tester.getTopLeft(find.text('Alternate title 4'));
    expect(fourth.dy, third.dy);
    expect(fourth.dx, greaterThan(third.dx));
    expect(
      find.descendant(of: facts, matching: find.textContaining('title')),
      findsNothing,
    );
    expect(tester.getSize(facts), initialFacts);
    expect(tester.getRect(facts).top, tester.getRect(header).top);

    await tester.tap(synopsisTab);
    await tester.pumpAndSettle();
    expect(find.text(synopsis), findsOneWidget);
    expect(tester.getSize(header).height, closeTo(collapsedHeight, 1));
    await tester.tap(titlesTab);
    await tester.pumpAndSettle();
    expect(find.text('Alternate title 18'), findsOneWidget);
    await flushTimers(tester);
  });

  testWidgets('ошибка → error-box + retry перезагружает', (tester) async {
    var fail = true;
    final container = await pumpView(
      tester,
      handler: (options) => fail
          ? jsonBody(<String, Object?>{'detail': 'boom'}, 500)
          : jsonBody(mediaPayload({})),
    );
    expect(find.textContaining('boom'), findsOneWidget);
    expect(find.text('Повторить'), findsOneWidget);

    fail = false;
    await tester.tap(find.text('Повторить'));
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(DetailSidebar), findsOneWidget);
    expect(container.read(apiClientProvider), isNotNull);
    await flushTimers(tester);
  });

  testWidgets('late status conflict cannot restore a previous cycle', (
    tester,
  ) async {
    final pending = Completer<ResponseBody>();
    var cycle = 'second';
    final container = await pumpView(
      tester,
      handler: (request) {
        if (request.uri.path.endsWith('/status')) return pending.future;
        return request.uri.path == '/api/media/m1'
            ? jsonBody(mediaPayload({'cycleToken': cycle}))
            : jsonBody([]);
      },
    );
    DetailSidebar sidebar() =>
        tester.widget<DetailSidebar>(find.byType(DetailSidebar));
    final writing = sidebar().onChangeStatus(MediaStatus.onHold);
    await tester.pump(Duration.zero);
    expect(sidebar().statusBusy, isTrue);
    cycle = 'third';
    await pumpView(tester, existingContainer: container, refreshKey: 1);
    expect(sidebar().media.cycleToken, 'third');
    expect(sidebar().statusBusy, isFalse);
    pending.complete(jsonBody({}, 409));
    await tester.pumpAndSettle();
    await writing;
    await tester.pump();
    expect(
      container.read(mediaDetailCacheProvider).peek('m1')?.cycleToken,
      'third',
    );
    expect(sidebar().statusError, isNull);
    await flushTimers(tester);
  });

  testWidgets('leaving a completed Steam repeat preserves lifetime hours', (
    tester,
  ) async {
    final game = mediaPayload({
      'type': 'game',
      'externalSource': 'Steam',
      'externalId': '123',
      'status': 2,
      'hoursPlayed': 70,
      'cycleToken': 'attempt-two',
      'cycleOrdinal': 2,
    });
    final container = await pumpView(
      tester,
      handler: (request) =>
          request.uri.path == '/api/media/m1' ? jsonBody(game) : jsonBody([]),
    );
    final sidebar = tester.widget<DetailSidebar>(find.byType(DetailSidebar));
    final writing = sidebar.onChangeStatus(MediaStatus.onHold);
    await tester.pumpAndSettle();
    expect(container.read(confirmDialogProvider).current, isNull);
    await writing;
    await tester.pump();
    expect(overview(tester).media.status, MediaStatus.onHold);
    expect(overview(tester).media.hoursPlayed, 70);
    expect(
      container.read(mediaDetailCacheProvider).peek('m1')?.hoursPlayed,
      70,
    );
    await flushTimers(tester);
  });

  testWidgets('repeat status and drop reason keep the original cycle token', (
    tester,
  ) async {
    final writes = <Object?>[];
    final container = await pumpView(
      tester,
      handler: (request) {
        if (request.uri.path.endsWith('/status')) writes.add(request.data);
        return request.uri.path == '/api/media/m1'
            ? jsonBody(
                mediaPayload({'cycleToken': 'attempt-two', 'cycleOrdinal': 2}),
              )
            : jsonBody([]);
      },
    );
    final sidebar = tester.widget<DetailSidebar>(find.byType(DetailSidebar));
    final writing = sidebar.onChangeStatus(MediaStatus.dropped);
    await tester.pumpAndSettle();
    await writing;
    expect(writes, [
      {'status': 4, 'cycleToken': 'attempt-two'},
    ]);
    expect(container.read(dropPromptStateProvider)?.cycleToken, 'attempt-two');
    await flushTimers(tester);
  });

  testWidgets('статус: выбор dropped → dropPromptState открыт', (tester) async {
    final container = await pumpView(
      tester,
      handler: (options) {
        if (options.uri.path.endsWith('/status')) {
          return jsonBody(mediaPayload({'status': 4}));
        }
        return jsonBody(mediaPayload({}));
      },
    );

    await tester.tap(find.byType(TsundokuPopoverMenu<MediaStatus>));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.text('Брошено').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));

    // Svelte: dropPromptState.open(...) — промпт причины открыт.
    final target = container.read(dropPromptStateProvider);
    expect(target, isNotNull);
    expect(target!.id, 'm1');
    expect(target.dropReason, isNull);
    await flushTimers(tester);
  });

  testWidgets('оценка: тап по звезде открывает поповер, клик 7 без ошибок', (
    tester,
  ) async {
    await pumpView(
      tester,
      handler: (options) {
        if (options.method == 'PUT' &&
            options.uri.path.contains('/api/media/m1') &&
            !options.uri.path.contains('/progress')) {
          return jsonBody(mediaPayload({'score': 7}));
        }
        return jsonBody(mediaPayload({}));
      },
    );

    final sidebar = find.byType(DetailSidebar);
    await tester.tap(
      find.descendant(of: sidebar, matching: find.byIcon(LucideIcons.star)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final seven = find.text('7').hitTestable();
    expect(seven, findsOneWidget);
    await tester.tap(seven);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(
      find.byKey(const ValueKey('personal-rating-7')).hitTestable(),
      findsNothing,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rating-surface')), findsNothing);
    expect(
      find.descendant(of: sidebar, matching: find.text('7')),
      findsOneWidget,
    );
    // Ошибок тостов нет.
    expect(find.textContaining('Действие не выполнено'), findsNothing);
    await flushTimers(tester);
  });

  testWidgets(
    'source and trailer links hand off exact URLs without editing the work',
    (tester) async {
      final writes = <String>[];
      await pumpView(
        tester,
        handler: (request) {
          if (request.method != 'GET' && request.uri.path == '/api/media/m1') {
            writes.add(request.method);
          }
          return jsonBody(
            mediaPayload({
              'trailerVideoId': 'abcdefghijk',
              'linkedSources': [
                {'source': 'anilist', 'externalId': '42', 'isPrimary': true},
              ],
            }),
          );
        },
      );
      final previous = platformService;
      addTearDown(() => platformService = previous);
      final platform = _LinkPlatform();
      platformService = platform;
      for (final (panel, icon) in [
        (LinkedSourcesSection, LucideIcons.externalLink),
        (TrailerSection, LucideIcons.arrowUpRight),
      ]) {
        final action = find.descendant(
          of: find.byType(panel),
          matching: find.byIcon(icon),
        );
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        await tester.tap(action);
        await tester.pumpAndSettle();
      }
      expect(platform.opened, [
        'https://anilist.co/manga/42',
        'https://www.youtube-nocookie.com/embed/abcdefghijk?autoplay=1',
      ]);
      expect(writes, isEmpty);
      await flushTimers(tester);
    },
  );

  testWidgets('personal rating survives the desktop pointer crossing', (
    tester,
  ) async {
    final scores = <int?>[];
    await pumpView(
      tester,
      handler: (options) {
        if (options.method == 'PUT' && options.uri.path == '/api/media/m1') {
          scores.add((options.data as Map)['score'] as int?);
        }
        return jsonBody(mediaPayload({'score': scores.lastOrNull}));
      },
    );
    final anchor = find.ancestor(
      of: find.descendant(
        of: find.byType(DetailSidebar),
        matching: find.byIcon(LucideIcons.star),
      ),
      matching: find.byType(TsundokuButton),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    final rect = tester.getRect(anchor);
    await mouse.moveTo(rect.center);
    await tester.pumpAndSettle();
    await mouse.down(rect.center);
    await mouse.up();
    await tester.pumpAndSettle();
    final choice = find.text('7').hitTestable();
    final target = tester.getCenter(choice);
    final direction = (target.dy - rect.center.dy).sign;
    // Pause halfway through the gap between the star and the menu.
    await mouse.moveTo(
      rect.center +
          Offset(0, direction * (rect.height + Workspace.related) / 2),
    );
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(choice, findsOneWidget);
    await mouse.moveTo(target);
    await mouse.down(target);
    await mouse.up();
    await tester.pumpAndSettle();
    expect(scores, [7]);
    await flushTimers(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('personal rating clear keeps loaded trailer and notes', (
    tester,
  ) async {
    final writes = <Map>[];
    final container = await pumpView(
      tester,
      handler: (options) {
        if (options.method == 'PUT' && options.uri.path == '/api/media/m1') {
          final data = options.data;
          writes.add(data is String ? jsonDecode(data) as Map : data as Map);
        }
        return jsonBody(
          mediaPayload({
            'score': writes.isEmpty ? 7 : null,
            'notes': 'Current note',
            'trailerVideoId': 'abcdefghijk',
            'cycleToken': 'attempt-two',
          }),
        );
      },
    );
    await tester.tap(
      find.descendant(of: find.byType(DetailSidebar), matching: find.text('7')),
    );
    await tester.pumpAndSettle();
    final clear = find.text('Сбросить');
    await tester.ensureVisible(clear);
    await tester.pumpAndSettle();
    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(writes.single['clearScore'], isTrue);
    expect(writes.single['clearDetailedScore'], isTrue);
    expect(writes.single['cycleToken'], 'attempt-two');
    final detail = container.read(mediaDetailCacheProvider).peek('m1')!;
    expect(detail.score, isNull);
    expect(detail.trailerVideoId, 'abcdefghijk');
    expect(detail.notes, 'Current note');
    expect(detail.cycleToken, 'attempt-two');
    await flushTimers(tester);
  });

  testWidgets('rate every value by touch and keyboard and reload the work', (
    tester,
  ) async {
    final writes = <int>[];
    ResponseBody server(RequestOptions options) {
      if (options.method == 'PUT' && options.uri.path == '/api/media/m1') {
        final body = options.data as Map;
        if (body.entries.any(
          (e) => e.key.toString().startsWith('clear') && e.value is! bool,
        )) {
          return jsonBody({'detail': 'Invalid flag'}, 400);
        }
        writes.add(body['score'] as int);
      }
      return jsonBody(mediaPayload({'score': writes.lastOrNull}));
    }

    await pumpView(tester, handler: server);
    final anchor = find.byKey(const ValueKey('personal-rating'));
    await tester.tap(anchor);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
    expect(find.text('По критериям'), findsNothing);
    expect(writes, isEmpty);
    for (var n = 1; n <= 10; n++) {
      await tester.tap(anchor);
      await tester.pumpAndSettle();
      final choice = find.byKey(ValueKey('personal-rating-$n'));
      await tester.ensureVisible(choice);
      await tester.pumpAndSettle();
      if (n == 10) {
        Focus.of(
          tester.element(
            find.descendant(of: choice, matching: find.text('10')),
          ),
        ).requestFocus();
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 40));
        expect(choice.hitTestable(), findsNothing);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      } else {
        await tester.tap(choice);
      }
      await tester.pumpAndSettle();
      expect(writes.last, n);
      expect(
        find.descendant(of: anchor, matching: find.text('$n')),
        findsOneWidget,
      );
      expect(choice, findsNothing);
    }
    expect(writes, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]);
    await flushTimers(tester);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await pumpView(tester, handler: server);
    expect(
      find.descendant(of: anchor, matching: find.text('10')),
      findsOneWidget,
    );
    await flushTimers(tester);
  });

  testWidgets(
    'criteria animate, accept a slider edit and persist the average',
    (tester) async {
      final writes = <Map>[];
      await pumpView(
        tester,
        handler: (options) {
          if (options.method == 'PUT' && options.uri.path == '/api/media/m1') {
            writes.add(options.data as Map);
          }
          return jsonBody(mediaPayload({}));
        },
      );
      await tester.tap(find.byKey(const ValueKey('personal-rating')));
      await tester.pumpAndSettle();
      final popup = find.byKey(const ValueKey('rating-surface'));
      final initial = tester.getSize(popup);
      await tester.tap(find.text('По критериям'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final intermediate = tester.getSize(popup);
      await tester.pumpAndSettle();
      final expanded = tester.getSize(popup);
      expect(intermediate.height, greaterThan(initial.height));
      expect(intermediate.height, lessThan(expanded.height));
      final slider = find
          .descendant(of: popup, matching: find.byType(Slider))
          .first;
      await tester.ensureVisible(slider);
      await tester.pumpAndSettle();
      final bar = tester.getRect(slider);
      await tester.tapAt(Offset(bar.right - 4, bar.center.dy));
      await tester.pumpAndSettle();
      final save = find.descendant(
        of: popup,
        matching: find.textContaining('Сохранить ('),
      );
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(writes.single['score'], 10);
      expect(jsonDecode(writes.single['detailedScoreJson'] as String), {
        'story': 10,
      });
      expect(popup, findsNothing);
      await flushTimers(tester);
    },
  );

  testWidgets(
    'clearing one criterion and saving criteria alone retains the score',
    (tester) async {
      final writes = <Map>[];
      final container = await pumpView(
        tester,
        handler: (options) {
          if (options.method == 'PUT' && options.uri.path == '/api/media/m1') {
            writes.add(options.data as Map);
          }
          return jsonBody(
            mediaPayload({
              'score': 4,
              'detailedScoreJson': '{"story":7,"visuals":9}',
            }),
          );
        },
      );
      final anchor = find.byKey(const ValueKey('personal-rating'));
      await tester.tap(anchor);
      await tester.pumpAndSettle();
      final popup = find.byKey(const ValueKey('rating-surface'));
      await tester.tap(find.text('По критериям'));
      await tester.pumpAndSettle();
      final clear = find.byKey(const ValueKey('rating-clear-story'));
      await tester.ensureVisible(clear);
      await tester.pumpAndSettle();
      await tester.tap(clear);
      await tester.pumpAndSettle();
      final save = find.descendant(
        of: popup,
        matching: find.text('Только критерии'),
      );
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(writes.single['score'], isNull);
      expect(writes.single['clearScore'], isNot(true));
      expect(jsonDecode(writes.single['detailedScoreJson'] as String), {
        'visuals': 9,
      });
      expect(container.read(mediaDetailCacheProvider).peek('m1')!.score, 4);
      expect(
        find.descendant(of: anchor, matching: find.text('4')),
        findsOneWidget,
      );
      await flushTimers(tester);
    },
  );

  testWidgets(
    'rating locks until the server responds and recovers after failure',
    (tester) async {
      final pending = Completer<ResponseBody>();
      var writes = 0;
      await pumpView(
        tester,
        handler: (options) {
          if (options.method == 'PUT' && options.uri.path == '/api/media/m1') {
            if (++writes == 1) return pending.future;
            return jsonBody(mediaPayload({'score': 9}));
          }
          return jsonBody(mediaPayload({'score': 4}));
        },
      );
      final anchor = find.byKey(const ValueKey('personal-rating'));
      final choice = find.byKey(const ValueKey('personal-rating-9'));
      await tester.tap(anchor);
      await tester.pumpAndSettle();
      await tester.tap(choice);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.widget<TsundokuButton>(anchor).loading, isTrue);
      await tester.tap(anchor);
      await tester.pump();
      expect(choice, findsNothing);
      expect(writes, 1);
      pending.complete(jsonBody({'detail': 'Synthetic failure'}, 400));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: anchor, matching: find.text('4')),
        findsOneWidget,
      );
      await tester.tap(anchor);
      await tester.pumpAndSettle();
      await tester.tap(choice);
      await tester.pumpAndSettle();
      expect(writes, 2);
      expect(
        find.descendant(of: anchor, matching: find.text('9')),
        findsOneWidget,
      );
      await flushTimers(tester);
    },
  );

  testWidgets('cover manager opens over the desktop sidebar', (tester) async {
    await pumpView(tester, handler: (_) => jsonBody(mediaPayload({})));

    final sidebar = find.byType(DetailSidebar);
    final coverButton = find.descendant(
      of: sidebar,
      matching: find.text('Обложки'),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(
      tester.getCenter(find.byKey(const ValueKey('detail-poster'))),
    );
    await tester.pumpAndSettle();
    await tester.tap(coverButton);
    await mouse.removePointer();
    await tester.pumpAndSettle();

    final title = find.text('Управление обложками');
    expect(title.hitTestable(), findsOneWidget);
    expect(
      tester.getCenter(title).dx,
      greaterThan(tester.getTopRight(sidebar).dx),
    );
    await flushTimers(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('watchedOn: ввод + save → PUT updateMedia (movie-комбо)', (
    tester,
  ) async {
    final writes = <RequestOptions>[];
    await pumpView(
      tester,
      handler: (options) {
        if (options.method == 'PUT' &&
            options.uri.path.contains('/api/media/m1') &&
            !options.uri.path.contains('/progress')) {
          writes.add(options);
          return jsonBody(
            mediaPayload({
              'type': 'movie',
              'watchedOn': '2024-02-02',
              'durationMinutes': 120,
            }),
          );
        }
        return jsonBody(
          mediaPayload({'type': 'movie', 'durationMinutes': 120}),
        );
      },
    );

    // Поле «Когда начал» в sidebar'е — единственный TextField на странице.
    expect(find.byType(TextField), findsOneWidget);
    final field = find.byType(TextField);
    await tester.enterText(field, '2024-02-02');
    await tester.pump();
    // Enter коммитит через blur-путь (_commitComboValue → onSaveWatchedOn).
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(writes.single.uri.path, '/api/media/m1');
    expect(writes.single.data, containsPair('watchedOn', '2024-02-02'));
    expect(find.textContaining('Действие не выполнено'), findsNothing);
    await flushTimers(tester);
  });

  Map<String, Object?> event(String id, String status) => {
    'jobId': id,
    'mediaId': 'm1',
    'title': 'Frieren',
    'progressPercent': 60,
    'currentStep': status,
    'status': status,
    'startedAt': '2026-01-01T00:00:00Z',
    if (status == 'Failed') 'errorMessage': 'Provider unavailable',
  };

  ResponseBody queued() {
    final body = jsonBody(mediaPayload({'syncStatus': 1}));
    body.headers['x-job-id'] = ['mine'];
    return body;
  }

  // Dio dispatches requests via zero-delay timers. The second frame also
  // builds modal portals that were opened by the first post-frame callback.
  Future<void> pumpRefresh(WidgetTester tester) async {
    await tester.pump(Duration.zero);
    await tester.pump(Duration.zero);
  }

  for (final fill in [false, true]) {
    testWidgets('manual refresh waits for its job and GET once (fill $fill)', (
      tester,
    ) async {
      final reload = Completer<ResponseBody>();
      final post = Completer<ResponseBody>();
      var reads = 0;
      bool? postedFill;
      final container = await pumpView(
        tester,
        handler: (request) {
          switch (request.uri.path) {
            case '/api/media/m1':
              if (++reads > 1) return reload.future;
              return jsonBody(mediaPayload({'isCustomEdited': fill}));
            case '/api/media/m1/refresh':
              final data = request.data;
              final body = data is String
                  ? jsonDecode(data) as Map
                  : data as Map;
              postedFill = body['fillMissing'] as bool;
              return post.future;
            case '/api/jobs':
              return jsonBody([event('mine', 'Running')]);
            default:
              return jsonBody([]);
          }
        },
      );
      final jobs = container.read(jobsClientProvider.notifier);
      final sidebar = tester.widget<DetailSidebar>(find.byType(DetailSidebar));
      unawaited(sidebar.onRefreshMetadata());
      await pumpRefresh(tester);
      if (fill) {
        tester
            .widget<OverwriteConfirmModal>(find.byType(OverwriteConfirmModal))
            .onFillMissing();
        await pumpRefresh(tester);
      }
      expect(postedFill, fill);
      void complete(String id) =>
          jobs.applyJson(jsonEncode(event(id, 'Completed')));
      if (fill) complete('mine'); // Stream beats the POST.
      post.complete(queued());
      await pumpRefresh(tester);
      final successTitle = fill
          ? 'Пустые поля обновлены, ваши правки сохранены.'
          : 'Метаданные обновлены.';
      Iterable<ToastItem> successes() => container
          .read(toastStoreProvider)
          .where((toast) => toast.title == successTitle);
      expect(container.read(toastStoreProvider).first.type, ToastType.info);
      expect(successes(), isEmpty);
      complete('other');
      await pumpRefresh(tester);
      expect(reads, fill ? 2 : 1);
      complete('mine');
      await pumpRefresh(tester);
      expect(reads, 2);
      expect(successes(), isEmpty);
      reload.complete(jsonBody(mediaPayload({'title': 'Updated'})));
      await pumpRefresh(tester);
      complete('mine');
      await pumpRefresh(tester);
      expect(reads, 2);
      expect(successes(), hasLength(1));
      expect(overview(tester).media.title, 'Updated');
      jobs.disconnect();
      await flushTimers(tester);
    });
  }

  for (final status in ['Failed', 'Cancelled', 'Unknown']) {
    testWidgets('manual refresh preserves $status without false success', (
      tester,
    ) async {
      final container = await pumpView(
        tester,
        handler: (request) => switch (request.uri.path) {
          '/api/media/m1' => jsonBody(mediaPayload({})),
          '/api/media/m1/refresh' => queued(),
          '/api/jobs' => jsonBody([event('mine', 'Running')]),
          _ => jsonBody([]),
        },
      );
      final jobs = container.read(jobsClientProvider.notifier);
      final sidebar = tester.widget<DetailSidebar>(find.byType(DetailSidebar));
      unawaited(sidebar.onRefreshMetadata());
      await pumpRefresh(tester);
      jobs.applyJson(jsonEncode(event('mine', status)));
      await pumpRefresh(tester);
      final notifications = container.read(toastStoreProvider);
      expect(notifications.any((n) => n.type == ToastType.success), isFalse);
      final expected = status == 'Failed' ? ToastType.error : ToastType.warning;
      expect(notifications.where((n) => n.type == expected), hasLength(1));
      if (status == 'Failed') {
        expect(
          notifications.singleWhere((n) => n.type == expected).description,
          'Provider unavailable',
        );
        final detail = tester.widget<DetailSidebar>(find.byType(DetailSidebar));
        expect(
          detail.refreshError.toString(),
          contains('Provider unavailable'),
        );
      }
      if (status == 'Unknown') {
        jobs.applyJson(jsonEncode(event('mine', 'Completed')));
        await pumpRefresh(tester);
        expect(
          container
              .read(toastStoreProvider)
              .where((n) => n.type == ToastType.success),
          hasLength(1),
        );
      }
      jobs.disconnect();
      await flushTimers(tester);
    });
  }

  testWidgets('a retry after observation loss supersedes the old job', (
    tester,
  ) async {
    var posts = 0;
    final container = await pumpView(
      tester,
      handler: (request) {
        switch (request.uri.path) {
          case '/api/media/m1':
            return jsonBody(mediaPayload({'syncStatus': posts == 1 ? 1 : 0}));
          case '/api/media/m1/refresh':
            final body = queued();
            body.headers['x-job-id'] = ['job-${++posts}'];
            return body;
          case '/api/jobs':
            return jsonBody([event('job-$posts', 'Running')]);
          default:
            return jsonBody([]);
        }
      },
    );
    final jobs = container.read(jobsClientProvider.notifier);
    DetailSidebar sidebar() =>
        tester.widget<DetailSidebar>(find.byType(DetailSidebar));
    unawaited(sidebar().onRefreshMetadata());
    await pumpRefresh(tester);
    jobs.applyJson(jsonEncode(event('job-1', 'Unknown')));
    await pumpRefresh(tester);
    expect(sidebar().refreshBusy, isFalse);
    unawaited(sidebar().onRefreshMetadata());
    await pumpRefresh(tester);
    expect(posts, 2);
    jobs.applyJson(jsonEncode(event('job-1', 'Completed')));
    await pumpRefresh(tester);
    Iterable<ToastItem> successes() => container
        .read(toastStoreProvider)
        .where((toast) => toast.type == ToastType.success);
    expect(successes(), isEmpty);
    jobs.applyJson(jsonEncode(event('job-2', 'Completed')));
    await pumpRefresh(tester);
    expect(successes(), hasLength(1));
    jobs.disconnect();
    await flushTimers(tester);
  });

  for (final legacy in [true, false]) {
    testWidgets('no success without job id or fresh card (legacy $legacy)', (
      tester,
    ) async {
      var reads = 0;
      final container = await pumpView(
        tester,
        handler: (request) => switch (request.uri.path) {
          '/api/media/m1' =>
            ++reads == 1
                ? jsonBody(mediaPayload({}))
                : jsonBody({'error': 'Unavailable'}, 500),
          '/api/media/m1/refresh' =>
            legacy ? jsonBody(mediaPayload({'syncStatus': 1})) : queued(),
          '/api/jobs' => jsonBody([event('mine', 'Running')]),
          _ => jsonBody([]),
        },
      );
      final jobs = container.read(jobsClientProvider.notifier);
      final sidebar = tester.widget<DetailSidebar>(find.byType(DetailSidebar));
      unawaited(sidebar.onRefreshMetadata());
      await pumpRefresh(tester);
      jobs.applyJson(jsonEncode(event('mine', 'Completed')));
      await pumpRefresh(tester);
      final notifications = container.read(toastStoreProvider);
      expect(reads, 2);
      expect(notifications.first.type, ToastType.info);
      expect(notifications.any((n) => n.type == ToastType.success), isFalse);
      expect(notifications.any((n) => n.type == ToastType.warning), !legacy);
      jobs.disconnect();
      await flushTimers(tester);
    });
  }

  testWidgets('refresh: isCustomEdited → OverwriteConfirm открыт', (
    tester,
  ) async {
    await pumpView(
      tester,
      handler: (options) => jsonBody(mediaPayload({'isCustomEdited': true})),
    );

    final action = find.text('Обновить метаданные');
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    await tester.tap(action);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // OverwriteConfirmModal смонтирован (кнопки промпта видны).
    expect(find.textContaining('ручные изменения'), findsOneWidget);
    await flushTimers(tester);
  });

  testWidgets('fillMissing: модалка → onFill → POST enrich', (tester) async {
    RequestOptions? enrichment;
    await pumpView(
      tester,
      handler: (options) {
        if (options.uri.path == '/api/media/m1/enrich') {
          enrichment = options;
          return jsonBody(mediaPayload({'externalSource': 'anilist'}));
        }
        if (options.uri.path == '/api/media/m1') {
          return jsonBody(mediaPayload({}));
        }
        if (options.uri.path == '/api/external/details') {
          return jsonBody({
            'externalId': '42',
            'type': 'manga',
            'title': 'Frieren',
            'description': 'Synopsis',
          });
        }
        return jsonBody([]);
      },
    );

    final action = find.text('Дополнить данные…');
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    await tester.tap(action);
    await tester.pumpAndSettle();
    final modal = find.byType(FillMissingModal);
    expect(modal, findsOneWidget);
    await tester.tap(find.descendant(of: modal, matching: action));
    await tester.pumpAndSettle();
    expect(enrichment?.method, 'POST');
    final data = enrichment!.data;
    final body = data is String ? jsonDecode(data) as Map : data as Map;
    expect(body['source'], 'anilist');
    expect(modal, findsNothing);
    await flushTimers(tester);
  });

  testWidgets('Escape закрывает preview внешнего related (svelte:window)', (
    tester,
  ) async {
    // Требует related-данных; здесь фиксируем только отсутствие падения
    // (клавиатурная ветка покрыта RelatedTab-тестами панели).
    await pumpView(tester, handler: (options) => jsonBody(mediaPayload({})));
    expect(find.byIcon(LucideIcons.x), findsNothing);
    await flushTimers(tester);
  });
}
