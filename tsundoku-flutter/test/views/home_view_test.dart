import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/jobs_client.dart';
import 'package:tsundoku_flutter/shared/api/server_session.dart';
import 'package:tsundoku_flutter/shared/search/omni_library.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/theme/visual_preferences.dart';
import 'package:tsundoku_flutter/shared/ui/text_field.dart';
import 'package:tsundoku_flutter/shared/ui/total_badge.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';
import 'package:tsundoku_flutter/shared/utils/ui_settings.dart';
import 'package:tsundoku_flutter/views/category_model.dart';
import 'package:tsundoku_flutter/views/home_view.dart';
import 'package:tsundoku_flutter/widgets/media-card/media_card.dart';
import 'package:tsundoku_flutter/widgets/media-grid/media_grid.dart';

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

class _BatchApi extends TsundokuApi {
  _BatchApi(super.dio);

  final writes = <(String, String)>[];
  Completer<void>? hold;
  String? failOnce;

  @override
  Future<void> addMediaToList(String listId, String mediaId) async {
    writes.add((listId, mediaId));
    if (hold case final gate?) await gate.future;
    if (mediaId == failOnce) {
      failOnce = null;
      throw ApiError(404);
    }
  }
}

ResponseBody jsonBody(Object? json, [int status = 200]) =>
    ResponseBody.fromString(
      jsonEncode(json),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );

