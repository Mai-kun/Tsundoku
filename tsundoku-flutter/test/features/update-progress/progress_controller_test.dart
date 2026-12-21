import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsundoku_flutter/entities/media/model/series_step.dart';
import 'package:tsundoku_flutter/features/change-status/status_controller.dart';
import 'package:tsundoku_flutter/features/drop-reason/drop_reason_prompt.dart';
import 'package:tsundoku_flutter/features/prefetch-details/media_detail_prefetch.dart';
import 'package:tsundoku_flutter/features/update-progress/optimistic_progress.dart';
import 'package:tsundoku_flutter/features/update-progress/progress_controller.dart';
import 'package:tsundoku_flutter/features/update-progress/series_progress_controller.dart';
import 'package:tsundoku_flutter/features/update-progress/status_promotion_toast.dart';
import 'package:tsundoku_flutter/shared/api/api.dart';
import 'package:tsundoku_flutter/shared/api/server_session.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';
import 'package:tsundoku_flutter/shared/types/models.dart';
import 'package:tsundoku_flutter/shared/ui/confirm_dialog.dart';
import 'package:tsundoku_flutter/shared/utils/progress_debounce.dart';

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

MediaItem book({int currentPage = 0, int totalPages = 100}) {
  return MediaItem.fromJson({
    'id': 'm1',
    'type': 'book',
    'title': 'T',
    'status': 0,
    'createdAt': '2026-11-21T00:00:00Z',
    'currentPage': currentPage,
    'totalPages': totalPages,
  });
}

