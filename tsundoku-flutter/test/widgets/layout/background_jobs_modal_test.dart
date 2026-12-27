import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/franchise_counting.dart';
import 'package:tsundoku_flutter/shared/api/jobs_client.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_theme.dart';
import 'package:tsundoku_flutter/shared/theme/tsundoku_tokens.dart';
import 'package:tsundoku_flutter/shared/ui/toast.dart';
import 'package:tsundoku_flutter/shared/types/index.dart';
import 'package:tsundoku_flutter/widgets/layout/background_jobs_modal.dart';
import 'package:tsundoku_flutter/widgets/media-detail/external_detail_modal.dart';

class StubAdapter implements HttpClientAdapter {
  final ResponseBody Function(RequestOptions options) handler;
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

/// No-op jobs-контроллер: SSE-машина покрыта своими тестами.
class _NoopJobs extends JobsClientController {
  @override
  void connect() {}
}

/// Тесты полного цикла `BackgroundJobsModal.svelte`: очередь (прогресс/отмена),
/// review master-detail (авто-поиск, resolve/keep/merge/delete, keepAll/
/// resolveAll, hotkeys, превью ExternalDetailModal) + unit-тесты чистых
/// функций скоринга/сортировки/ETA.
void main() {
  late StubAdapter adapter;
  late ProviderContainer container;
  // Мутируемый handler: тесты переключают поведение посреди теста без
  // пересоздания dio/контейнера.
  ResponseBody Function(RequestOptions options) handler = (options) =>
      jsonBody(<String, Object?>{});

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    handler = (options) => jsonBody(<String, Object?>{});
    adapter = StubAdapter((options) => handler(options));
  });

  void setupApi() {
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    dio.httpClientAdapter = adapter;
    final api = TsundokuApi(dio);
    container = ProviderContainer(
      overrides: [
        apiClientProvider.overrideWithValue(api),
        jobsClientProvider.overrideWith(_NoopJobs.new),
      ],
    );
    addTearDown(container.dispose);
    // jobs-контроллер берёт api через attachApi (как App в initState);
    // warm-up read: ленивый build() иначе затёр бы стейт, установленный
    // до первого pumpWidget.
    container.read(jobsClientProvider.notifier).attachApi(api);
  }

  Map<String, Object?> pendingJson(Map<String, Object?> extra) => {
    'id': 'm1',
    'title': 'Фрирен',
    'romajiTitle': 'Frieren',
    'originalTitle': null,
    'type': 'manga',
    'isAnime': false,
    'releaseYear': 2020,
    'author': 'Yamada Kanehito',
    'currentProgress': 3,
    'totalCount': 12,
    'candidates': <Object?>[],
    ...extra,
  };

  Map<String, Object?> candidateJson(
    String source,
    String id, {
    String title = 'Frieren',
  }) => {
    'externalId': id,
    'externalSource': source,
    'title': title,
    'type': 'manga',
    'totalCount': 12,
    'releaseYear': 2020,
  };

  void setPending(List<Map<String, Object?>> items) {
    final matches = <PendingMatchItemDto>[
      for (final e in items)
        PendingMatchItemDto.fromJson(e as Map<String, dynamic>),
    ];
    container
        .read(jobsClientProvider.notifier)
        .setPendingMatchesForTest(matches);
  }

  Future<void> pumpModal(
    WidgetTester tester, {
    Size size = const Size(1440, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildTsundokuTheme(),
          home: const BackgroundJobsModal(),
        ),
      ),
    );
    await tester.pump();
  }

  group('unit: чистые функции', () {
    test('extractLatin/extractRussian: скобки, латиница, кириллица', () {
      expect(extractLatin('Frieren'), 'Frieren');
      expect(extractLatin('Фрирен (Frieren)'), 'Frieren');
      expect(extractLatin('Фрирен'), isNull);
      expect(extractLatin(''), isNull);
      expect(extractRussian('Фрирен (Frieren)'), 'Фрирен');
      expect(extractRussian('Frieren'), 'Frieren'); // нет кириллицы → trim
      expect(extractRussian('Фрирен'), 'Фрирен');
    });

    test('scoreCandidate does not award points for a pasted URL alone', () {
      final item = PendingMatchItemDto.fromJson(
        pendingJson({}) as Map<String, dynamic>,
      );
      final exact = ExternalMedia.fromJson(
        candidateJson('anilist', 'a1') as Map<String, dynamic>,
      );
      // Точное совпадение (60) + год (20) + автор (15) + количество (10) = 105 → кламп 100.
      expect(scoreCandidate(item, exact), 100);

      final direct = ExternalMedia.fromJson(
        {
          ...candidateJson('anilist', 'a1'),
          'title': 'Совсем другое название',
          'isDirectUrl': true,
        } as Map<String, dynamic>,
      );
      expect(scoreCandidate(item, direct), 0);

      final noMatch = ExternalMedia.fromJson(
        {...candidateJson('anilist', 'a1'), 'title': 'ZZZ Unrelated'}
            as Map<String, dynamic>,
      );
      expect(scoreCandidate(item, noMatch), 0);
    });

    test('sortCandidates: приоритет источника, внутри — скоринг', () {
      final item = PendingMatchItemDto.fromJson(
        pendingJson({}) as Map<String, dynamic>,
      );
      final kitsu = ExternalMedia.fromJson(
        candidateJson('kitsu', 'k1', title: 'Frieren') as Map<String, dynamic>,
      );
      final anilist = ExternalMedia.fromJson(
        candidateJson('anilist', 'a1', title: 'Фрирен') as Map<String, dynamic>,
      );
      final sorted = sortCandidates([kitsu, anilist], item, const {});
      expect(sorted.first.externalSource, 'anilist'); // приоритет выше
    });

    test(
      'a movie subtitle and shared alias do not score as the original series',
      () {
        final item = PendingMatchItemDto.fromJson(<String, dynamic>{
          'id': 'black-butler',
          'title': 'Тёмный Дворецкий',
          'romajiTitle': 'Kuroshitsuji',
          'type': 'tvshow',
          'isAnime': true,
          'releaseYear': 2008,
          'totalCount': 24,
        });
        final original = ExternalMedia.fromJson(<String, dynamic>{
          ...candidateJson('anilist', '3588'),
          'title': 'Black Butler',
          'romajiTitle': 'Kuroshitsuji',
          'releaseYear': 2008,
          'totalCount': 24,
          'format': 'TV',
          'type': 'anime',
        });
        final sequel = original.copyWith(
          title: 'Black Butler: Book of the Atlantic',
          romajiTitle: 'Kuroshitsuji Movie: Book of the Atlantic',
          synonyms: ['Kuroshitsuji'],
          releaseYear: 2017,
          totalCount: 1,
          format: 'MOVIE',
        );
        expect(scoreCandidate(item, original), 100);
        expect(scoreCandidate(item, sequel), inInclusiveRange(45, 60));
        expect(scoreCandidate(item, sequel.copyWith(matchScore: 41)), 41);
      },
    );

    test('stepCounts/etaMinutes/isBatchImport', () {
      final counts = stepCounts('[12/377] Title (авто)');
      expect(counts, isNotNull);
      expect(counts!.current, 12);
      expect(counts.total, 377);
      expect(stepCounts('Syncing'), isNull);
      // (377-12)*2.5/60 = 15.2 → ceil 16.
      final job = JobProgress.fromJson(
        {
          'jobId': 'j1',
          'title': 'Импорт списка',
          'progressPercent': 3,
          'currentStep': '[12/377] Title',
          'status': 'Running',
          'startedAt': '2024-01-01T00:00:00Z',
        } as Map<String, dynamic>,
      );
      expect(etaMinutes(job), 16);
      expect(isBatchImport(job), isTrue);
      final queued = JobProgress.fromJson(
        {
          'jobId': 'j2',
          'title': 'Sync',
          'progressPercent': 0,
          'currentStep': 'waiting',
          'status': 'Queued',
          'startedAt': '2024-01-01T00:00:00Z',
        } as Map<String, dynamic>,
      );
      expect(isBatchImport(queued), isFalse);
    });
  });

  group('widget: таб «Очередь»', () {
    testWidgets('пустая очередь → empty state', (tester) async {
      setupApi();
      await pumpModal(tester);
      await tester.pumpAndSettle();

      expect(find.text('Нет активных задач'), findsOneWidget);
    });

    testWidgets(
      'narrow job header keeps fractional progress and cancel reachable',
      (tester) async {
        setupApi();
        final controller = container.read(jobsClientProvider.notifier);
        controller.applyJson(
          jsonEncode({
            'jobId': 'narrow',
            'title': 'A long job updating a large collection',
            'progressPercent': 42.375,
            'currentStep': 'Loading',
            'status': 'Running',
            'startedAt': '2024-01-01T00:00:00Z',
          }),
        );
        await pumpModal(tester, size: const Size(360, 800));
        await tester.pumpAndSettle();
        expect(find.text('42.375%'), findsOneWidget);
        expect(find.text('Отменить задачу').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        controller.reset();
      },
    );

    testWidgets('queue offers retry only after confirming active status', (
      tester,
    ) async {
      setupApi();
      final active = {
        'jobId': 'j1',
        'title': 'Sync anime: Frieren',
        'progressPercent': 45,
        'currentStep': 'Fetching episodes',
        'status': 'Running',
        'startedAt': '2024-01-01T00:00:00Z',
      };
      var attempts = 0;
      handler = (options) {
        if (options.path == '/api/jobs/j1/cancel') {
          return jsonBody(null, ++attempts == 1 ? 403 : 204);
        }
        if (options.path == '/api/jobs') return jsonBody([active]);
        return jsonBody([]);
      };
      final controller = container.read(jobsClientProvider.notifier);
      controller.applyJson(jsonEncode(active));
      await pumpModal(tester);
      await tester.pumpAndSettle();

      expect(find.text('Sync anime: Frieren'), findsOneWidget);
      expect(find.text('45%'), findsOneWidget);
      expect(find.text('Отменить задачу'), findsOneWidget); // cancellable

      await tester.tap(find.text('Отменить задачу'));
      await tester.pumpAndSettle();
      expect(find.text('Нет прав для отмены этой задачи.'), findsOneWidget);
      await tester.tap(find.text('Повторить отмену'));
      await tester.pumpAndSettle();
      expect(attempts, 2);
      expect(find.text('Отмена запрошена. Ждём результата.'), findsOneWidget);
      expect(find.text('Отменить задачу'), findsNothing);
      controller.reset();
    });

    testWidgets('F16b missing job shows last progress and refresh guidance', (
      tester,
    ) async {
      setupApi();
      handler = (options) => jsonBody([]);
      final controller = container.read(jobsClientProvider.notifier);
      controller.applyJson(
        jsonEncode({
          'jobId': 'missing',
          'title': 'Import',
          'progressPercent': 45,
          'currentStep': 'Fetching episodes',
          'status': 'Running',
          'startedAt': '2024-01-01T00:00:00Z',
        }),
      );
      final sync = controller.syncJobs();
      await pumpModal(tester);
      await tester.pumpAndSettle();

      await sync;
      expect(
        find.text('Итог неизвестен. Обновите библиотеку.'),
        findsOneWidget,
      );
      expect(find.text('45%'), findsOneWidget);
      expect(find.text('Отменить задачу'), findsNothing);
      expect(find.text('Готово'), findsNothing);
      controller.reset();
    });

    testWidgets('shows localized franchise counts and allows cancellation', (
      tester,
    ) async {
      setupApi();
      container
          .read(jobsClientProvider.notifier)
          .applyJson(
            jsonEncode({
              'jobId': 'relations-job',
              'title': 'Fetch franchise relations',
              'kind': 'franchise-relations',
              'completedItems': 4,
              'totalItems': 12,
              'progressPercent': 34,
              'currentStep': '4 / 12',
              'status': 'Running',
              'startedAt': '2026-12-10T00:00:00Z',
            }),
          );
      await pumpModal(tester);
      await tester.pumpAndSettle();

      expect(find.text('Догрузка связей франшиз'), findsOneWidget);
      expect(find.text('Прогресс: 4 / 12'), findsOneWidget);
      expect(find.text('34%'), findsOneWidget);
      await tester.tap(find.text('Отменить задачу'));
      await tester.pumpAndSettle();
      expect(
        adapter.seen.any(
          (request) =>
              request.method == 'POST' &&
              request.path == '/api/jobs/relations-job/cancel',
        ),
        isTrue,
      );
    });

    testWidgets('banner при pending>0: gotoReview переключает таб', (
      tester,
    ) async {
      setupApi();
      setPending([pendingJson({})]);
      await pumpModal(tester);
      await tester.pumpAndSettle();

      expect(find.textContaining('сомневается'), findsOneWidget); // banner
      expect(find.text('Требуют уточнения'), findsOneWidget); // review tab

      await tester.tap(find.text('Перейти к выбору →'));
      await tester.pumpAndSettle();
      expect(container.read(jobsClientProvider).modalTab, JobsModalTab.review);
    });
  });

  group('widget: review master-detail', () {
    testWidgets('compares proposed member IDs and falls back on lost details', (
      tester,
    ) async {
      var available = true;
      handler = (options) {
        switch (options.path) {
          case '/api/media/pending-matches':
            return jsonBody([]);
          case '/api/franchises/suggestions':
            return jsonBody({
              'suggestions': [
                {
                  'id': 'suggestion',
                  'targetFranchiseId': 'group',
                  'memberItemIds': ['new', 'old'],
                  'memberTitles': ['Same title', 'Previous title'],
                  'matchConfidence': 100,
                  'evidenceSummary': 'Series record',
                },
              ],
            });
          case '/api/franchises/group/details':
            if (!available) return jsonBody(null, 404);
            return jsonBody({
              'summary': {'franchiseId': 'group', 'title': 'Saga'},
              'progress': <String, Object?>{},
              'members': [
                {
                  'id': 'old',
                  'title': 'Same title',
                  'type': 'book',
                  'status': 0,
                  'createdAt': '2026-01-01T00:00:00Z',
                },
              ],
            });
          default:
            return jsonBody(null, 404);
        }
      };
      setupApi();
      final jobs = container.read(jobsClientProvider.notifier);
      await tester.runAsync(jobs.refreshPendingMatches);
      jobs.setModalTab(JobsModalTab.review);
      await pumpModal(tester);
      await tester.pumpAndSettle();
      expect(find.text('Добавятся'), findsOneWidget);
      expect(find.text('Same title'), findsOneWidget);
      expect(find.text('Previous title'), findsNothing);
      await tester.tap(find.text('Уже в группе'));
      await tester.pumpAndSettle();
      expect(find.text('Same title'), findsNWidgets(2));
      available = false;
      container.read(franchiseRevisionProvider.notifier).changed();
      await tester.pumpAndSettle();
      expect(find.text('Добавятся'), findsNothing);
      expect(find.text('Уже в группе'), findsNothing);
      expect(find.text('Same title'), findsOneWidget);
      expect(find.text('Previous title'), findsOneWidget);
    });

    testWidgets(
      'extends an existing group with one title and dismisses a new group',
      (tester) async {
        final suggestions = [
          {
            'id': 'existing-suggestion',
            'targetFranchiseId': 'group-1',
            'memberTitles': ['Third volume'],
            'matchConfidence': 100,
            'evidenceSummary': 'Series record',
          },
          {
            'id': 'new-suggestion',
            'memberTitles': ['Volume A', 'Volume B'],
            'matchConfidence': 95,
            'evidenceSummary': 'Series record',
          },
        ];
        handler = (options) {
          switch (options.path) {
            case '/api/media/pending-matches':
              return jsonBody([]);
            case '/api/franchises/suggestions':
              return jsonBody({'suggestions': suggestions});
            case '/api/franchises/group-1/details':
              return jsonBody({
                'summary': {'franchiseId': 'group-1', 'title': 'Saga'},
                'progress': <String, Object?>{},
              });
            case '/api/franchises/suggestions/existing-suggestion/accept':
              suggestions.removeWhere(
                (item) => item['id'] == 'existing-suggestion',
              );
              return jsonBody(null, 204);
            case '/api/franchises/suggestions/new-suggestion/dismiss':
              suggestions.removeWhere((item) => item['id'] == 'new-suggestion');
              return jsonBody(null, 204);
            default:
              return jsonBody(<String, Object?>{});
          }
        };
        setupApi();
        final jobs = container.read(jobsClientProvider.notifier);
        await tester.runAsync(jobs.refreshPendingMatches);
        jobs.setModalTab(JobsModalTab.review);
        await pumpModal(tester);
        await tester.pumpAndSettle();

        expect(find.text('Добавить в «Saga»'), findsOneWidget);
        expect(find.text('Third volume'), findsOneWidget);
        expect(find.text('Предлагаемая группа'), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: find.byKey(const ValueKey('existing-suggestion')),
            matching: find.text('Объединить'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Third volume'), findsNothing);
        expect(container.read(franchiseRevisionProvider), 1);

        await tester.tap(find.text('Не объединять'));
        await tester.pumpAndSettle();
        expect(find.text('Volume A'), findsNothing);
        expect(container.read(franchiseRevisionProvider), 1);
        expect(container.read(clarificationCountProvider), 0);
      },
    );

    testWidgets('Steam review searches the base title and shows hours', (
      tester,
    ) async {
      handler = (options) => options.path == '/api/external/search'
          ? jsonBody(<Object?>[])
          : jsonBody(<String, Object?>{});
      setupApi();
      setPending([
        pendingJson({
          'title': 'Dishonored RHCP',
          'romajiTitle': 'Dishonored',
          'type': 'game',
          'currentProgress': 23,
          'totalCount': null,
        }),
      ]);
      container
          .read(jobsClientProvider.notifier)
          .setModalTab(JobsModalTab.review);

      await pumpModal(tester);
      await tester.pumpAndSettle();

      final searches = adapter.seen
          .where((request) => request.path == '/api/external/search')
          .map((request) => request.queryParameters['query']);
      expect(searches, isNotEmpty);
      expect(searches, everyElement('Dishonored'));
      expect(find.text('23 ч.'), findsOneWidget);
      expect(find.text('23 гл.'), findsNothing);
    });

    testWidgets(
      'automatic search updates the queue count and candidate metadata',
      (tester) async {
        handler = (options) {
          if (options.path == '/api/external/search') {
            if (options.queryParameters['source'] != 'anilist') {
              return jsonBody(<Object?>[]);
            }
            expect(options.queryParameters['query'], 'Frieren'); // romaji
            return jsonBody([
              candidateJson('anilist', 'a1'),
              candidateJson('anilist', 'a2', title: 'Frieren: KN'),
            ]);
          }
          return jsonBody(<String, Object?>{});
        };
        setupApi();
        setPending([
          pendingJson({}),
          pendingJson({
            'id': 'anime1',
            'title': 'Аниме для уточнения',
            'romajiTitle': null,
            'type': 'tvshow',
            'isAnime': true,
            'candidates': [
              {
                ...candidateJson('anilist', 'a3', title: 'Candidate'),
                'type': 'anime',
                'releaseYear': 2012,
                'studio': 'WHITE FOX',
                'matchScore': 95,
              },
            ],
          }),
        ]);
        container
            .read(jobsClientProvider.notifier)
            .setModalTab(JobsModalTab.review);
        await pumpModal(tester);
        await tester.pumpAndSettle();

        expect(find.text('Фрирен'), findsOneWidget);
        expect(find.text('Манга · 2 вар.'), findsOneWidget);
        // The detail search field also displays the prefilled title.
        expect(find.text('Frieren'), findsNWidgets(2));
        expect(find.text('Frieren: KN'), findsOneWidget);
        expect(find.text('100% совпадение'), findsOneWidget);

        await tester.tap(find.text('Аниме · 1 вар.'));
        await tester.pumpAndSettle();
        expect(
          find.text('AniList · 2012 · 12 эп. · WHITE FOX'),
          findsOneWidget,
        );
        expect(find.text('95% совпадение'), findsOneWidget);
      },
    );

    testWidgets(
      'the detail pane has one search field and weak and medium scores are muted',
      (tester) async {
        // title: 'Steins;Gate' vs candidate 'Stein' (5 chars, contains -> base 40,
        // year diff > 2 -> -25 => 15% match).
        final steinsItem = pendingJson({
          'id': 'sg1',
          'title': 'Врата Штейна',
          'romajiTitle': 'Steins;Gate',
          'releaseYear': 2011,
          'author': null,
          'totalCount': null,
          'candidates': [
            {
              'externalId': 'c-low',
              'externalSource': 'anilist',
              'title': 'Stein',
              'type': 'manga',
              'releaseYear': 1995,
            },
            {
              ...candidateJson('anilist', 'c-medium', title: 'Steins'),
              'matchScore': 75,
            },
          ],
        });
        expect(
          scoreCandidate(
            PendingMatchItemDto.fromJson(steinsItem as Map<String, dynamic>),
            ExternalMedia.fromJson(
              (steinsItem['candidates'] as List).first as Map<String, dynamic>,
            ),
          ),
          15,
        );

        setupApi();
        setPending([steinsItem]);
        container
            .read(jobsClientProvider.notifier)
            .setModalTab(JobsModalTab.review);
        await pumpModal(tester);
        await tester.pumpAndSettle();

        // Ровно 1 поле поиска кандидата в правой панели (итого 2 TextField:
        // 1 фильтр в левом списке + 1 поиск кандидата справа).
        expect(find.byType(TextField), findsNWidgets(2));
        expect(find.text('Steins;Gate'), findsOneWidget);
        expect(find.text('RU'), findsOneWidget);
        expect(find.text('EN'), findsOneWidget);

        for (final score in [15, 75]) {
          final scoreFinder = find.text('$score% совпадение');
          expect(scoreFinder, findsOneWidget);
          expect(
            tester.widget<Text>(scoreFinder).style?.color,
            TsundokuTheme.of(tester.element(scoreFinder)).textMuted,
          ); // textMuted
        }
      },
    );

    testWidgets('resolve: POST resolve-match с payload, строка уходит, '
        'тост', (tester) async {
      handler = (options) {
        if (options.path == '/api/external/search') {
          return jsonBody([candidateJson('anilist', 'a1')]);
        }
        if (options.path.contains('/api/media/m1/resolve-match')) {
          expect(options.method, 'POST');
          return jsonBody({
            'id': 'm1',
            'type': 'manga',
            'title': 'Frieren',
            'status': 1,
            'createdAt': '2024-01-01T00:00:00Z',
          });
        }
        return jsonBody(<String, Object?>{});
      };
      setupApi();
      setPending([
        pendingJson({}),
        pendingJson({'id': 'm2', 'title': 'Вторая'}),
      ]);
      container
          .read(jobsClientProvider.notifier)
          .setModalTab(JobsModalTab.review);
      await pumpModal(tester);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Выбрать'));
      await tester.pumpAndSettle();

      expect(
        adapter.seen.any((o) => o.path.contains('/api/media/m1/resolve-match')),
        isTrue,
      );
      // Строка ушла из ревью (dropPendingMatch), осталась вторая.
      expect(container.read(jobsClientProvider).pendingMatches.length, 1);
      // Тост подтверждения — через стор (ToastContainer в тесте не смонтирован).
      final toasts = container.read(toastStoreProvider);
      expect(toasts.any((t) => t.title.isNotEmpty), isTrue);
    });

    testWidgets('keepAll: POST dismiss-all-matches + тост с количеством', (
      tester,
    ) async {
      setupApi();
      setPending([
        pendingJson({}),
        pendingJson({'id': 'm2', 'title': 'Вторая'}),
      ]);
      container
          .read(jobsClientProvider.notifier)
          .setModalTab(JobsModalTab.review);
      await pumpModal(tester);
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('Оставить все'));
      await tester.pumpAndSettle();

      expect(
        adapter.seen.any((o) => o.path.contains('/dismiss-all-matches')),
        isTrue,
      );
      expect(container.read(jobsClientProvider).pendingMatches, isEmpty);
      final toasts = container.read(toastStoreProvider);
      expect(toasts.any((t) => t.title.contains('2')), isTrue); // keptToast(2)
    });

    testWidgets(
      'bulk actions stay available when the queue filter hides all rows',
      (tester) async {
        final weakMatch = pendingJson({
          'candidates': [
            {...candidateJson('anilist', 'a1'), 'matchScore': 84},
          ],
        });
        handler = (options) => switch (options.path) {
          '/api/media/resolve-all-by-priority' => jsonBody({
            'resolvedCount': 0,
            'skippedCount': 1,
          }),
          '/api/media/pending-matches' => jsonBody([weakMatch]),
          _ => jsonBody(<String, Object?>{}),
        };
        setupApi();
        setPending([weakMatch]);
        container
            .read(jobsClientProvider.notifier)
            .setModalTab(JobsModalTab.review);
        await pumpModal(tester, size: const Size(390, 844));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byType(TextField).first,
          'No matching titles',
        );
        await tester.pumpAndSettle();
        expect(find.text('Ничего не найдено'), findsOneWidget);
        expect(
          find.text('Оставить все как есть').hitTestable(),
          findsOneWidget,
        );

        await tester.tap(find.text('Авто-выбор по приоритету'));
        await tester.pumpAndSettle();
        expect(
          adapter.seen.where(
            (request) =>
                request.method == 'POST' &&
                request.path == '/api/media/resolve-all-by-priority',
          ),
          hasLength(1),
        );
        expect(
          container.read(jobsClientProvider).pendingMatches.single.id,
          'm1',
        );
      },
    );

    testWidgets('duplicate-вердикт: intro + merge → POST merge-duplicate', (
      tester,
    ) async {
      setupApi();
      setPending([
        pendingJson({
          'duplicate': {
            'conflictType': 'same_source',
            'existingMediaId': 'm9',
            'existingTitle': 'Фрирен (существующая)',
            'incomingTitle': 'Фрирен',
            'matchPercentage': 68,
            'existingAuthor': 'Yamada',
            'incomingAuthor': 'Yamada',
          },
        }),
      ]);
      container
          .read(jobsClientProvider.notifier)
          .setModalTab(JobsModalTab.review);
      await pumpModal(tester);
      await tester.pumpAndSettle();

      expect(
        find.textContaining('существующая'),
        findsWidgets,
      ); // intro + comparison card
      expect(find.textContaining('68%'), findsWidgets);
      // Merge → POST /api/media/m9/merge-duplicate/m1.
      handler = (options) {
        if (options.path.contains('/merge-duplicate/')) {
          expect(options.method, 'POST');
          return jsonBody({
            'id': 'm9',
            'type': 'manga',
            'title': 'Фрирен',
            'status': 1,
            'createdAt': '2024-01-01T00:00:00Z',
          });
        }
        return jsonBody(<String, Object?>{});
      };
      await tester.tap(find.text('Объединить источники'));
      await tester.pumpAndSettle();

      expect(
        adapter.seen.any(
          (o) => o.path.contains('/api/media/m9/merge-duplicate/m1'),
        ),
        isTrue,
      );
      expect(container.read(jobsClientProvider).pendingMatches, isEmpty);
    });

    testWidgets('hotkeys: S — skip (selection двигается), Delete — '
        'deleteMedia', (tester) async {
      handler = (options) {
        if (options.path == '/api/external/search') {
          return jsonBody([candidateJson('anilist', 'a1')]);
        }
        if (options.method == 'DELETE' &&
            options.path.contains('/api/media/')) {
          return jsonBody(<String, Object?>{});
        }
        return jsonBody(<String, Object?>{});
      };
      setupApi();
      setPending([
        pendingJson({}),
        pendingJson({'id': 'm2', 'title': 'Вторая'}),
      ]);
      container
          .read(jobsClientProvider.notifier)
          .setModalTab(JobsModalTab.review);
      await pumpModal(tester);
      await tester.pumpAndSettle();

      // S: skip → выделение на второй строке.
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await tester.pumpAndSettle();
      expect(find.text('Вторая'), findsWidgets); // в master-list и detail

      // Delete: удалить текущую строку.
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(
        adapter.seen.any(
          (o) => o.method == 'DELETE' && o.path.contains('/api/media/m2'),
        ),
        isTrue,
      );
    });

    testWidgets('превью: Space на «Подробнее» открывает ExternalDetailModal, '
        'кнопка-действие резолвит кандидата', (tester) async {
      handler = (options) {
        if (options.path == '/api/external/search') {
          return jsonBody([candidateJson('anilist', 'a1')]);
        }
        if (options.path == '/api/external/details') {
          return jsonBody({
            'externalId': 'a1',
            'externalSource': 'anilist',
            'title': 'Frieren',
            'type': 'manga',
            'description': 'Подробное описание превью',
          });
        }
        if (options.path.contains('/resolve-match')) {
          return jsonBody({
            'id': 'm1',
            'type': 'manga',
            'title': 'Frieren',
            'status': 1,
            'createdAt': '2024-01-01T00:00:00Z',
          });
        }
        return jsonBody(<String, Object?>{});
      };
      setupApi();
      setPending([pendingJson({})]);
      container
          .read(jobsClientProvider.notifier)
          .setModalTab(JobsModalTab.review);
      await pumpModal(tester);
      await tester.pumpAndSettle();

      Focus.of(tester.element(find.text('Подробнее'))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();

      // ExternalDetailModal отрисован поверх.
      expect(find.byType(ExternalDetailModal), findsOneWidget);
      expect(find.text('Подробное описание превью'), findsOneWidget);

      // Choose из actions превью → resolve + закрытие превью
      // (в карточке кандидата тоже есть «Выбрать» — ищем внутри превью).
      final previewChoose = find.descendant(
        of: find.byType(ExternalDetailModal),
        matching: find.text('Выбрать'),
      );
      await tester.ensureVisible(previewChoose);
      await tester.tap(previewChoose);
      await tester.pumpAndSettle();

      expect(find.byType(ExternalDetailModal), findsNothing);
      expect(
        adapter.seen.any((o) => o.path.contains('/resolve-match')),
        isTrue,
      );
    });
  });
}
