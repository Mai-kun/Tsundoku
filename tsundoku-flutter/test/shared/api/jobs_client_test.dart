import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fake_async/fake_async.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/jobs_client.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';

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

JobProgress job(
  String id, {
  String status = 'Running',
  double progress = 10,
  String? mediaId,
}) {
  return JobProgress.fromJson({
    'jobId': id,
    'mediaId': mediaId,
    'title': 'Sync $id',
    'progressPercent': progress,
    'currentStep': 'Working',
    'status': status,
    'startedAt': '2026-11-21T00:00:00Z',
    'errorMessage': null,
  });
}

ResponseBody jsonBody(Object? json, [int status = 200]) =>
    ResponseBody.fromString(
      jsonEncode(json),
      status,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );

void main() {
  late StubAdapter adapter;
  late TsundokuApi api;
  late ProviderContainer container;
  late JobsClientController client;

  setUp(() {
    adapter = StubAdapter((options) {
      // SSE-стрим: открытый поток без данных (тесты дёргают applyJson прямо).
      if (options.path == '/api/jobs/stream') {
        return ResponseBody.fromBytes(<int>[], 200);
      }
      if (options.path == '/api/jobs') {
        return jsonBody(<Map<String, dynamic>>[], 200);
      }
      return jsonBody(null, 200);
    });
    final dio = Dio()
      ..httpClientAdapter = adapter
      ..options.baseUrl = 'http://127.0.0.1:5150';
    api = TsundokuApi(dio);
    container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(api)],
    );
    addTearDown(container.dispose);
    client = container.read(jobsClientProvider.notifier);
    client.attachApi(api);
  });

  test('applyJson: добавление и замена событий (full state per event)', () {
    client.applyJson(
      jsonEncode({
        'jobId': 'j1',
        'mediaId': 'm1',
        'title': 'Sync j1',
        'progressPercent': 10,
        'currentStep': 'Working',
        'status': 'Running',
        'startedAt': '2026-11-21T00:00:00Z',
        'errorMessage': null,
      }),
    );
    expect(container.read(jobsClientProvider).jobs.length, 1);
    expect(container.read(activeJobsCountProvider), 1);

    // Полное состояние события заменяет запись:
    client.applyJson(
      jsonEncode({
        'jobId': 'j1',
        'mediaId': 'm1',
        'title': 'Sync j1',
        'progressPercent': 55,
        'currentStep': 'Filling',
        'status': 'Running',
        'startedAt': '2026-11-21T00:00:00Z',
        'errorMessage': null,
      }),
    );
    final jobs = container.read(jobsClientProvider).jobs;
    expect(jobs.length, 1);
    expect(jobs.single.progressPercent, 55);
    expect(jobs.single.currentStep, 'Filling');
  });

  test('битый JSON игнорируется (catch в #apply)', () {
    client.applyJson('not json at all');
    expect(container.read(jobsClientProvider).jobs, isEmpty);
  });

  test('jobFor: ищет по mediaId', () {
    client.applyJson(
      jsonEncode({
        'jobId': 'j1',
        'mediaId': 'm-42',
        'title': 'S',
        'progressPercent': 1,
        'currentStep': 'W',
        'status': 'Running',
        'startedAt': '2026-11-21T00:00:00Z',
        'errorMessage': null,
      }),
    );
    expect(client.jobFor('m-42')?.jobId, 'j1');
    expect(client.jobFor('m-other'), isNull);
  });

  test('settled: переход Running→Completed вызывает onJobSettled', () {
    client.applyJson(
      jsonEncode({
        'jobId': 'j1',
        'mediaId': null,
        'title': 'S',
        'progressPercent': 10,
        'currentStep': 'W',
        'status': 'Running',
        'startedAt': '2026-11-21T00:00:00Z',
        'errorMessage': null,
      }),
    );

    final settledJobs = <JobProgress>[];
    final unsubscribe = client.onJobSettled(settledJobs.add);

    client.applyJson(
      jsonEncode({
        'jobId': 'j1',
        'mediaId': null,
        'title': 'S',
        'progressPercent': 100,
        'currentStep': 'Готово',
        'status': 'Completed',
        'startedAt': '2026-11-21T00:00:00Z',
        'errorMessage': null,
      }),
    );
    expect(settledJobs.length, 1);
    expect(settledJobs.single.status, JobStatus.completed);

    // Повторный terminal-ивент не дёргает листенер (wasTerminal = true).
    client.applyJson(
      jsonEncode({
        'jobId': 'j1',
        'mediaId': null,
        'title': 'S',
        'progressPercent': 100,
        'currentStep': 'Готово',
        'status': 'Completed',
        'startedAt': '2026-11-21T00:00:00Z',
        'errorMessage': null,
      }),
    );
    expect(settledJobs.length, 1);

    unsubscribe();
    client.applyJson(
      jsonEncode({
        'jobId': 'j1',
        'mediaId': null,
        'title': 'S',
        'progressPercent': 10,
        'currentStep': 'W',
        'status': 'Running',
        'startedAt': '2026-11-21T00:00:00Z',
        'errorMessage': null,
      }),
    );
    client.applyJson(
      jsonEncode({
        'jobId': 'j1',
        'mediaId': null,
        'title': 'S',
        'progressPercent': 100,
        'currentStep': 'Готово',
        'status': 'Failed',
        'startedAt': '2026-11-21T00:00:00Z',
        'errorMessage': 'x',
      }),
    );
    expect(settledJobs.length, 1, reason: 'после unsubscribe листенер снят');
  });

  test('settledVersion инкрементируется при завершении задачи и очистке activeJobs, поддерживаются несколько подписчиков onJobSettled', () {
    final listenerA = <String>[];
    final listenerB = <String>[];
    final unsubA = client.onJobSettled((j) => listenerA.add(j.jobId));
    final unsubB = client.onJobSettled((j) => listenerB.add(j.jobId));
    addTearDown(unsubA);
    addTearDown(unsubB);

    expect(container.read(jobsClientProvider).settledVersion, 0);

    client.applyJson(
      jsonEncode({
        'jobId': 'j1',
        'mediaId': 'm1',
        'title': 'S1',
        'progressPercent': 10,
        'currentStep': 'W',
        'status': 'Running',
        'startedAt': '2026-11-21T00:00:00Z',
        'errorMessage': null,
      }),
    );
    client.applyJson(
      jsonEncode({
        'jobId': 'j2',
        'mediaId': 'm2',
        'title': 'S2',
        'progressPercent': 20,
        'currentStep': 'W',
        'status': 'Running',
        'startedAt': '2026-11-21T00:00:00Z',
        'errorMessage': null,
      }),
    );
    expect(container.read(jobsClientProvider).settledVersion, 0);

    // Завершается первая (вторая ещё активна) -> settledVersion == 1, оба подписчика вызваны.
    client.applyJson(
      jsonEncode({
        'jobId': 'j1',
        'mediaId': 'm1',
        'title': 'S1',
        'progressPercent': 100,
        'currentStep': 'Готово',
        'status': 'Completed',
        'startedAt': '2026-11-21T00:00:00Z',
        'errorMessage': null,
      }),
    );
    expect(container.read(jobsClientProvider).settledVersion, 1);
    expect(listenerA, ['j1']);
    expect(listenerB, ['j1']);

    // Завершается вторая (activeJobs пуст) -> settledVersion == 2.
    client.applyJson(
      jsonEncode({
        'jobId': 'j2',
        'mediaId': 'm2',
        'title': 'S2',
        'progressPercent': 100,
        'currentStep': 'Готово',
        'status': 'Completed',
        'startedAt': '2026-11-21T00:00:00Z',
        'errorMessage': null,
      }),
    );
    expect(container.read(jobsClientProvider).settledVersion, 2);
    expect(listenerA, ['j1', 'j2']);
    expect(listenerB, ['j1', 'j2']);
  });

  test('eviction: terminal job удаляется через 4s (fakeAsync)', () {
    fakeAsync((async) {
      client.applyJson(
        jsonEncode({
          'jobId': 'j1',
          'mediaId': null,
          'title': 'S',
          'progressPercent': 100,
          'currentStep': 'Готово',
          'status': 'Completed',
          'startedAt': '2026-11-21T00:00:00Z',
          'errorMessage': null,
        }),
      );
      expect(container.read(jobsClientProvider).jobs.length, 1);
      async.elapse(const Duration(milliseconds: 3900));
      expect(container.read(jobsClientProvider).jobs.length, 1);
      async.elapse(const Duration(milliseconds: 200));
      expect(container.read(jobsClientProvider).jobs, isEmpty);
    });
  });

  test(
    'safety: активный job без обновлений 70s → итог неизвестен (fakeAsync)',
    () {
      fakeAsync((async) {
        client.applyJson(
          jsonEncode({
            'jobId': 'j1',
            'mediaId': null,
            'title': 'S',
            'progressPercent': 10,
            'currentStep': 'W',
            'status': 'Running',
            'startedAt': '2026-11-21T00:00:00Z',
            'errorMessage': null,
          }),
        );
        async.elapse(const Duration(milliseconds: 69900));
        expect(
          container.read(jobsClientProvider).jobs.single.status,
          JobStatus.running,
        );
        async.elapse(const Duration(milliseconds: 200));
        final settled = container.read(jobsClientProvider).jobs.single;
        expect(settled.status, JobStatus.unknown);
        expect(settled.currentStep, 'Итог неизвестен. Обновите библиотеку.');
        expect(settled.errorMessage, isNull);
      });
    },
  );

  test('safety таймер отменяется при terminal-событии (fakeAsync)', () {
    fakeAsync((async) {
      client.applyJson(
        jsonEncode({
          'jobId': 'j1',
          'mediaId': null,
          'title': 'S',
          'progressPercent': 10,
          'currentStep': 'W',
          'status': 'Running',
          'startedAt': '2026-11-21T00:00:00Z',
          'errorMessage': null,
        }),
      );
      client.applyJson(
        jsonEncode({
          'jobId': 'j1',
          'mediaId': null,
          'title': 'S',
          'progressPercent': 100,
          'currentStep': 'Готово',
          'status': 'Completed',
          'startedAt': '2026-11-21T00:00:00Z',
          'errorMessage': null,
        }),
      );
      // Прошло больше 70s: safety-таймер снят (не было Failed-события),
      // eviction на 4s уже удалил job из очереди.
      async.elapse(const Duration(seconds: 71));
      expect(container.read(jobsClientProvider).jobs, isEmpty);
    });
  });

  test('dropPendingMatch: удаляет из списка без round trip', () async {
    adapter = StubAdapter((options) {
      if (options.path == '/api/media/pending-matches') {
        return jsonBody([
          {'id': 'pm1', 'title': 'A', 'type': 'manga', 'candidates': []},
          {'id': 'pm2', 'title': 'B', 'type': 'game', 'candidates': []},
        ], 200);
      }
      return ResponseBody.fromBytes(<int>[], 200);
    });
    final dio = Dio()
      ..httpClientAdapter = adapter
      ..options.baseUrl = 'http://127.0.0.1:5150';
    api = TsundokuApi(dio);
    client.attachApi(api);

    try {
      final items = await api.getPendingMatches();
      // ignore: avoid_print
      print('DIAG direct items=${items.length}');
    } catch (e) {
      // ignore: avoid_print
      print('DIAG direct error=$e');
    }
    await client.refreshPendingMatches();
    // ignore: avoid_print
    print(
      'DIAG state=${container.read(jobsClientProvider).pendingMatches.length} seq-errors swallowed',
    );
    expect(container.read(pendingMatchesCountProvider), 2);

    client.dropPendingMatch('pm1');
    final pending = container.read(jobsClientProvider).pendingMatches;
    expect(pending.length, 1);
    expect(pending.single.id, 'pm2');
  });

  test(
    'Clarification counts franchise suggestions alongside metadata matches',
    () async {
      var pending = true;
      adapter = StubAdapter((options) {
        if (options.path == '/api/franchises/suggestions') {
          return jsonBody({
            'suggestions': [
              if (pending)
                {
                  'id': 'group-review',
                  'mediaType': 'book',
                  'memberItemIds': ['book-1', 'book-2'],
                  'memberTitles': ['Volume 1', 'Volume 2'],
                  'matchConfidence': 95,
                  'evidenceSummary': 'Matching series',
                },
            ],
          });
        }
        if (options.path ==
            '/api/franchises/suggestions/group-review/dismiss') {
          pending = false;
          return ResponseBody.fromBytes([], 204);
        }
        if (options.path == '/api/media/pending-matches') {
          return jsonBody([
            {
              'id': 'metadata-review',
              'title': 'A',
              'type': 'manga',
              'candidates': [],
            },
          ]);
        }
        return ResponseBody.fromBytes([], 404);
      });
      final dio = Dio()
        ..httpClientAdapter = adapter
        ..options.baseUrl = 'http://127.0.0.1:5150';
      client.attachApi(TsundokuApi(dio));

      await client.refreshPendingMatches();
      expect(container.read(clarificationCountProvider), 2);
      expect(
        container
            .read(jobsClientProvider)
            .franchiseSuggestions
            .single
            .memberTitles,
        ['Volume 1', 'Volume 2'],
      );
      await client.resolveFranchiseSuggestion('group-review', accept: false);
      expect(container.read(clarificationCountProvider), 1);
      expect(container.read(pendingMatchesCountProvider), 1);
    },
  );

  test('refreshPendingMatches: stale-ответ не перезаписывает свежий', () async {
    var calls = 0;
    adapter = StubAdapter((options) {
      if (options.path == '/api/media/pending-matches') {
        calls += 1;
        final n = calls;
        return jsonBody([
          {'id': 'pm-$n', 'title': 'T$n', 'type': 'manga', 'candidates': []},
        ], 200);
      }
      return ResponseBody.fromBytes(<int>[], 200);
    });
    final dio = Dio()
      ..httpClientAdapter = adapter
      ..options.baseUrl = 'http://127.0.0.1:5150';
    api = TsundokuApi(dio);
    client.attachApi(api);

    // Последовательность: первый запрос «висит», второй завершился раньше
    // (stale guard по sequence).
    final first = client.refreshPendingMatches();
    await client.refreshPendingMatches();
    expect(container.read(jobsClientProvider).pendingMatches.single.id, 'pm-2');
    await first;
    expect(
      container.read(jobsClientProvider).pendingMatches.single.id,
      'pm-2',
      reason: 'stale первый ответ (pm-1) не должен выиграть',
    );
  });

  test(
    'syncJobs: локальный активный job без серверного аналога → итог неизвестен',
    () async {
      adapter = StubAdapter((options) {
        if (options.path == '/api/jobs') {
          return jsonBody(<Map<String, dynamic>>[], 200);
        }
        return ResponseBody.fromBytes(<int>[], 200);
      });
      final dio = Dio()
        ..httpClientAdapter = adapter
        ..options.baseUrl = 'http://127.0.0.1:5150';
      api = TsundokuApi(dio);
      client.attachApi(api);

      client.applyJson(
        jsonEncode({
          'jobId': 'j1',
          'mediaId': null,
          'title': 'S',
          'progressPercent': 40,
          'currentStep': 'W',
          'status': 'Running',
          'startedAt': '2026-11-21T00:00:00Z',
          'errorMessage': null,
        }),
      );
      await client.syncJobs();
      final settled = container.read(jobsClientProvider).jobs.single;
      expect(settled.status, JobStatus.unknown);
      expect(settled.progressPercent, 40);
      expect(settled.currentStep, 'Итог неизвестен. Обновите библиотеку.');
    },
  );

  test('syncJobs: рассинхрон статуса/прогресса → серверная версия', () async {
    adapter = StubAdapter((options) {
      if (options.path == '/api/jobs') {
        return jsonBody([
          {
            'jobId': 'j1',
            'mediaId': null,
            'title': 'S',
            'progressPercent': 90,
            'currentStep': 'Final',
            'status': 'Running',
            'startedAt': '2026-11-21T00:00:00Z',
            'errorMessage': null,
          },
        ], 200);
      }
      return ResponseBody.fromBytes(<int>[], 200);
    });
    final dio = Dio()
      ..httpClientAdapter = adapter
      ..options.baseUrl = 'http://127.0.0.1:5150';
    api = TsundokuApi(dio);
    client.attachApi(api);

    client.applyJson(
      jsonEncode({
        'jobId': 'j1',
        'mediaId': null,
        'title': 'S',
        'progressPercent': 40,
        'currentStep': 'W',
        'status': 'Running',
        'startedAt': '2026-11-21T00:00:00Z',
        'errorMessage': null,
      }),
    );
    await client.syncJobs();
    expect(container.read(jobsClientProvider).jobs.single.progressPercent, 90);
  });

  test('retry requires fresh active status after cancel failure', () async {
    var cancelCalls = 0;
    final oldPoll = Completer<ResponseBody>();
    final started = Completer<void>();
    adapter = StubAdapter((options) {
      if (options.path == '/api/jobs/j1/cancel') {
        cancelCalls += 1;
        return jsonBody(null, cancelCalls == 1 ? 500 : 204);
      }
      if (options.path == '/api/jobs') {
        if (!started.isCompleted) {
          started.complete();
          return oldPoll.future;
        }
        return jsonBody(null, 503);
      }
      return ResponseBody.fromBytes(<int>[], 200);
    });
    final dio = Dio()
      ..httpClientAdapter = adapter
      ..options.baseUrl = 'http://127.0.0.1:5150';
    api = TsundokuApi(dio);
    client.attachApi(api);

    JobsState current() => container.read(jobsClientProvider);
    final active = job('j1').toJson();
    client.applyJson(jsonEncode(active));
    final before = client.syncJobs();
    await started.future;
    final request = client.cancel('j1');
    expect(current().cancellations['j1']?.stage, JobCancelStage.sending);
    await client.cancel('j1');
    await request;
    oldPoll.complete(jsonBody([active]));
    await before;
    expect(current().cancellations['j1']?.stage, JobCancelStage.unverified);
    expect(current().cancellations['j1']?.status, 500);
    await client.cancel('j1');
    expect(cancelCalls, 1);
    client.applyJson(jsonEncode(active));
    expect(current().cancellations['j1']?.stage, JobCancelStage.retryable);
    await client.cancel('j1');
    await client.cancel('j1');
    expect(cancelCalls, 2);
    expect(current().cancellations['j1']?.stage, JobCancelStage.requested);
    expect(current().jobs.single.status, JobStatus.running);
    client.applyJson(jsonEncode(job('j1', status: 'Cancelled').toJson()));
    expect(current().cancellations, isEmpty);
    expect(current().jobs.single.status, JobStatus.cancelled);
  });

  test('a late cancel cannot override completion or a reset', () async {
    for (final reset in [false, true]) {
      final response = Completer<ResponseBody>();
      api.dio.httpClientAdapter = StubAdapter(
        (options) => options.method == 'POST' ? response.future : jsonBody([]),
      );
      final id = reset ? 'reset' : 'complete';
      final active = jsonEncode(job(id).toJson());
      client.applyJson(active);
      final request = client.cancel(id);
      if (reset) {
        client.reset();
        client.applyJson(active);
      } else {
        client.applyJson(jsonEncode(job(id, status: 'Completed').toJson()));
      }
      response.complete(jsonBody(null, 404));
      await request;
      final state = container.read(jobsClientProvider);
      expect(state.cancellations, isEmpty);
      expect(
        state.jobs.single.status,
        reset ? JobStatus.running : JobStatus.completed,
      );
    }
  });

  test('lost cancel response and missing job keep outcome unknown', () async {
    api.dio.httpClientAdapter = StubAdapter((options) {
      if (options.method == 'POST') {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        );
      }
      return jsonBody([]);
    });
    client.applyJson(jsonEncode(job('j1').toJson()));
    await client.cancel('j1');
    final state = container.read(jobsClientProvider);
    expect(state.jobs.single.status, JobStatus.unknown);
    expect(state.cancellations, isEmpty);
  });

  test(
    'openModal/closeModal: стейт модалки + таб (решение #10: без history)',
    () async {
      client.openModal(JobsModalTab.review);
      expect(container.read(jobsClientProvider).isModalOpen, isTrue);
      expect(container.read(jobsClientProvider).modalTab, JobsModalTab.review);
      client.closeModal();
      expect(container.read(jobsClientProvider).isModalOpen, isFalse);
    },
  );

  test('throttle: non-force refresh внутри 5s не ходит в сеть (fakeAsync)', () {
    fakeAsync((async) {
      var pendingCalls = 0;
      adapter = StubAdapter((options) {
        if (options.path == '/api/media/pending-matches') {
          pendingCalls += 1;
          return jsonBody(<Map<String, dynamic>>[], 200);
        }
        return ResponseBody.fromBytes(<int>[], 200);
      });
      final dio = Dio()
        ..httpClientAdapter = adapter
        ..options.baseUrl = 'http://127.0.0.1:5150';
      api = TsundokuApi(dio);
      client.attachApi(api);

      // Явный первичный refresh (как connect() в исходнике): фиксирует
      // _pendingRefreshedAt на fake-времени.
      client.refreshPendingMatches();
      for (var i = 0; i < 20; i++) {
        async.flushMicrotasks();
        async.elapse(const Duration(milliseconds: 1));
      }
      // ignore: avoid_print
      print(
        'DIAG THROTTLE pendingCalls=$pendingCalls seen=${adapter.seen.map((o) => o.method + o.path).toList()}',
      );
      client.applyJson(
        jsonEncode({
          'jobId': 'j1',
          'mediaId': null,
          'title': 'S',
          'progressPercent': 10,
          'currentStep': 'W',
          'status': 'Running',
          'startedAt': '2026-11-21T00:00:00Z',
          'errorMessage': null,
        }),
      );
      // Первое событие → refresh throttle-нут (только что refreshing).
      // Второе событие — сразу же → throttled, в сеть не ходит.
      client.applyJson(
        jsonEncode({
          'jobId': 'j1',
          'mediaId': null,
          'title': 'S',
          'progressPercent': 20,
          'currentStep': 'W',
          'status': 'Running',
          'startedAt': '2026-11-21T00:00:00Z',
          'errorMessage': null,
        }),
      );
      async.flushMicrotasks();
      expect(pendingCalls, 1);
    });
  });

  test('connect задаёт receiveTimeout = Duration.zero для /api/jobs/stream и загружает pendingMatches', () async {
    adapter = StubAdapter((options) {
      if (options.path == '/api/jobs/stream') {
        return ResponseBody.fromBytes(<int>[], 200);
      }
      if (options.path == '/api/jobs') {
        return jsonBody(<Map<String, dynamic>>[], 200);
      }
      if (options.path == '/api/media/pending-matches') {
        return jsonBody([
          {
            'id': 'm-pending-1',
            'title': 'Ambiguous Title',
            'type': 'manga',
            'syncStatus': 'NeedsReview',
            'pendingMatches': <dynamic>[],
          },
        ], 200);
      }
      return jsonBody(null, 200);
    });
    final dio = Dio()
      ..httpClientAdapter = adapter
      ..options.baseUrl = 'http://127.0.0.1:5150';
    api = TsundokuApi(dio);
    client.attachApi(api);

    client.connect();
    client.connect();
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final streamReq = adapter.seen
        .where((o) => o.path == '/api/jobs/stream')
        .single;
    expect(streamReq.receiveTimeout, Duration.zero);
    expect(container.read(pendingMatchesCountProvider), 1);
  });

  test('syncJobs подхватывает активные задачи с сервера и progressVersion растёт по ходу прогресса', () async {
    adapter = StubAdapter((options) {
      if (options.path == '/api/jobs') {
        return jsonBody([
          {
            'jobId': 'batch-1',
            'mediaId': null,
            'title': 'Обогащение импорта',
            'progressPercent': 25,
            'currentStep': '[1/4] Title 1',
            'status': 'Running',
            'startedAt': '2026-11-21T00:00:00Z',
            'errorMessage': null,
          },
        ], 200);
      }
      return jsonBody(<Map<String, dynamic>>[], 200);
    });
    final dio = Dio()
      ..httpClientAdapter = adapter
      ..options.baseUrl = 'http://127.0.0.1:5150';
    api = TsundokuApi(dio);
    client.attachApi(api);

    expect(container.read(jobsClientProvider).progressVersion, 0);
    await client.syncJobs();

    final state = container.read(jobsClientProvider);
    expect(state.jobs.length, 1);
    expect(state.jobs.single.jobId, 'batch-1');
    expect(state.progressVersion, 1);
  });

  test(
    'late poll cannot regress SSE progress or settle newly observed work',
    () async {
      final pending = Completer<ResponseBody>();
      api.dio.httpClientAdapter = StubAdapter(
        (options) =>
            options.path == '/api/jobs' ? pending.future : jsonBody([]),
      );
      client.applyJson(jsonEncode(job('a').toJson()));
      final poll = client.syncJobs();
      client.applyJson(jsonEncode(job('a', progress: 90).toJson()));
      client.applyJson(jsonEncode(job('b').toJson()));
      pending.complete(jsonBody([job('a', progress: 15).toJson()]));
      await poll;
      final jobs = container.read(jobsClientProvider).jobs;
      expect(jobs.first.progressPercent, 90);
      expect(jobs.last.status, JobStatus.running);
    },
  );

  test('overlapping polls, late stream snapshot and a disconnected session cannot revive cancellation', () async {
    final first = Completer<ResponseBody>();
    final sent = Completer<void>();
    api.dio.httpClientAdapter = StubAdapter((options) {
      if (options.path != '/api/jobs') return jsonBody([]);
      if (sent.isCompleted) {
        return jsonBody([job('a', status: 'Cancelled').toJson()]);
      }
      sent.complete();
      return first.future;
    });
    client.applyJson(jsonEncode(job('a').toJson()));
    final slow = client.syncJobs();
    await sent.future;
    await client.syncJobs();
    first.complete(jsonBody([job('a', progress: 90).toJson()]));
    await slow;
    client.applyJson(jsonEncode(job('a').toJson()));
    expect(
      container.read(jobsClientProvider).jobs.single.status,
      JobStatus.cancelled,
    );
    final old = client.syncJobs();
    client.reset();
    await old;
    expect(container.read(jobsClientProvider).jobs, isEmpty);
  });

  StreamController<Uint8List> connectStream(List<JobProgress> snapshot) {
    final stream = StreamController<Uint8List>();
    adapter = StubAdapter((options) {
      switch (options.path) {
        case '/api/jobs/stream':
          return ResponseBody(stream.stream, 200);
        case '/api/jobs':
          return jsonBody(snapshot.map((job) => job.toJson()).toList());
        case '/api/franchises/suggestions':
          return jsonBody({'suggestions': []});
        default:
          return jsonBody([]);
      }
    });
    api.dio.httpClientAdapter = adapter;
    client.connect();
    return stream;
  }

  test('a broken idle stream reconnects once and stops on disconnect', () {
    fakeAsync((clock) {
      final stream = connectStream([]);
      clock.elapse(Duration.zero);
      expect(stream.hasListener, isTrue);
      final replacement = StreamController<Uint8List>();
      api.dio.httpClientAdapter = StubAdapter((options) {
        if (options.path == '/api/jobs/stream') {
          return ResponseBody(replacement.stream, 200);
        }
        return jsonBody([]);
      });
      unawaited(stream.close());
      clock.elapse(sseReconnectDelay);
      expect(replacement.hasListener, isTrue);
      client.disconnect();
      clock.elapse(sseReconnectDelay);
      expect(replacement.hasListener, isFalse);
      unawaited(replacement.close());
    });
  });

  test('reset cancels a pending SSE request without reopening it', () {
    fakeAsync((clock) {
      final headers = Completer<ResponseBody>();
      adapter = StubAdapter((options) {
        if (options.path == '/api/jobs/stream') return headers.future;
        return jsonBody([]);
      });
      api.dio.httpClientAdapter = adapter;
      client.connect();
      clock.elapse(Duration.zero);
      final streams = adapter.seen.where((o) => o.path == '/api/jobs/stream');
      final token = streams.single.cancelToken!;
      expect(token.isCancelled, isFalse);
      client.reset();
      expect(token.isCancelled, isTrue);
      headers.complete(ResponseBody.fromBytes([], 200));
      clock.elapse(sseReconnectDelay);
      expect(streams, hasLength(1));
    });
  });

  int snapshotRequests() =>
      adapter.seen.where((request) => request.path == '/api/jobs').length;

  test('queued acknowledgement observes a fast finish exactly once', () {
    fakeAsync((clock) {
      final stream = connectStream([job('fast', status: 'Completed')]);
      clock.elapse(Duration.zero);
      final settled = <JobProgress>[];
      client.onJobSettled(settled.add);
      final queued = job('fast', status: 'Queued');
      client.observeQueuedJob(queued);
      expect(client.activeCount, 1);
      clock.elapse(Duration.zero);
      expect(settled.single.status, JobStatus.completed);
      client.observeQueuedJob(queued);
      expect(client.activeCount, 0);
      clock.elapse(const Duration(minutes: 1));
      expect(settled, hasLength(1));
      expect(clock.periodicTimerCount, 0);
      client.disconnect();
      unawaited(stream.close());
    });
  });

  test('idle SSE has no periodic ticks and resumes checks on work', () {
    fakeAsync((clock) {
      final snapshot = <JobProgress>[];
      final stream = connectStream(snapshot);
      clock.elapse(const Duration(minutes: 1));
      expect(stream.hasListener, isTrue);
      expect(snapshotRequests(), 1);
      expect([
        for (final timer in clock.pendingTimers)
          if (timer.isPeriodic) timer.tick,
      ], isEmpty);

      void emit(JobProgress item) {
        stream.add(utf8.encode('data: ${jsonEncode(item.toJson())}\n\n'));
        clock.elapse(Duration.zero);
      }

      snapshot.addAll([job('a'), job('b')]);
      for (final item in snapshot) {
        emit(item);
      }
      expect(client.activeCount, 2);
      expect(clock.periodicTimerCount, 1);
      clock.elapse(syncInterval);
      expect(snapshotRequests(), 2);

      emit(job('a', status: 'Completed'));
      expect(clock.periodicTimerCount, 1);
      emit(job('b', status: 'Cancelled'));
      expect(clock.periodicTimerCount, 0);
      clock.elapse(const Duration(minutes: 1));
      expect(snapshotRequests(), 2);
      expect(stream.hasListener, isTrue);

      // Even if a slow tick fails, the next one reconciles a missed event.
      snapshot.clear();
      emit(job('c'));
      final healthy = adapter;
      api.dio.httpClientAdapter = StubAdapter((_) => jsonBody(null, 503));
      clock.elapse(syncInterval);
      expect(client.activeCount, 1);
      expect(clock.periodicTimerCount, 1);
      api.dio.httpClientAdapter = healthy;
      clock.elapse(syncInterval);
      expect(snapshotRequests(), 3);
      expect(client.activeCount, 0);
      expect(clock.periodicTimerCount, 0);
      client.disconnect();
      clock.elapse(Duration.zero);
      expect(stream.hasListener, isFalse);
      unawaited(stream.close());
    });
  });

  test('fast polling replaces slow reconciliation until its final check', () {
    fakeAsync((clock) {
      final snapshot = [job('a')];
      final stream = connectStream(snapshot);
      clock.elapse(Duration.zero);
      expect(client.activeCount, 1);
      expect(clock.periodicTimerCount, 1);

      client.startActivePolling();
      clock.elapse(Duration.zero);
      final initial = snapshotRequests();
      clock.elapse(const Duration(minutes: 1));
      expect(snapshotRequests() - initial, 30);
      expect(clock.periodicTimerCount, 1);
      expect(client.activeCount, 1);
      snapshot.clear();
      clock.elapse(activePollInterval);
      expect(clock.periodicTimerCount, 0);

      // A new job found on the one-shot final check needs slow polling.
      snapshot.add(job('b', status: 'Queued'));
      clock.elapse(const Duration(seconds: 1));
      expect(client.activeJobs.single.jobId, 'b');
      expect(clock.periodicTimerCount, 1);
      final beforeSlow = snapshotRequests();
      clock.elapse(syncInterval);
      expect(snapshotRequests(), beforeSlow + 1);
      client.reset();
      clock.elapse(syncInterval);
      expect(snapshotRequests(), beforeSlow + 1);
      expect(clock.periodicTimerCount, 0);
      expect(stream.hasListener, isFalse);
      unawaited(stream.close());
    });
  });

  List<Completer<ResponseBody>> blockSnapshots() {
    final requests = <Completer<ResponseBody>>[];
    api.dio.httpClientAdapter = StubAdapter((options) {
      if (options.path == '/api/franchises/suggestions') {
        return jsonBody({'suggestions': []});
      }
      if (options.path != '/api/jobs') return jsonBody([]);
      final gate = Completer<ResponseBody>();
      requests.add(gate);
      return gate.future;
    });
    return requests;
  }

  test(
    'F16b lost terminal event reconciles once without inventing success',
    () {
      fakeAsync((clock) {
        final requests = blockSnapshots();
        final settled = <JobProgress>[];
        client.onJobSettled(settled.add);
        client.applyJson(jsonEncode(job('import', progress: 40).toJson()));

        void reply(ResponseBody body) {
          unawaited(client.syncJobs());
          clock.elapse(Duration.zero);
          requests.last.complete(body);
          clock.elapse(Duration.zero);
        }

        // A transport failure is not an authoritative empty queue.
        reply(jsonBody(null, 503));
        expect(client.activeCount, 1);
        expect(settled, isEmpty);
        clock.elapse(syncInterval);
        // The result expired during the disconnect, or the server restarted.
        reply(jsonBody([]));
        expect(client.activeCount, 0);
        expect(settled.single.status, JobStatus.unknown);
        expect(settled.single.progressPercent, 40);
        expect(container.read(jobsClientProvider).settledVersion, 1);
        reply(jsonBody([]));
        expect(settled, hasLength(1));

        // A delayed outcome supersedes uncertainty without a second reload.
        client.applyJson(
          jsonEncode(job('import', status: 'Cancelled').toJson()),
        );
        expect(
          container.read(jobsClientProvider).jobs.single.status,
          JobStatus.cancelled,
        );
        expect(settled, hasLength(1));
        clock.elapse(completedTtl);
        expect(container.read(jobsClientProvider).jobs, isEmpty);
        expect(clock.periodicTimerCount, 0);
      });
    },
  );

  test('F16b late completion refreshes once after a timeout before commit', () {
    fakeAsync((clock) {
      final settled = <JobStatus>[];
      client.onJobSettled((entry) => settled.add(entry.status));
      int pendingReads() => adapter.seen
          .where((request) => request.path == '/api/media/pending-matches')
          .length;
      client.applyJson(jsonEncode(job('import', progress: 40).toJson()));
      clock.elapse(activeJobTimeout);
      expect(settled, [JobStatus.unknown]);
      expect(container.read(jobsClientProvider).settledVersion, 1);
      final beforeCommit = pendingReads();

      // The write happens after the local timeout, before the unknown
      // row expires. SSE reconnect then replays the same terminal result.
      final done = jsonEncode(job('import', status: 'Completed').toJson());
      client.applyJson(done);
      client.applyJson(done);
      clock.elapse(Duration.zero);
      expect(settled, [JobStatus.unknown, JobStatus.completed]);
      expect(container.read(jobsClientProvider).settledVersion, 2);
      expect(pendingReads(), beforeCommit + 1);
      clock.elapse(completedTtl);
      expect(container.read(jobsClientProvider).jobs, isEmpty);
      expect(clock.periodicTimerCount, 0);
    });
  });

  test('F16b an in-flight poll can resume a timed-out job', () {
    fakeAsync((clock) {
      final requests = blockSnapshots();
      client.applyJson(jsonEncode(job('lost').toJson()));
      clock.elapse(activeJobTimeout - const Duration(seconds: 1));
      unawaited(client.syncJobs());
      clock.elapse(const Duration(seconds: 1));
      final result = container.read(jobsClientProvider).jobs.single;
      expect(result.status, JobStatus.unknown);
      expect(result.errorMessage, isNull);
      expect(client.activeCount, 0);

      requests.single.complete(jsonBody([job('lost', progress: 50).toJson()]));
      clock.elapse(completedTtl);
      expect(client.activeJobs.single.progressPercent, 50);
      client.applyJson(jsonEncode(job('lost', status: 'Failed').toJson()));
      expect(
        container.read(jobsClientProvider).jobs.single.status,
        JobStatus.failed,
      );
      clock.elapse(completedTtl);
      expect(container.read(jobsClientProvider).jobs, isEmpty);
    });
  });

  test('F16b a confirmed outcome survives missing and stale snapshots', () {
    fakeAsync((clock) {
      final requests = blockSnapshots();
      client.applyJson(jsonEncode(job('done', status: 'Completed').toJson()));
      for (final snapshot in [
        [],
        [job('done').toJson()],
        [job('done', status: 'Cancelled').toJson()],
      ]) {
        unawaited(client.syncJobs());
        clock.elapse(Duration.zero);
        requests.last.complete(jsonBody(snapshot));
        clock.elapse(Duration.zero);
        expect(
          container.read(jobsClientProvider).jobs.single.status,
          JobStatus.completed,
        );
      }
      clock.elapse(completedTtl);
      expect(container.read(jobsClientProvider).jobs, isEmpty);
    });
  });

  test('sustained overlapping successful polls keep a quiet job alive', () {
    fakeAsync((clock) {
      final requests = blockSnapshots();
      final running = job('slow');
      client.applyJson(jsonEncode(running.toJson()));
      client.startActivePolling();
      // Each request succeeds in three seconds. The next one has already
      // started by the time we release its predecessor.
      clock.elapse(const Duration(seconds: 3));
      for (var i = 0; i < 35; i++) {
        expect(requests, hasLength(i + 2));
        requests[i].complete(jsonBody([running.toJson()]));
        clock.elapse(Duration.zero);
        if (i < 34) clock.elapse(activePollInterval);
      }
      requests.last.complete(jsonBody([running.toJson()]));
      clock.elapse(Duration.zero);

      expect(clock.elapsed, greaterThan(activeJobTimeout));
      expect(
        container.read(jobsClientProvider).jobs.single.status,
        JobStatus.running,
        reason: 'All ${requests.length} snapshots succeeded during quiet SSE',
      );
      client.disconnect();
    });
  });

  test('ordered overlapping polls can advance then settle the same job', () {
    fakeAsync((clock) {
      final requests = blockSnapshots();
      client.applyJson(jsonEncode(job('a').toJson()));
      unawaited(client.syncJobs());
      unawaited(client.syncJobs());
      clock.elapse(Duration.zero);

      requests.first.complete(jsonBody([job('a', progress: 50).toJson()]));
      clock.elapse(Duration.zero);
      expect(client.activeJobs.single.progressPercent, 50);

      requests.last.complete(
        jsonBody([job('a', status: 'Completed').toJson()]),
      );
      clock.elapse(Duration.zero);
      expect(
        container.read(jobsClientProvider).jobs.single.status,
        JobStatus.completed,
      );
    });
  });

  test('a failed poll does not supersede a success or prevent retry', () {
    fakeAsync((clock) {
      final requests = blockSnapshots();
      unawaited(client.syncJobs());
      unawaited(client.syncJobs());
      clock.elapse(Duration.zero);
      requests.last.complete(jsonBody(null, 500));
      clock.elapse(Duration.zero);
      requests.first.complete(jsonBody([job('a').toJson()]));
      clock.elapse(Duration.zero);
      expect(client.activeJobs.single.jobId, 'a');

      unawaited(client.syncJobs());
      clock.elapse(Duration.zero);
      requests.last.complete(jsonBody([job('a', progress: 75).toJson()]));
      clock.elapse(Duration.zero);
      expect(client.activeJobs.single.progressPercent, 75);
    });
  });

  test('a previous profile cannot publish jobs after reset', () {
    fakeAsync((clock) {
      final requests = blockSnapshots();
      unawaited(client.syncJobs());
      clock.elapse(Duration.zero);
      client.reset();
      unawaited(client.syncJobs());
      clock.elapse(Duration.zero);

      requests.first.complete(jsonBody([job('old').toJson()]));
      clock.elapse(Duration.zero);
      expect(client.activeJobs, isEmpty);
      requests.last.complete(jsonBody([job('new').toJson()]));
      clock.elapse(Duration.zero);
      expect(client.activeJobs.single.jobId, 'new');
    });
  });

  test('a rejected queued SSE event cannot hide a valid poll', () {
    fakeAsync((clock) {
      final requests = blockSnapshots();
      client.applyJson(jsonEncode(job('a').toJson()));
      unawaited(client.syncJobs());
      clock.elapse(Duration.zero);
      client.applyJson(jsonEncode(job('a', status: 'Queued').toJson()));
      requests.single.complete(jsonBody([job('a', progress: 80).toJson()]));
      clock.elapse(Duration.zero);
      expect(client.activeJobs.single.progressPercent, 80);
    });
  });

  test('polling cannot revive an SSE job after terminal eviction', () {
    fakeAsync((clock) {
      final requests = blockSnapshots();
      unawaited(client.syncJobs());
      clock.elapse(Duration.zero);
      client.applyJson(jsonEncode(job('a').toJson()));
      client.applyJson(jsonEncode(job('a', status: 'Cancelled').toJson()));
      unawaited(client.syncJobs());
      clock.elapse(completedTtl);
      expect(requests, hasLength(2));
      expect(container.read(jobsClientProvider).jobs, isEmpty);

      for (final request in requests) {
        request.complete(jsonBody([job('a').toJson()]));
        clock.elapse(Duration.zero);
        expect(container.read(jobsClientProvider).jobs, isEmpty);
      }
    });
  });

  test('a cancelled timer cannot stop a replacement polling cycle', () {
    fakeAsync((clock) {
      final requests = blockSnapshots();
      client.startActivePolling();
      clock.elapse(activePollInterval);
      client.startActivePolling();
      clock.elapse(Duration.zero);

      // The old timer had already started a request before cancellation.
      requests[1].complete(jsonBody([]));
      clock.elapse(const Duration(seconds: 1));
      expect(requests, hasLength(3), reason: 'No old final check');
      requests[2].complete(jsonBody([job('new').toJson()]));
      clock.elapse(const Duration(seconds: 1));
      expect(requests, hasLength(4), reason: 'New timer is still active');

      client.disconnect();
      requests.first.complete(jsonBody([]));
      requests.last.complete(jsonBody([]));
      clock.elapse(syncInterval);
      expect(client.activeJobs.single.jobId, 'new');
      expect(requests, hasLength(4));
    });
  });

  test('active polling ends after the terminal snapshot and final check', () {
    fakeAsync((clock) {
      final requests = blockSnapshots();
      client.applyJson(jsonEncode(job('a').toJson()));
      client.startActivePolling();
      clock.elapse(activePollInterval);
      expect(requests, hasLength(2));
      requests.last.complete(
        jsonBody([job('a', status: 'Cancelled').toJson()]),
      );
      clock.elapse(const Duration(seconds: 1));
      expect(requests, hasLength(3));
      requests.last.complete(jsonBody([]));
      clock.elapse(completedTtl);
      requests.first.complete(jsonBody([job('a').toJson()]));
      clock.elapse(syncInterval);
      expect(container.read(jobsClientProvider).jobs, isEmpty);
      expect(requests, hasLength(3));
    });
  });

  test(
    'successful polls of unchanged queued work refresh the safety timeout',
    () {
      fakeAsync((async) {
        final queued = job('a', status: 'Queued');
        api.dio.httpClientAdapter = StubAdapter(
          (options) => options.path == '/api/jobs'
              ? jsonBody([queued.toJson()])
              : jsonBody([]),
        );
        client.applyJson(jsonEncode(queued.toJson()));
        async.elapse(const Duration(seconds: 60));
        unawaited(client.syncJobs());
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 20));
        expect(
          container.read(jobsClientProvider).jobs.single.status,
          JobStatus.queued,
        );
        client.disconnect();
      });
    },
  );
}