/// Тесты `HomeView.svelte`: три секции по статусам, поиск-фильтр,
/// handleStatusChange (переход между секциями), рандомайзер.
void main() {
  late ProviderContainer container;
  late StubAdapter adapter;
  var openedId = '';

  Future<void> pumpHome(
    WidgetTester tester, {
    String? category,
    VoidCallback? clearCategory,
    VoidCallback? openStale,
    VoidCallback? listsChanged,
    Size size = const Size(1440, 900),
    ThemeData? theme,
    double textScale = 1,
    bool sharedLibrary = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    openedId = '';
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: theme ?? buildTsundokuTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(
            body: CustomScrollView(
              slivers: [
                HomeView(
                  selectedCategory: category,
                  loadLibraryCards: sharedLibrary
                      ? container.read(omniLibraryProvider.notifier).loadCards
                      : null,
                  onClearCategory: clearCategory,
                  onOpenStaleBacklog: openStale,
                  refreshKey: 0,
                  onOpen: (item) => openedId = item.id,
                  onMediaChanged: () {},
                  onListsChanged: listsChanged,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (sharedLibrary) {
      // The next page is deliberately blocked, with a live loading animation.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      return;
    }
    await tester.pumpAndSettle(const Duration(milliseconds: 300));
  }

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    adapter = StubAdapter((options) {
      if (options.path != '/api/media') return jsonBody([]);
      final items = <Map<String, Object?>>[
        {
          'id': 'p1',
          'title': 'Читаемая книга',
          'type': 'book',
          'status': 1,
          'currentPage': 10,
          'totalPages': 100,
          'createdAt': '2026-01-01T00:00:00Z',
          'updatedAt': '2026-01-01T00:00:00Z',
          'lastActivityAt': '2026-01-02T00:00:00Z',
        },
        {
          'id': 'u1',
          'title': 'Запланированная манга',
          'type': 'manga',
          'status': 0,
          'createdAt': '2026-01-01T00:00:00Z',
          'updatedAt': '2026-01-01T00:00:00Z',
          'lastActivityAt': '2026-01-02T00:00:00Z',
        },
        {
          'id': 'c1',
          'title': 'Завершённая игра',
          'type': 'game',
          'status': 2,
          'score': 9,
          'createdAt': '2026-01-01T00:00:00Z',
          'updatedAt': '2026-01-01T00:00:00Z',
          'lastActivityAt': '2026-01-02T00:00:00Z',
        },
      ];
      final search = options.queryParameters['search']
          ?.toString()
          .toLowerCase();
      return jsonBody(
        search == null
            ? items
            : items
                  .where(
                    (item) =>
                        item['title'].toString().toLowerCase().contains(search),
                  )
                  .toList(),
      );
    });
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    dio.httpClientAdapter = adapter;
    final api = TsundokuApi(dio);
    container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(api)],
    );
    addTearDown(container.dispose);
  });

  group('manual list selection', () {
    late _BatchApi api;
    late int changes;

    setUp(() async {
      changes = 0;
      api = _BatchApi(
        Dio()
          ..httpClientAdapter = StubAdapter((options) {
            if (options.path == '/api/lists') {
              return jsonBody([
                for (final name in ['Manual', 'Smart'])
                  {
                    'id': name,
                    'name': name,
                    'itemsCount': 0,
                    'isSmart': name == 'Smart',
                    'updatedAt': '2026-01-01T00:00:00Z',
                  },
              ]);
            }
            if (options.path == '/api/media') {
              return jsonBody([
                for (final name in ['Alpha', 'Beta', 'Group'])
                  {
                    'id': name,
                    'title': name,
                    'type': 'book',
                    'status': name == 'Beta' ? 0 : 1,
                    'createdAt': '2026-01-01T00:00:00Z',
                    if (name == 'Group') ...{'isGroup': true, 'memberCount': 3},
                  },
              ]);
            }
            return jsonBody(<String, dynamic>{});
          }),
      );
      container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(api)],
      );
      addTearDown(container.dispose);
      await container
          .read(uiSettingsProvider.notifier)
          .setDefaultGroupBy('all');
    });

    Future<void> press(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(ValueKey(key)).last);
      await tester.pumpAndSettle();
    }

    Future<void> start(WidgetTester tester) async {
      await pumpHome(tester, listsChanged: () => changes++);
      await press(tester, 'library-select');
      await press(tester, 'Alpha');
      await press(tester, 'Beta');
      expect(find.text('Выбрано — 2'), findsOneWidget);
      expect(openedId, isEmpty);
    }

    testWidgets('keyboard activation toggles an individual checkbox', (
      tester,
    ) async {
      await pumpHome(tester, listsChanged: () => changes++);
      await press(tester, 'library-select');
      final tile = find.byKey(const ValueKey('Alpha')).last;
      final indicator = find.descendant(
        of: tile,
        matching: find.byIcon(LucideIcons.square),
      );
      Focus.of(tester.element(indicator)).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Выбрано — 1'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics &&
              widget.properties.label == 'Alpha' &&
              widget.properties.checked == true &&
              widget.properties.onTap != null,
        ),
        findsOneWidget,
      );
      await press(tester, 'Alpha');
      expect(find.text('Выбрано — 0'), findsOneWidget);
      expect(openedId, isEmpty);
      expect(api.writes, isEmpty);
    });

    testWidgets('category, status and individual scopes share one set of IDs', (
      tester,
    ) async {
      final settings = container.read(uiSettingsProvider.notifier);
      await settings.setDefaultGroupBy('type');
      await pumpHome(tester, listsChanged: () {});
      await press(tester, 'library-select');
      final all = find.byKey(const ValueKey('selection-all'));
      final section = find.byWidgetPredicate(
        (w) =>
            w is Checkbox &&
            w.semanticLabel?.startsWith('Выбрать раздел') == true,
      );
      expect(tester.widget<Checkbox>(section).value, false);
      await press(tester, 'Alpha');
      expect(tester.widget<Checkbox>(section).value, isNull);
      expect(tester.widget<Checkbox>(all).value, isNull);
      await tester.tap(section);
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(section).value, true);
      expect(find.text('Выбрано — 2'), findsOneWidget);
      await settings.setDefaultGroupBy('status');
      await tester.pumpAndSettle();
      final active = find.byKey(
        const ValueKey<(String, Key)>((
          'section',
          ValueKey(MediaStatus.inProgress),
        )),
      );
      await tester.tap(active);
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(active).value, false);
      expect(find.text('Выбрано — 1'), findsOneWidget);
      await press(tester, 'selection-add');
      await press(tester, 'selection-list-Manual');
      expect(api.writes, [('Manual', 'Beta')]);
      await press(tester, 'selection-close');
    });

    testWidgets(
      'all matches on a filtered category ignores groups and other statuses',
      (tester) async {
        await container.read(uiSettingsProvider.notifier).setStatusFilter('1');
        await pumpHome(
          tester,
          category: 'book',
          listsChanged: () {},
          size: const Size(390, 900),
        );
        await press(tester, 'library-select');
        await press(tester, 'selection-all');
        expect(find.text('Выбрано — 1'), findsOneWidget);
        await press(tester, 'selection-all');
        expect(find.text('Выбрано — 0'), findsOneWidget);
        await press(tester, 'selection-all');
        await press(tester, 'selection-add');
        await press(tester, 'selection-list-Manual');
        expect(api.writes, [('Manual', 'Alpha')]);
        await press(tester, 'selection-close');
      },
    );

    testWidgets(
      'a queued clear stays a clear when the final page adds a match',
      (tester) async {
        final resume = Completer<void>();
        api.dio.httpClientAdapter = StubAdapter((options) async {
          if (options.path != '/api/media') return jsonBody([]);
          final last = options.queryParameters['offset'].toString() == '500';
          if (last) await resume.future;
          return jsonBody([
            for (var i = 0; i < (last ? 1 : TsundokuApi.libraryPageSize); i++)
              {
                'id': last ? 'last' : 'Alpha',
                'title': last ? 'last' : 'Alpha',
                'type': 'book',
                'status': 1,
                'createdAt': '2026-01-01T00:00:00Z',
              },
          ])..headers['x-total-count'] = ['501'];
        });
        await pumpHome(tester, listsChanged: () {}, sharedLibrary: true);
        for (final key in ['library-select', 'Alpha', 'selection-all']) {
          await tester.tap(find.byKey(ValueKey(key)).last);
          await tester.pump();
        }
        expect(find.text('Загружаем все совпадения…'), findsOneWidget);
        resume.complete();
        await tester.pumpAndSettle();
        expect(find.text('Выбрано — 0'), findsOneWidget);
      },
    );

    for (final changeFilter in [false, true]) {
      testWidgets(
        'selection waits for overlapping pages beyond the row limit, filter change=$changeFilter',
        (tester) async {
          const page = TsundokuApi.libraryPageSize;
          const total = 10 * page + 1;
          final resume = Completer<void>();
          final offsets = <int>[];
          api.dio.httpClientAdapter = StubAdapter((options) async {
            if (options.path != '/api/media') return jsonBody([]);
            final offset = int.parse(
              options.queryParameters['offset']?.toString() ?? '0',
            );
            offsets.add(offset);
            if (offset == page) await resume.future;
            return jsonBody([
              for (var i = offset; i < offset + page && i < total; i++)
                {
                  'id': i == page ? '0' : i.toString(),
                  'title': 'Book $i',
                  'type': i == 1 ? 'game' : 'book',
                  'status': i.isEven ? 1 : 0,
                  'createdAt': '2026-01-01T00:00:00Z',
                },
            ])..headers['x-total-count'] = ['$total'];
          });
          await pumpHome(tester, listsChanged: () {}, sharedLibrary: true);
          await tester.tap(find.byKey(const ValueKey('library-select')));
          await tester.pump();
          await tester.tap(find.byKey(const ValueKey('selection-all')));
          await tester.pump();
          expect(find.text('Загружаем все совпадения…'), findsOneWidget);
          if (changeFilter) {
            await container
                .read(uiSettingsProvider.notifier)
                .setStatusFilter('1');
            await tester.pump();
          }
          resume.complete();
          await tester.pumpAndSettle();
          expect(
            find.text('Выбрано — ${changeFilter ? 0 : total - 1}'),
            findsOneWidget,
          );
          if (!changeFilter) {
            await container
                .read(uiSettingsProvider.notifier)
                .setDefaultGroupBy('type');
            await tester.pumpAndSettle();
            final books = find.byKey(
              const ValueKey<(String, Key)>((
                'section',
                ValueKey(('type', 'book')),
              )),
            );
            await tester.tap(books);
            await tester.pumpAndSettle();
            expect(find.text('Выбрано — 1'), findsOneWidget);
          }
          expect(offsets, [for (var i = 0; i < total; i += page) i]);
          expect(find.byType(MediaCard).evaluate().length, lessThan(100));
          expect(api.writes, isEmpty);
        },
      );
    }

    testWidgets('excludes groups and drops only IDs hidden by filters', (
      tester,
    ) async {
      await start(tester);
      await press(tester, 'Group');
      expect(find.text('Выбрано — 2'), findsOneWidget);
      final settings = container.read(uiSettingsProvider.notifier);
      await settings.setSortPriorities(const [
        SortRule(
          criterion: SortCriterion.title,
          enabled: true,
          direction: SortOrder.desc,
        ),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Выбрано — 2'), findsOneWidget);
      await settings.setStatusFilter('1');
      await tester.pumpAndSettle();
      await settings.setStatusFilter('all');
      await tester.pumpAndSettle();
      expect(find.text('Выбрано — 1'), findsOneWidget);
      await press(tester, 'selection-add');
      expect(find.text('Smart'), findsNothing);
      await press(tester, 'selection-list-Manual');
      expect(api.writes, [('Manual', 'Alpha')]);
      await press(tester, 'selection-close');
      expect(changes, 1);
      expect(find.byKey(const ValueKey('library-select')), findsOneWidget);
    });

    testWidgets('reports partial results and retries only unconfirmed IDs', (
      tester,
    ) async {
      api.failOnce = 'Alpha';
      await start(tester);
      await press(tester, 'selection-add');
      await press(tester, 'selection-list-Manual');
      expect(find.text('Без подтверждения — 1'), findsOneWidget);
      expect(find.textContaining('1 из 2'), findsOneWidget);
      await press(tester, 'selection-retry');
      expect(api.writes, [
        ('Manual', 'Alpha'),
        ('Manual', 'Beta'),
        ('Manual', 'Alpha'),
      ]);
      expect(find.textContaining('2 из 2'), findsOneWidget);
      await press(tester, 'selection-close');
      expect(changes, 1);
    });

    for (final reset in [false, true]) {
      testWidgets(
        'stops after the current write on ${reset ? 'profile switch' : 'cancel'}',
        (tester) async {
          api.hold = Completer<void>();
          await start(tester);
          await press(tester, 'selection-add');
          await press(tester, 'selection-list-Manual');
          if (reset) {
            container.read(serverSessionProvider.notifier).activate((
              profileId: 'other',
              url: 'https://other.invalid',
              token: null,
            ));
          } else {
            await press(tester, 'selection-stop');
          }
          api.hold!.complete();
          await tester.pumpAndSettle();
          expect(api.writes, [('Manual', 'Alpha')]);
          expect(find.text('Не отправлено — 1'), findsOneWidget);
          await press(tester, 'selection-close');
          expect(changes, reset ? 0 : 1);
          if (!reset) {
            expect(find.text('Выбрано — 1'), findsOneWidget);
            await press(tester, 'selection-cancel');
            expect(
              find.byKey(const ValueKey('library-select')),
              findsOneWidget,
            );
          }
        },
      );
    }

    testWidgets('narrow screen selection resets on category navigation', (
      tester,
    ) async {
      Future<void> show(String? category) => pumpHome(
        tester,
        size: const Size(390, 900),
        category: category,
        listsChanged: () => changes++,
      );
      await show(null);
      await press(tester, 'library-select');
      await press(tester, 'Alpha');
      expect(find.text('Выбрано — 1'), findsOneWidget);
      await show('book');
      expect(find.byKey(const ValueKey('library-select')), findsOneWidget);
      expect(api.writes, isEmpty);
    });
  });

  testWidgets('stale badge counts only old active titles and opens triage', (
    tester,
  ) async {
    var opens = 0;
    await pumpHome(tester, openStale: () => opens++);
    await tester.tap(find.text('1 без активности >180 дн.'));
    await tester.pump();
    expect(opens, 1);
    expect(openedId, isEmpty);
    expect(adapter.seen.every((request) => request.method == 'GET'), isTrue);
  });

  testWidgets('три секции: В процессе / В планах / Завершено с карточками', (
    tester,
  ) async {
    await pumpHome(tester);
    final heading = find.text('В процессе');
    expect(heading, findsOneWidget);
    expect(
      find.descendant(
        of: find.ancestor(of: heading, matching: find.byType(Row)).first,
        matching: find.text('1'),
      ),
      findsOneWidget,
    );
    expect(find.text('В планах'), findsOneWidget);
    await tester.tap(find.text('Читаемая книга'));
    expect(openedId, 'p1');
    expect(find.text('Запланированная манга'), findsOneWidget);
    // Секция «Завершено» ниже вьюпорта — слайвер-виртуализация: прокрутка.
    await tester.scrollUntilVisible(
      find.text('Завершённая игра'),
      500,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Завершённая игра'), findsOneWidget);
  });

  testWidgets('franchise sections stay lazy through 40 → 41 → 40', (
    tester,
  ) async {
    final dio = Dio()
      ..httpClientAdapter = StubAdapter(
        (options) => jsonBody(
          options.path == '/api/media'
              ? [
                  for (var i = 0; i < 41; i++)
                    {
                      'id': 'book-$i',
                      'title': 'Shared prefix: $i',
                      'type': 'book',
                      'status': i == 40 ? 0 : 1,
                      if (i < 38) ...{
                        'isGroup': true,
                        'franchiseId': 'book-$i',
                        'franchiseName': 'Cycle ${i ~/ 2}',
                        'memberCount': 2,
                      },
                      'createdAt': '2026-01-01T00:00:00Z',
                    },
                ]
              : [],
        ),
      );
    container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
    );
    addTearDown(container.dispose);
    final settings = container.read(uiSettingsProvider.notifier);
    await settings.setDefaultGroupBy('franchise');
    await settings.setStatusFilter('1');
    await pumpHome(tester);

    for (final count in [40, 41, 40]) {
      await settings.setStatusFilter(count == 40 ? '1' : 'all');
      await tester.pumpAndSettle();
      final sections = tester
          .widget<MediaGrid>(find.byType(MediaGrid))
          .sections!;
      expect(sections, hasLength(39));
      expect(sections.last.items, hasLength(count - 38));
      expect(sections.expand((s) => s.items), hasLength(count));
      expect(find.textContaining('Cycle '), findsWidgets);
      expect(find.byType(MediaCard).evaluate().length, lessThan(10));
      expect(find.text('Без франшизы'), findsNothing);
    }
    await tester.scrollUntilVisible(
      find.text('Без франшизы'),
      700,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Без франшизы'), findsOneWidget);
  });

  testWidgets('novels stay visible without being counted as time fits', (
    tester,
  ) async {
    final dio = Dio()
      ..httpClientAdapter = StubAdapter(
        (options) => jsonBody(
          options.path == '/api/media'
              ? [
                  {
                    'id': 'novel',
                    'title': 'Novel',
                    'type': 'book',
                    'format': 'web_novel',
                    'status': 1,
                    'totalPages': 1,
                    'createdAt': '2026-01-01T00:00:00Z',
                  },
                ]
              : [],
        ),
      );
    container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
    );
    addTearDown(container.dispose);
    await pumpHome(tester);
    await tester.tap(
      find
          .ancestor(
            of: find.byIcon(LucideIcons.clock3),
            matching: find.byType(InkWell),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('15 м'));
    await tester.pumpAndSettle();
    final hint = tester
        .widget<MediaCard>(find.byType(MediaCard))
        .props
        .timeHint!;
    expect(hint.canFinishNow, isFalse);
    expect(find.text(hint.label), findsNothing);
    expect(find.byTooltip(hint.label), findsNothing);
    expect(hint.label, 'Время на главу неизвестно');
    expect(find.text('Без оценки времени на главу — 1'), findsOneWidget);
    expect(find.textContaining('Подходит тайтлов'), findsNothing);
  });

  testWidgets('empty results identify and clear category, status and query', (
    tester,
  ) async {
    final settings = container.read(uiSettingsProvider.notifier);
    await settings.setStatusFilter('2');
    await settings.setDefaultGroupBy('type');
    var cleared = false;
    await pumpHome(
      tester,
      category: 'book',
      clearCategory: () => cleared = true,
    );
    final field = find.byType(TextField).first;
    await tester.enterText(field, 'Missing');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(find.text('Книги · Завершено · "Missing"'), findsOneWidget);
    expect(find.text('Ничего не найдено'), findsOneWidget);
    expect(find.text('В библиотеке пока нет тайтлов'), findsNothing);
    await tester.tap(find.text('Сбросить фильтры'));
    await tester.pumpAndSettle();
    expect(cleared, isTrue);
    expect(container.read(uiSettingsProvider).statusFilter, 'all');
    expect(container.read(uiSettingsProvider).defaultGroupBy, 'type');
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    expect(find.text('Читаемая книга'), findsOneWidget);
  });

  testWidgets('a time budget and text restriction can be cleared together', (
    tester,
  ) async {
    await pumpHome(tester, category: 'game');
    await tester.tap(find.byTooltip('Сколько есть времени?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15 м'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Missing');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Игры · "Missing" · 15 м'), findsOneWidget);
    await tester.tap(find.text('Сбросить фильтры'));
    await tester.pumpAndSettle();
    expect(find.text('Завершённая игра'), findsOneWidget);
  });

  testWidgets('a time budget has its own empty state and reset', (
    tester,
  ) async {
    await pumpHome(tester, category: 'game');
    await tester.tap(
      find
          .ancestor(
            of: find.byIcon(LucideIcons.clock3),
            matching: find.byType(InkWell),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('15 м'));
    await tester.pumpAndSettle();
    expect(find.text('Ничего не подошло'), findsOneWidget);
    expect(find.text('Сбросить фильтры'), findsNothing);
    await tester.tap(find.text('Сбросить'));
    await tester.pumpAndSettle();
    expect(find.text('Завершённая игра'), findsOneWidget);
  });

  testWidgets('поиск фильтрует секции (чипы + TotalBadge)', (tester) async {
    await pumpHome(tester);
    // Ввод поиска: «манга» оставляет только плановую мангу.
    await tester.enterText(find.byType(TextField).first, 'манга');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Запланированная манга'), findsOneWidget);
    expect(find.text('Читаемая книга'), findsNothing);
    // Чип активного фильтра.
    expect(find.textContaining('"манга"'), findsOneWidget);
  });

  testWidgets('library search applies a category-only autocomplete command', (
    tester,
  ) async {
    await pumpHome(tester);
    final field = find.byType(TextField).first;
    final hint = find.byTooltip('Команды поиска');
    expect(find.descendant(of: hint, matching: find.text('/')), findsOneWidget);
    await tester.tap(hint);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, '/');
    await tester.enterText(field, '/anim');
    await tester.pumpAndSettle();
    await tester.tap(find.text('/anime'));
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    expect(
      find.byKey(const ValueKey('search-category-filter')),
      findsOneWidget,
    );
    final search = adapter.seen.lastWhere(
      (request) => request.path == '/api/media',
    );
    expect(search.queryParameters, containsPair('isAnime', true));
    expect(search.queryParameters, isNot(contains('search')));

    await tester.tap(find.byTooltip('Убрать фильтр «Аниме»'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('search-category-filter')), findsNothing);
  });

  testWidgets('library search keeps literal slashes after applying a command', (
    tester,
  ) async {
    await pumpHome(tester);
    final field = find.byType(TextField).first;
    await tester.enterText(field, 'Fate/stay //game /anim');
    await tester.pumpAndSettle();
    await tester.tap(find.text('/anime'));
    await tester.pumpAndSettle();

    expect(
      tester.widget<TextField>(field).controller!.text,
      'Fate/stay //game',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    final search = adapter.seen.lastWhere(
      (request) => request.path == '/api/media',
    );
    expect(search.queryParameters, containsPair('isAnime', true));
    expect(search.queryParameters, containsPair('search', 'Fate/stay /game'));
  });

  testWidgets('🎲 рандомайзер: тост + onOpen выбранного тайтла', (
    tester,
  ) async {
    await pumpHome(tester);
    await tester.tap(find.byTooltip('Случайный тайтл'));
    await tester.pumpAndSettle();
    // Тост показан и onOpen вызван с одним из элементов.
    expect(openedId, isNotEmpty);
    expect(
      ['p1', 'u1', 'c1'].contains(openedId),
      isTrue,
      reason: 'рандомайзер открывает тайтл с экрана',
    );
  });

  testWidgets('hover-тап по статус-бейджу карточки → сменить на «Завершено»', (
    tester,
  ) async {
    await pumpHome(tester);
    // Наводим курсор на карточку в процессе → статус-бейдж → поповер.
    final center = tester.getCenter(find.text('Читаемая книга'));
    final gesture = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      pointer: 7,
    );
    await gesture.addPointer(location: center);
    addTearDown(gesture.removePointer);
    await gesture.moveTo(center);
    await tester.pumpAndSettle();

    await tester.tapAt(tester.getCenter(find.byIcon(LucideIcons.play).first));
    await tester.pumpAndSettle();
    // Выбор «Завершено» → карточка переезжает в завершённую секцию.
    await tester.tap(find.text('Завершено').hitTestable());
    await gesture.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    // Секция «Завершено» теперь содержит и эту книгу (2 карточки там).
    final card = find.byWidgetPredicate(
      (widget) => widget is MediaCard && widget.props.item.id == 'p1',
    );
    await tester.scrollUntilVisible(
      card,
      500,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester.widget<MediaCard>(card).props.item.status,
      MediaStatus.completed,
    );
  });

  testWidgets('toolbar aligns search and selection controls on touch', (
    tester,
  ) async {
    await pumpHome(tester, listsChanged: () {});
    final searchFieldFinder = find.byType(TsundokuTextField);
    final searchContainerFinder = find
        .descendant(of: searchFieldFinder, matching: find.byType(Container))
        .first;
    final randomButtonFinder = find
        .ancestor(
          of: find.byIcon(LucideIcons.dices),
          matching: find.byType(IconButton),
        )
        .first;
    final fieldRect = tester.getRect(searchFieldFinder);
    final searchRect = tester.getRect(searchContainerFinder);
    final buttonRect = tester.getRect(randomButtonFinder);
    expect(fieldRect, searchRect);
    expect(searchRect.height, Workspace.touch);
    expect(buttonRect.height, searchRect.height);
    expect(buttonRect.center.dy, searchRect.center.dy);
    expect(
      tester.getCenter(find.byKey(const ValueKey('library-select'))).dy,
      searchRect.center.dy,
    );
    await tester.tap(find.byKey(const ValueKey('library-select')));
    await tester.pumpAndSettle();
    expect(tester.getRect(searchFieldFinder), searchRect);
    expect(
      tester.getTopLeft(find.textContaining('Выбирайте отдельные')).dy,
      greaterThan(searchRect.bottom),
    );
  });

  testWidgets('a palette change reuses sorted sections and the search draft', (
    tester,
  ) async {
    await pumpHome(tester);
    final controller = tester
        .widget<TextField>(find.byType(TextField))
        .controller!;
    final grid = find.byType(MediaGrid);
    final sections = tester.widget<MediaGrid>(grid).sections;
    expect(sections, isNotEmpty);
    await pumpHome(
      tester,
      theme: buildTsundokuTheme(
        tokens: TsundokuTheme.resolve(
          const VisualPreferences(palette: PaletteFamily.raspberry),
          Brightness.light,
        ),
      ),
    );
    expect(tester.widget<MediaGrid>(grid).sections, same(sections));
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller,
      same(controller),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'narrow scaled filters keep time, random and selection actions reachable',
    (tester) async {
      await pumpHome(
        tester,
        size: const Size(288, 900),
        textScale: 2,
        listsChanged: () {},
      );
      expect(tester.takeException(), isNull);
      for (final finder in [
        find.byKey(const ValueKey('library-select')),
        find.byKey(const ValueKey('library-row-limit')),
        find.widgetWithIcon(IconButton, LucideIcons.dices),
      ]) {
        expect(
          tester.getSize(finder).height,
          greaterThanOrEqualTo(Workspace.touch),
        );
        expect(tester.getRect(finder).right, lessThanOrEqualTo(288));
      }
      await tester.tap(
        find
            .ancestor(
              of: find.byIcon(LucideIcons.clock3),
              matching: find.byType(InkWell),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(TsundokuTextField), findsNWidgets(2));
    },
  );

  for (final (label, category) in [('Home', null), ('Library', 'book')]) {
    testWidgets('$label toggles the row limit with a matching square icon', (
      tester,
    ) async {
      final capped = columnsForWidth(1440) * 6;
      final total = capped + 2;
      adapter = StubAdapter(
        (options) => jsonBody(
          options.path == '/api/media'
              ? [
                  for (var index = 0; index < total; index++)
                    {
                      'id': 'book-$index',
                      'title': 'Book $index',
                      'type': 'book',
                      'status': 1,
                      'createdAt': '2026-01-01T00:00:00Z',
                    },
                ]
              : [],
        ),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(TsundokuApi(dio))],
      );
      addTearDown(container.dispose);
      await pumpHome(tester, category: category);

      final limit = find.byKey(const ValueKey('library-row-limit'));
      final clock = find.byIcon(LucideIcons.clock3);
      final dice = find.byIcon(LucideIcons.dices);
      final toggleIcon = find.descendant(
        of: limit,
        matching: find.byIcon(LucideIcons.layoutGrid),
      );
      final random = find.widgetWithIcon(IconButton, LucideIcons.dices);
      final size = tester.getSize(random);
      expect(size, const Size.square(Workspace.touch));
      expect(
        tester.getSize(
          find.ancestor(of: clock, matching: find.byType(Container)).first,
        ),
        size,
      );
      expect(tester.getSize(limit), size);
      expect(tester.getCenter(limit).dy, tester.getCenter(clock).dy);
      expect(tester.getCenter(limit).dy, tester.getCenter(dice).dy);
      expect(toggleIcon, findsOneWidget);
      expect(
        find.descendant(of: limit, matching: find.byType(Text)),
        findsNothing,
      );
      final selection = find.descendant(
        of: limit,
        matching: find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.selected != null,
        ),
      );

      void expectMode(bool compact) {
        expect(tester.widget<IconButton>(limit).isSelected, !compact);
        final style = IconButtonTheme.of(tester.element(limit)).style!;
        expect(
          style.backgroundColor!.resolve({WidgetState.selected}),
          isNot(style.backgroundColor!.resolve({})),
        );
        expect(
          tester.widget<Semantics>(selection).properties.selected,
          !compact,
        );
        expect(
          find.byTooltip(
            compact
                ? 'Показать все (сейчас до 6 рядов)'
                : 'Ограничить до 6 рядов',
          ),
          findsOneWidget,
        );
        expect(
          tester
              .widget<TsundokuTotalBadge>(find.byType(TsundokuTotalBadge))
              .shown,
          compact ? capped : total,
        );
      }

      expectMode(category == null);
      await tester.tap(limit);
      await tester.pumpAndSettle();
      expectMode(category != null);
      expect(
        container.read(uiSettingsProvider).homeClampRows,
        category != null,
      );
      await tester.tap(limit);
      await tester.pumpAndSettle();
      expectMode(category == null);
    });
  }

  testWidgets(
    'завершение фоновой задачи в jobsClient снимает плашку «Синхронизация» без сброса в скелетон',
    (tester) async {
      var enriched = false;
      adapter = StubAdapter((options) {
        if (options.path == '/api/media') {
          return jsonBody([
            {
              'id': 'sync-1',
              'title': 'Новый тайтл',
              'type': 'tvshow',
              'isAnime': true,
              'status': 1,
              'syncStatus': enriched ? 0 : 1,
              'createdAt': '2026-01-01T00:00:00Z',
              'updatedAt': enriched
                  ? '2026-01-01T00:05:00Z'
                  : '2026-01-01T00:00:00Z',
            },
          ]);
        }
        return jsonBody([]);
      });
      final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
      dio.httpClientAdapter = adapter;
      final api = TsundokuApi(dio);
      container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(api)],
      );
      addTearDown(container.dispose);

      final jobs = container.read(jobsClientProvider.notifier);
      jobs.attachApi(api);
      jobs.applyJson(
        jsonEncode({
          'jobId': 'job-sync-1',
          'mediaId': 'sync-1',
          'title': 'Новый тайтл',
          'progressPercent': 30,
          'currentStep': 'Обогащение',
          'status': 'Running',
          'startedAt': '2026-01-01T00:00:00Z',
        }),
      );

      container.read(homeCacheProvider).invalidate(homeKey);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: CustomScrollView(
                slivers: [
                  HomeView(
                    refreshKey: 0,
                    onOpen: (_) {},
                    onMediaChanged: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Новый тайтл'), findsOneWidget);
      final badge = find.byTooltip('Синхронизация');
      expect(badge, findsOneWidget);
      final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await pointer.addPointer(location: Offset.zero);
      await pointer.moveTo(tester.getCenter(badge));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Синхронизация'), findsOneWidget);
      await pointer.removePointer();
      await tester.pump();

      // Задача на сервере завершилась -> SSE присылает Completed.
      enriched = true;
      jobs.applyJson(
        jsonEncode({
          'jobId': 'job-sync-1',
          'mediaId': 'sync-1',
          'title': 'Новый тайтл',
          'progressPercent': 100,
          'currentStep': 'Готово',
          'status': 'Completed',
          'startedAt': '2026-01-01T00:00:00Z',
        }),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle(const Duration(seconds: 5));

      expect(find.text('Новый тайтл'), findsOneWidget);
      expect(badge, findsNothing);
      expect(find.text('Синхронизация'), findsNothing);
    },
  );
}