/// Keep the real debounce timer and wait for the write or controller callback.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const debounceDelay = Duration(milliseconds: 50);

  late StubAdapter adapter;
  late TsundokuApi api;
  late ProviderContainer container;
  late Completer<void> promotedStatus;
  late Completer<void> restoredStatus;
  final sentPayloads = <Map<String, dynamic>>[];

  setUp(() {
    sentPayloads.clear();
    promotedStatus = Completer<void>();
    restoredStatus = Completer<void>();
    adapter = StubAdapter((options) {
      if (options.method == 'PUT' && options.path.endsWith('/progress')) {
        sentPayloads.add({
          'path': options.path,
          'currentProgress': options.data['currentProgress'],
        });
        return jsonBody(null, 200);
      }
      if (options.method == 'PUT' && options.path.endsWith('/status')) {
        sentPayloads.add({
          'path': options.path,
          'status': options.data['status'],
        });
        if (options.data['status'] == 0 && !restoredStatus.isCompleted) {
          restoredStatus.complete();
        }
        if (options.data['status'] == 1 && !promotedStatus.isCompleted) {
          promotedStatus.complete();
        }
        return jsonBody(null, 200);
      }
      return jsonBody(null);
    });
    final dio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
    dio.httpClientAdapter = adapter;
    api = TsundokuApi(dio);
    container = ProviderContainer(
      overrides: [apiClientProvider.overrideWithValue(api)],
    );
    addTearDown(container.dispose);
  });

  group('F05d cycle ownership', () {
    MediaItem cycle(String token, {int page = 0}) => MediaItem.fromJson({
      ...book(currentPage: page).toJson(),
      'cycleToken': token,
      'cycleOrdinal': 2,
    });

    CardProgressState stepper(
      MediaItem Function() current,
      List<StatusPromotionToastSpec> toasts,
    ) => CardProgressState(
      CardProgressOptions(
        getItem: current,
        getOnProgress: () => (id, value) async {
          fail('Token-bound writes cannot use the legacy callback');
        },
        getOnProgressCommitted: () => () {},
        showPromotionToast: toasts.add,
        ref: container,
      ),
    );

    for (final undo in [true, false]) {
      test(
        'promotion and ${undo ? "Undo" : "Keep Status"} retain the token',
        () async {
          final item = cycle('active');
          final toasts = <StatusPromotionToastSpec>[];
          final controller = stepper(() => item, toasts);
          addTearDown(controller.dispose);
          controller.step(1);
          if (undo) {
            toasts.single.undo();
          } else {
            toasts.single.actions.single.onClick();
          }
          await restoredStatus.future;
          expect(adapter.seen.map((request) => request.data), [
            {'status': 1, 'cycleToken': 'active'},
            {'currentProgress': undo ? 0 : 1, 'cycleToken': 'active'},
            {'status': 0, 'cycleToken': 'active'},
          ]);
        },
      );
    }

    test(
      'same work, new attempt rejects the old undo and queued value',
      () async {
        var item = cycle('first');
        final toasts = <StatusPromotionToastSpec>[];
        final controller = stepper(() => item, toasts);
        addTearDown(controller.dispose);
        controller.step(1);
        await promotedStatus.future;
        item = cycle('second', page: 10);
        controller.onItemReplaced(item);
        expect(controller.value, 10);
        controller.step(1);
        toasts.single.undo();
        toasts.single.actions.single.onClick();
        await flushPendingProgressWrites();
        expect(controller.value, 11);
        expect(adapter.seen.map((request) => request.data), [
          {'status': 1, 'cycleToken': 'first'},
          {'currentProgress': 11, 'cycleToken': 'second'},
        ]);
      },
    );

    test('leaving a completed Steam replay preserves lifetime hours', () async {
      final game = {
        ...cycle('replay').toJson(),
        'type': 'game',
        'hoursPlayed': 87,
        'status': MediaStatus.completed.value,
        'searchSources': ['rawg', ' Steam '],
      };
      final item = MediaItem.fromJson(game);
      final cache = container.read(mediaDetailCacheProvider);
      cache.set(item.id, MediaDetail.fromJson(game));
      MediaItem? changed;
      final controller = createCardStatus(
        CardStatusOptions(
          getItem: () => item,
          getOnStatusChange: () =>
              (updated, _) => changed = updated,
          getOnProgressCommitted: () => () {},
          ref: container,
        ),
      );
      final write = controller.changeStatus(MediaStatus.inProgress);
      expect(container.read(confirmDialogProvider).current, isNull);
      expect(changed?.hoursPlayed, 87);
      expect(cache.peek(item.id)!.hoursPlayed, 87);
      await write;
      expect(adapter.seen.single.data, {'status': 1, 'cycleToken': 'replay'});
    });

    test('Steam sources and legacy game resets match the server rule', () {
      final game = {
        ...cycle('replay').toJson(),
        'type': 'game',
        'status': MediaStatus.completed.value,
      };
      for (final fields in [
        {'steamLastPlayedAt': '2024-06-01T00:00:00Z'},
        {'externalSource': ' Steam '},
        {'importSource': 'STEAM'},
        {
          'linkedSources': [
            {'source': 'steam', 'externalId': '123'},
          ],
        },
      ]) {
        final detail = MediaDetail.fromJson({...game, ...fields});
        expect(detail.usesCumulativeHours, isTrue);
        expect(
          detail.resetsProgressOnStatusChange(MediaStatus.onHold),
          isFalse,
        );
        final legacy = MediaDetail.fromJson({
          ...game,
          ...fields,
          'cycleToken': null,
        });
        expect(legacy.resetsProgressOnStatusChange(MediaStatus.onHold), isTrue);
      }
      final manual = MediaItem.fromJson(game);
      expect(manual.resetsProgressOnStatusChange(MediaStatus.onHold), isTrue);
    });

    test('a stale response cannot clear newer optimistic and detail data', () {
      final item = cycle('second', page: 7);
      final cache = container.read(mediaDetailCacheProvider);
      cache.set(item.id, MediaDetail.fromJson(item.toJson()));
      applyOptimisticProgress(container, item.id, 9, cycleToken: 'second');
      resolveOptimisticProgress(container, item.id, 9, cycleToken: 'first');
      clearOptimisticProgress(container, item.id);
      updateCachedDetailProgressRef(container, item.id, 0, cycleToken: 'first');
      expect(cache.peek(item.id)!.currentPage, 7);
      expect(reconcileListProgress(container, [item]).single.currentPage, 9);
      expect(
        reconcileListProgress(container, [cycle('first')]).single.currentPage,
        0,
      );
    });

    test(
      'reset confirmation expires when the originating cycle changes',
      () async {
        var item = cycle(
          'first',
          page: 100,
        ).copyWithFields(status: MediaStatus.completed);
        final controller = createCardStatus(
          CardStatusOptions(
            getItem: () => item,
            getOnStatusChange: null,
            getOnProgressCommitted: () => () {},
            ref: container,
          ),
        );
        final write = controller.changeStatus(MediaStatus.inProgress);
        item = cycle('second');
        await container
            .read(confirmDialogProvider.notifier)
            .settle(true, ConfirmRemember.none);
        await write;
        expect(adapter.seen, isEmpty);
        await controller.changeStatus(MediaStatus.dropped);
        expect(adapter.seen.single.data['cycleToken'], 'second');
        expect(container.read(dropPromptStateProvider)?.cycleToken, 'second');
        container.read(serverSessionProvider.notifier).invalidateData();
        expect(container.read(dropPromptStateProvider), isNull);
      },
    );

    test('profile switch stops season writes and queued status after an in-flight PUT', () async {
      final entered = Completer<void>();
      final released = Completer<ResponseBody>();
      final barrier = StubAdapter((options) {
        if (!entered.isCompleted) entered.complete();
        return released.future;
      });
      api.dio.httpClientAdapter = barrier;
      final controller = container.read(seriesProgressControllerProvider);
      final detail = MediaDetail.fromJson({
        ...cycle('first').toJson(),
        'type': 'tvshow',
        'seasons': [
          for (var i = 1; i <= 2; i++)
            {
              'id': 's$i',
              'tvShowId': 'm1',
              'title': 'S$i',
              'seasonNumber': i,
              'currentEpisode': 0,
              'totalEpisodes': 1,
              'status': 0,
            },
        ],
      });
      final writing = controller.writeDetailEpisodes(detail, const [
        SeriesEpisodeStep(seasonId: 's1', currentEpisode: 1),
        SeriesEpisodeStep(seasonId: 's2', currentEpisode: 1),
      ]);
      await entered.future;
      final queued = controller.changeSeriesStatus(
        detail.id,
        MediaStatus.completed,
        cycleToken: detail.cycleToken,
      );
      container.read(serverSessionProvider.notifier).invalidateData();
      released.complete(jsonBody(null));
      await Future.wait([writing, queued]);
      expect(barrier.seen.single.data, {
        'currentEpisode': 1,
        'cycleToken': 'first',
      });
    });
  });

  group('CardProgressState (step/debounce/promotion)', () {
    test('step: оптимистичный шаг → debounce PUT с payload 1-в-1', () async {
      var item = book();
      final committed = Completer<void>();
      final ctrl = container.read(
        Provider<CardProgressState>((ref) {
          return CardProgressState(
            CardProgressOptions(
              getItem: () => item,
              getOnProgress: () =>
                  (id, value) => api.setProgress(id, value),
              getOnProgressCommitted: () => committed.complete,
              showPromotionToast: (_) {},
              ref: container,
              delayOverride: debounceDelay,
            ),
          );
        }),
      );
      ctrl.onItemReplaced(item);

      ctrl.step(1);
      expect(ctrl.value, 1);

      await committed.future;
      final put = adapter.seen.firstWhere(
        (o) => o.path == '/api/media/m1/progress' && o.method == 'PUT',
      );
      expect(put.data, {'currentProgress': 1});
      expect(
        container.read(optimisticProgressProvider).entries['m1'],
        isNull,
        reason: 'сервер подтвердил — override снят',
      );
    });

    test('burst кликов: дебаунс отправляет последнее значение', () async {
      var item = book();
      final committed = Completer<void>();
      final ctrl = container.read(
        Provider<CardProgressState>((ref) {
          return CardProgressState(
            CardProgressOptions(
              getItem: () => item,
              getOnProgress: () =>
                  (id, value) => api.setProgress(id, value),
              getOnProgressCommitted: () => committed.complete,
              showPromotionToast: (_) {},
              ref: container,
              delayOverride: debounceDelay,
            ),
          );
        }),
      );
      ctrl.onItemReplaced(item);

      ctrl.step(1);
      ctrl.step(1);
      ctrl.step(1);
      expect(ctrl.value, 3);

      await committed.future;
      final progressPuts = adapter.seen
          .where((o) => o.path == '/api/media/m1/progress' && o.method == 'PUT')
          .toList();
      expect(
        progressPuts,
        hasLength(1),
        reason: 'bursts collapse: один PUT с итоговым значением',
      );
      expect(progressPuts.single.data, {'currentProgress': 3});
    });

    test(
      'promotion toast (rule 1): спецификация + optimistic статус',
      () async {
        var item = book();
        final toasts = <StatusPromotionToastSpec>[];
        final committed = Completer<void>();
        final ctrl = container.read(
          Provider<CardProgressState>((ref) {
            return CardProgressState(
              CardProgressOptions(
                getItem: () => item,
                getOnProgress: () =>
                    (id, value) => api.setProgress(id, value),
                getOnProgressCommitted: () => committed.complete,
                showPromotionToast: toasts.add,
                ref: container,
                delayOverride: debounceDelay,
              ),
            );
          }),
        );
        ctrl.onItemReplaced(item);

        ctrl.step(1);
        expect(toasts.length, 1);
        expect(toasts.single.title, isNotEmpty);
        expect(toasts.single.durationMs, 8000);
        expect(toasts.single.showOk, isTrue);
        expect(toasts.single.actions.single.id, 'keepStatus');

        await Future.wait([committed.future, promotedStatus.future]);
        // Статус оптимистично переведён в InProgress (rule 1) и persisted:
        expect(sentPayloads.any((p) => p['status'] == 1), isTrue);
      },
    );

    test('undo promotion: progress 0 + статус обратно, оба persist', () async {
      var item = book();
      final toasts = <StatusPromotionToastSpec>[];
      final ctrl = container.read(
        Provider<CardProgressState>((ref) {
          return CardProgressState(
            CardProgressOptions(
              getItem: () => item,
              getOnProgress: () =>
                  (id, value) => api.setProgress(id, value),
              getOnProgressCommitted: () => () {},
              showPromotionToast: toasts.add,
              ref: container,
              delayOverride: debounceDelay,
            ),
          );
        }),
      );
      ctrl.onItemReplaced(item);

      ctrl.step(1);
      // Пользователь жмёт Undo ПОСЛЕ показа тоста:
      toasts.single.undo();
      await restoredStatus.future;

      expect(
        sentPayloads.any(
          (p) =>
              p['path'] == '/api/media/m1/progress' &&
              p['currentProgress'] == 0,
        ),
        isTrue,
        reason: 'undo: PUT progress=0',
      );
      expect(
        sentPayloads.any((p) => p['status'] == 0),
        isTrue,
        reason: 'undo: PUT status обратно на planned',
      );
      expect(ctrl.value, 0);
    });

    test('keepStatus: progress остаётся, статус восстанавливается', () async {
      var item = book();
      final toasts = <StatusPromotionToastSpec>[];
      final ctrl = container.read(
        Provider<CardProgressState>((ref) {
          return CardProgressState(
            CardProgressOptions(
              getItem: () => item,
              getOnProgress: () =>
                  (id, value) => api.setProgress(id, value),
              getOnProgressCommitted: () => () {},
              showPromotionToast: toasts.add,
              ref: container,
              delayOverride: debounceDelay,
            ),
          );
        }),
      );
      ctrl.onItemReplaced(item);

      ctrl.step(1);
      toasts.single.actions.single.onClick(); // keepStatus
      await restoredStatus.future;

      expect(
        sentPayloads.any((p) => p['status'] == 0),
        isTrue,
        reason: 'статус восстановлен',
      );
      expect(
        sentPayloads.any(
          (p) =>
              p['path'] == '/api/media/m1/progress' &&
              p['currentProgress'] == 1,
        ),
        isTrue,
        reason: 'прогресс персистится явно (дебаунс отменён)',
      );
      expect(ctrl.value, 1);
    });

    test(
      'ошибка сети: откат к snapshot, optimistic снят, error выставлен',
      () async {
        var item = book(currentPage: 2);
        final rolledBack = Completer<void>();
        final errorAdapter = StubAdapter((options) {
          if (options.path == '/api/media/m1/progress') {
            return jsonBody({'detail': 'network down'}, 500);
          }
          return jsonBody(null);
        });
        final errorDio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
        errorDio.httpClientAdapter = errorAdapter;
        final errorApi = TsundokuApi(errorDio);
        container = ProviderContainer(
          overrides: [apiClientProvider.overrideWithValue(errorApi)],
        );
        addTearDown(container.dispose);
        final ctrl = container.read(
          Provider<CardProgressState>((ref) {
            return CardProgressState(
              CardProgressOptions(
                getItem: () => item,
                getOnProgress: () =>
                    (id, value) => errorApi.setProgress(id, value),
                getOnProgressCommitted: () => () {},
                showPromotionToast: (_) {},
                ref: container,
                delayOverride: debounceDelay,
              ),
            );
          }),
        );
        ctrl.onItemReplaced(item);
        ctrl.addChangeListener(() {
          if (ctrl.error != null && !rolledBack.isCompleted) {
            rolledBack.complete();
          }
        });
        ctrl.step(1);

        await rolledBack.future;
        expect(ctrl.error, isA<ApiError>(), reason: 'ошибка выставлена');
        expect(ctrl.value, 2, reason: 'откат к pendingSnapshot (2)');
        expect(
          container.read(optimisticProgressProvider).entries.containsKey('m1'),
          isFalse,
          reason: 'clearOptimisticProgress при ошибке',
        );
      },
    );
  });

  group('CardStatusState (createCardStatus)', () {
    Future<void> approveReset(CardStatusState controller) async {
      final write = controller.changeStatus(MediaStatus.inProgress);
      expect(container.read(confirmDialogProvider).current, isNotNull);
      await container
          .read(confirmDialogProvider.notifier)
          .settle(true, ConfirmRemember.none);
      await write;
    }

    test('F05a switching profiles invalidates the pending reset', () async {
      final item = book(currentPage: 120)
          .copyWithFields(status: MediaStatus.completed);
      final controller = createCardStatus(
        CardStatusOptions(
          getItem: () => item,
          getOnStatusChange: null,
          getOnProgressCommitted: () => () {},
          ref: container,
        ),
      );
      final write = controller.changeStatus(MediaStatus.inProgress);
      expect(container.read(confirmDialogProvider).current, isNotNull);
      container.read(serverSessionProvider.notifier).activate((
        profileId: 'other',
        url: 'https://other.invalid',
        token: null,
      ));
      await container
          .read(confirmDialogProvider.notifier)
          .settle(true, ConfirmRemember.none);
      await write;
      expect(sentPayloads, isEmpty);
    });

    test(
      'optimistic смена статуса: badge → PUT; не-dropped чистит причины',
      () async {
        var item = book().copyWithFields(
          status: MediaStatus.completed,
          dropReason: 'boring',
        );
        MediaItem? lastSeen;
        final ctrlState = container.read(
          Provider<CardStatusState>((ref) {
            return createCardStatus(
              CardStatusOptions(
                getItem: () => item,
                getOnStatusChange: () =>
                    (updated, newStatus) => lastSeen = updated,
                getOnProgressCommitted: () => () {},
                ref: container,
              ),
            );
          }),
        );

        await ctrlState.changeStatus(MediaStatus.inProgress);
        expect(lastSeen?.status, MediaStatus.inProgress);
        expect(
          lastSeen?.dropReason,
          isNull,
          reason: 'не-dropped чистит drop-поля',
        );
        expect(sentPayloads.any((p) => p['status'] == 1), isTrue);
      },
    );

    test(
      'rule 2: уход из Completed сбрасывает прогресс оптимистично',
      () async {
        var item = book(currentPage: 120)
            .copyWithFields(status: MediaStatus.completed);
        MediaItem? lastSeen;
        final ctrlState = container.read(
          Provider<CardStatusState>((ref) {
            return createCardStatus(
              CardStatusOptions(
                getItem: () => item,
                getOnStatusChange: () =>
                    (updated, newStatus) => lastSeen = updated,
                getOnProgressCommitted: () => () {},
                ref: container,
              ),
            );
          }),
        );

        await approveReset(ctrlState);
        expect(
          lastSeen?.currentPage,
          0,
          reason: 'rule 2: leaving Completed сбрасывает прогресс',
        );
      },
    );

    test('ошибка PUT статуса: откат к прежнему статусу/прогрессу', () async {
      final errorAdapter = StubAdapter((options) {
        if (options.path.endsWith('/status')) {
          return jsonBody({'detail': 'forbidden'}, 403);
        }
        return jsonBody(null);
      });
      final errorDio = Dio()..options.baseUrl = 'http://127.0.0.1:5150';
      errorDio.httpClientAdapter = errorAdapter;
      final errorApi = TsundokuApi(errorDio);
      container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(errorApi)],
      );
      addTearDown(container.dispose);

      final original = book(currentPage: 120)
          .copyWithFields(status: MediaStatus.completed);
      var item = original;
      MediaItem? lastSeen;
      final ctrlState = container.read(
        Provider<CardStatusState>((ref) {
          return createCardStatus(
            CardStatusOptions(
              getItem: () => item,
              getOnStatusChange: () => (updated, newStatus) {
                lastSeen = updated;
                // Имитация родительской мапы: item заменяется на присланную копию.
                item = updated;
              },
              getOnProgressCommitted: () => () {},
              ref: container,
            ),
          );
        }),
      );

      await approveReset(ctrlState);
      expect(
        lastSeen?.status,
        MediaStatus.completed,
        reason: 'rollback к прежнему статусу',
      );
      expect(
        lastSeen?.currentPage,
        120,
        reason: 'rollback сброшенного прогресса (rule 2 revert)',
      );
    });
  });
}
