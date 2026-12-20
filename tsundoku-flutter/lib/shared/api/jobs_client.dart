/// Riverpod state and SSE handling for background jobs. Dio streams the
/// events on native and web targets, while Flutter navigation manages the
/// modal.
library;

import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../i18n/index.dart';
import '../types/dtos.dart';
import '../types/enums.dart';
import 'api.dart';
import 'franchise_counting.dart';
import 'franchise_relations.dart';
import 'franchise_suggestions.dart';

/// Keep the final outcome visible briefly after polling stops.
const Duration completedTtl = Duration(milliseconds: 4000);

/// Safety timeout for active jobs if SSE updates stop arriving (server limit
/// is 60s).
const Duration activeJobTimeout = Duration(milliseconds: 70000);

/// Interval to reconcile active jobs with the backend snapshot in case SSE
/// events were lost.
const Duration syncInterval = Duration(seconds: 10);

/// Fast polling interval after import/refresh while active jobs are running.
const Duration activePollInterval = Duration(seconds: 2);

/// Delay before reconnecting a dropped SSE stream.
const Duration sseReconnectDelay = Duration(seconds: 3);

/// The queue '+ results' pair must not be hammered on every SSE tick.
const Duration pendingRefreshThrottle = Duration(milliseconds: 2500);

/// Throttle for incremental UI cache invalidation + refetch during batch jobs.
const Duration progressRefreshThrottle = Duration(milliseconds: 2500);

bool isActiveJob(JobProgress job) =>
    job.status == JobStatus.running || job.status == JobStatus.queued;

String jobDisplayTitle(JobProgress job, Translations t) =>
    job.isFranchiseRelations
    ? t.backgroundJobs.franchiseRelationsJob
    : job.title;

String runningJobStep(JobProgress job, Translations t) {
  final completed = job.completedItems;
  final total = job.totalItems;
  return job.isFranchiseRelations && completed != null && total != null
      ? t.backgroundJobs.progress(current: completed, total: total)
      : job.currentStep;
}

/// `modalTab: "jobs" | "review"`.
enum JobsModalTab { jobs, review }

enum JobCancelStage { sending, requested, unverified, retryable }

@immutable
class JobCancellation {
  const JobCancellation(this.stage, [this.status]);

  final JobCancelStage stage;
  final int? status;
}

/// Immutable snapshot of the background jobs client state.
@immutable
class JobsState {
  final List<JobProgress> jobs;
  final Map<String, JobCancellation> cancellations;
  final List<PendingMatchItemDto> pendingMatches;
  final List<FranchiseSuggestion> franchiseSuggestions;
  final bool isModalOpen;
  final JobsModalTab modalTab;
  final int settledVersion;
  final int progressVersion;

  const JobsState({
    this.jobs = const <JobProgress>[],
    this.cancellations = const {},
    this.pendingMatches = const <PendingMatchItemDto>[],
    this.franchiseSuggestions = const <FranchiseSuggestion>[],
    this.isModalOpen = false,
    this.modalTab = JobsModalTab.jobs,
    this.settledVersion = 0,
    this.progressVersion = 0,
  });

  int get clarificationCount =>
      pendingMatches.length + franchiseSuggestions.length;

  JobProgress? get activeFranchiseRelations => jobs
      .where((job) => job.isFranchiseRelations && isActiveJob(job))
      .firstOrNull;

  JobsState copyWith({
    List<JobProgress>? jobs,
    Map<String, JobCancellation>? cancellations,
    List<PendingMatchItemDto>? pendingMatches,
    List<FranchiseSuggestion>? franchiseSuggestions,
    bool? isModalOpen,
    JobsModalTab? modalTab,
    int? settledVersion,
    int? progressVersion,
  }) => JobsState(
    jobs: jobs ?? this.jobs,
    cancellations: cancellations ?? this.cancellations,
    pendingMatches: pendingMatches ?? this.pendingMatches,
    franchiseSuggestions: franchiseSuggestions ?? this.franchiseSuggestions,
    isModalOpen: isModalOpen ?? this.isModalOpen,
    modalTab: modalTab ?? this.modalTab,
    settledVersion: settledVersion ?? this.settledVersion,
    progressVersion: progressVersion ?? this.progressVersion,
  );
}

/// The single live view of the background queue.
class JobsClientController extends Notifier<JobsState> {
  StreamSubscription<String>? _streamSub;
  CancelToken? _streamRequest;
  final Map<String, Timer> _evictionTimers = <String, Timer>{};
  final Map<String, Timer> _safetyTimers = <String, Timer>{};
  Timer? _syncInterval;
  Timer? _reconnectTimer;
  Timer? _pollWhileActiveTimer;
  Timer? _finalCheckTimer;
  bool _connected = false;
  int _pendingRefreshedAt = 0;
  int _progressRefreshedAt = 0;
  int _pendingSequence = 0;
  // One set per outstanding poll, in request order. SSE and local changes
  // take precedence over snapshots already in flight for those jobs.
  final _pendingSnapshots = <Set<String>>[];
  int _connectionGeneration = 0;
  final Set<void Function(JobProgress job)> _jobSettledListeners =
      <void Function(JobProgress)>{};

  @override
  JobsState build() {
    ref.onDispose(disconnect);
    ref.listen(apiClientProvider, (_, next) {
      if (_apiOverride != null || !_connected) return;
      disconnect();
      connect();
    });
    return const JobsState();
  }

  TsundokuApi? _apiOverride;

  TsundokuApi get api => _apiOverride ?? ref.read(apiClientProvider);

  @visibleForTesting
  void attachApi(TsundokuApi api) {
    _apiOverride = api;
  }

  // ------------------------------------------------------------------
  // onJobSettled.
  // ------------------------------------------------------------------

  void Function() onJobSettled(void Function(JobProgress job) cb) {
    _jobSettledListeners.add(cb);
    return () => _jobSettledListeners.remove(cb);
  }

  // ------------------------------------------------------------------
  // connect / disconnect (EventSource → dio stream).
  // ------------------------------------------------------------------

  void connect() {
    // The socket is opened lazily so importing this module never touches the
    // network from a non-app context.
    if (_connected) return;
    _connected = true;
    _openStream();
    unawaited(syncJobs());
    unawaited(refreshPendingMatches());
    _updateSyncInterval();
  }

  // SSE and the initial snapshot discover new work. Only known active jobs
  // need reconciliation, and fast polling already requests the same snapshot.
  void _updateSyncInterval() {
    if (!_connected ||
        _pollWhileActiveTimer != null ||
        !state.jobs.any(isActiveJob)) {
      _syncInterval?.cancel();
      _syncInterval = null;
      return;
    }
    _syncInterval ??= Timer.periodic(
      syncInterval,
      (_) => unawaited(syncJobs()),
    );
  }

  void _openStream() {
    if (!_connected || _streamRequest != null) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;

    final request = _streamRequest = CancelToken();
    void reconnect() {
      if (!identical(_streamRequest, request)) return;
      _streamSub?.cancel();
      _streamSub = null;
      _streamRequest = null;
      unawaited(syncJobs());
      _scheduleReconnect();
    }

    _dioFetchStream('/api/jobs/stream', request)
        .then((response) {
          if (!identical(_streamRequest, request)) return;
          _streamSub = utf8.decoder
              .bind(response.stream)
              .transform(const LineSplitter())
              .transform(_sseDataLines())
              .listen(
                (payload) {
                  if (identical(_streamRequest, request)) applyJson(payload);
                },
                onError: (Object _) => reconnect(),
                onDone: reconnect,
              );
        })
        .catchError((Object _) => reconnect());
  }

  void _scheduleReconnect() {
    if (!_connected || _reconnectTimer != null) return;
    _reconnectTimer = Timer(sseReconnectDelay, () {
      _reconnectTimer = null;
      _openStream();
    });
  }

  StreamTransformer<String, String> _sseDataLines() =>
      StreamTransformer.fromBind((stream) async* {
        String buffer = '';
        await for (final line in stream) {
          if (line.isEmpty) {
            // The empty line ends the event. Emit the accumulated data
            // without the SSE prefix.
            for (final dataLine in buffer.split('\n')) {
              if (dataLine.startsWith('data:')) {
                yield dataLine.substring(5).trimLeft();
              }
            }
            buffer = '';
          } else {
            buffer = buffer.isEmpty ? line : '$buffer\n$line';
          }
        }
      });

  Future<ResponseBody> _dioFetchStream(
    String path,
    CancelToken cancelToken,
  ) async {
    final client = api;
    final headers = client.authHeaders;
    final response = await client.dio.fetch<ResponseBody>(
      RequestOptions(
        baseUrl: client.dio.options.baseUrl,
        path: path,
        method: 'GET',
        headers: headers.isEmpty ? null : Map<String, dynamic>.from(headers),
        followRedirects: headers.isEmpty,
        responseType: ResponseType.stream,
        cancelToken: cancelToken,
        sendTimeout: TsundokuApi.requestTimeout,
        receiveTimeout: Duration.zero,
      ),
    );
    return response.data!;
  }

  void reset() {
    disconnect();
    state = const JobsState();
  }

  void disconnect() {
    _connected = false;
    _connectionGeneration++;
    _pendingSnapshots.clear();
    _pendingSequence++;
    _pendingRefreshedAt = 0;
    _progressRefreshedAt = 0;
    final request = _streamRequest;
    _streamRequest = null;
    request?.cancel();
    // Dio can deliver the same cancellation through the SSE parser while
    // its subscription is closing. Only consume this request's own error.
    unawaited(
      _streamSub?.cancel().onError<DioException>(
        (_, _) {},
        test: (error) => identical(error, request?.cancelError),
      ),
    );
    _streamSub = null;
    _updateSyncInterval();
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _pollWhileActiveTimer?.cancel();
    _pollWhileActiveTimer = null;
    _finalCheckTimer?.cancel();
    _finalCheckTimer = null;
    for (final timer in _safetyTimers.values) {
      timer.cancel();
    }
    _safetyTimers.clear();
    for (final timer in _evictionTimers.values) {
      timer.cancel();
    }
    _evictionTimers.clear();
  }

  // Derived job state.

  List<JobProgress> get activeJobs =>
      state.jobs.where(isActiveJob).toList(growable: false);

  int get activeCount => state.jobs.where(isActiveJob).length;

  int get pendingCount => state.pendingMatches.length;

  /// The job currently enriching this media item, if any. Drives the detail
  /// screen skeletons.
  JobProgress? jobFor(String mediaId) {
    for (final job in state.jobs) {
      if (job.mediaId == mediaId) return job;
    }
    return null;
  }

  // ------------------------------------------------------------------
  // syncJobs (reconcile).
  // ------------------------------------------------------------------

  /// Direct snapshot sync with backend to pick up missed jobs and clean up
  /// desynced active jobs.
  Future<void> syncJobs() async {
    final generation = _connectionGeneration;
    final cancellations = state.cancellations;
    final changed = <String>{};
    _pendingSnapshots.add(changed);
    try {
      final snapshot = await api.requestJson<List<JobProgress>>(
        '/api/jobs',
        parse: (json) => (json as List<dynamic>)
            .map((e) => JobProgress.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
      if (!ref.mounted || generation != _connectionGeneration) return;
      // Only a successful response supersedes earlier requests. Polls can
      // take longer than the interval even when the queue is healthy.
      final index = _pendingSnapshots.indexOf(changed);
      if (index < 0) return;
      _pendingSnapshots.removeRange(0, index);
      final serverJobMap = <String, JobProgress>{
        for (final j in snapshot) j.jobId: j,
      };
      final localJobMap = <String, JobProgress>{
        for (final j in state.jobs) j.jobId: j,
      };

      // Pick up any active server jobs not yet known locally (e.g. if SSE missed them)
      // or whose progress/step changed.
      for (final serverJob in snapshot) {
        final localJob = localJobMap[serverJob.jobId];
        if (changed.contains(serverJob.jobId)) continue;
        if (localJob == null) {
          if (isActiveJob(serverJob)) {
            _applyJob(serverJob);
          }
        } else if (serverJob.status != localJob.status ||
            serverJob.progressPercent != localJob.progressPercent ||
            serverJob.currentStep != localJob.currentStep ||
            serverJob.kind != localJob.kind ||
            serverJob.completedItems != localJob.completedItems ||
            serverJob.totalItems != localJob.totalItems) {
          _applyJob(serverJob);
        } else if (isActiveJob(localJob)) {
          // A queue can be healthy without a percentage change for minutes.
          _armSafetyTimer(localJob);
        }
        // A poll started before a failed POST cannot authorize another POST.
        final id = serverJob.jobId;
        if (cancellations[id] != null &&
            isActiveJob(serverJob) &&
            identical(cancellations[id], state.cancellations[id])) {
          _confirmActive(id);
        }
      }

      for (final localJob in List<JobProgress>.from(state.jobs)) {
        if (!isActiveJob(localJob) || changed.contains(localJob.jobId)) {
          continue;
        }
        if (!serverJobMap.containsKey(localJob.jobId)) {
          _endObservation(localJob);
        }
      }

      if (snapshot.any(isActiveJob)) {
        _refreshPendingMatchesThrottled(false);
      }
    } catch (_) {
      // Ignore a polling error so the next refresh can retry.
    } finally {
      _pendingSnapshots.remove(changed);
    }
  }

  /// Track a POST acknowledgement before polling. A quick job can already be
  /// terminal in the first snapshot, or have a newer event on the stream.
  void observeQueuedJob(JobProgress job) {
    if (!isActiveJob(job)) return;
    final known = state.jobs
        .where((item) => item.jobId == job.jobId)
        .firstOrNull;
    if (known == null) {
      _applyJob(job, fromEvent: true);
    } else if (!isActiveJob(known)) {
      return;
    }
    if (_pollWhileActiveTimer == null) startActivePolling();
  }

  /// Polls `/api/jobs` and `/api/media/pending-matches` every 2s while active
  /// jobs are running on the server, plus one final check 1s after they finish.
  void startActivePolling() {
    _finalCheckTimer?.cancel();
    _finalCheckTimer = null;
    unawaited(syncJobs());
    unawaited(refreshPendingMatches());

    _pollWhileActiveTimer?.cancel();
    _pollWhileActiveTimer = Timer.periodic(activePollInterval, (timer) async {
      await syncJobs();
      if (!timer.isActive) return;
      await refreshPendingMatches();
      if (!timer.isActive) return;
      if (activeCount == 0) {
        timer.cancel();
        _pollWhileActiveTimer = null;
        _finalCheckTimer?.cancel();
        _finalCheckTimer = Timer(const Duration(seconds: 1), () {
          _finalCheckTimer = null;
          unawaited(syncJobs());
          unawaited(refreshPendingMatches());
        });
      }
    });
    _updateSyncInterval();
  }

  // Background jobs dialog state.

  void openModal([JobsModalTab tab = JobsModalTab.jobs]) {
    state = state.copyWith(modalTab: tab, isModalOpen: true);
    // Refresh pending matches each time the dialog opens because the review
    // list can become stale while hidden.
    if (_connected) unawaited(refreshPendingMatches());
  }

  void closeModal() {
    state = state.copyWith(isModalOpen: false);
  }

  /// Selects the tab requested by the review banner or a bulk action.
  void setModalTab(JobsModalTab tab) {
    if (state.modalTab != tab) state = state.copyWith(modalTab: tab);
  }

  // ------------------------------------------------------------------
  // Pending matches.
  // ------------------------------------------------------------------

  /// Removes one resolved/skipped title from the review list without a round
  /// trip.
  void dropPendingMatch(String id) {
    state = state.copyWith(
      pendingMatches: state.pendingMatches
          .where((item) => item.id != id)
          .toList(growable: false),
    );
  }

  /// Clears the review list after dismissing all matches without fetching it
  /// again.
  void clearPendingMatches() {
    if (state.pendingMatches.isNotEmpty) {
      state = state.copyWith(pendingMatches: const <PendingMatchItemDto>[]);
    }
  }

  Future<void> refreshPendingMatches() async {
    _pendingRefreshedAt = DateTime.now().millisecondsSinceEpoch;
    final sequence = ++_pendingSequence;
    final client = api;

    Future<void> refresh<T>(Future<T> request, void Function(T) apply) async {
      try {
        final items = await request;
        if (ref.mounted && sequence == _pendingSequence) apply(items);
      } catch (_) {
        // A failed review queue refresh leaves its last successful results in place.
      }
    }

    await Future.wait([
      refresh(client.getPendingMatches(), (items) {
        state = state.copyWith(pendingMatches: items);
      }),
      refresh(client.getFranchiseSuggestions(), (items) {
        state = state.copyWith(franchiseSuggestions: items);
      }),
    ]);
  }

  Future<bool> resolveFranchiseSuggestion(
    String id, {
    required bool accept,
  }) async {
    final client = api;
    final generation = _connectionGeneration;
    await client.postFranchiseSuggestionVerdict(id, accept: accept);
    if (!ref.mounted ||
        generation != _connectionGeneration ||
        !identical(client, api)) {
      return false;
    }

    state = state.copyWith(
      franchiseSuggestions: state.franchiseSuggestions
          .where((suggestion) => suggestion.id != id)
          .toList(growable: false),
    );
    if (accept) ref.read(franchiseRevisionProvider.notifier).changed();
    unawaited(refreshPendingMatches());
    return true;
  }

  Future<FranchiseReindexResult> scanFranchises() async {
    final client = api;
    final generation = _connectionGeneration;
    final result = await client.reindexFranchises();
    if (ref.mounted &&
        generation == _connectionGeneration &&
        identical(client, api)) {
      ref.read(franchiseRevisionProvider.notifier).changed();
      unawaited(refreshPendingMatches());
    }
    return result;
  }

  Future<FranchiseRelationBackfill> queueFranchiseRelationBackfill() async {
    final client = api;
    final generation = _connectionGeneration;
    final result = await client.startFranchiseRelationBackfill();
    if (!ref.mounted ||
        generation != _connectionGeneration ||
        !identical(client, api)) {
      return result;
    }

    ref.invalidate(uncheckedFranchiseRelationsProvider);
    if (result.jobId case final jobId?) {
      final t = ref.read(tProvider);
      observeQueuedJob(
        JobProgress(
          jobId: jobId,
          mediaId: null,
          title: t.backgroundJobs.franchiseRelationsJob,
          progressPercent: 0,
          currentStep: t.activity.queued,
          status: JobStatus.queued,
          startedAt: DateTime.now().toUtc().toIso8601String(),
          errorMessage: null,
          kind: franchiseRelationsJobKind,
          completedItems: 0,
          totalItems: result.uncheckedCount,
        ),
      );
    }
    return result;
  }

  void _refreshPendingMatchesThrottled(bool force) {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!force &&
        now - _pendingRefreshedAt < pendingRefreshThrottle.inMilliseconds) {
      return;
    }
    refreshPendingMatches();
  }

  // ------------------------------------------------------------------
  // cancel.
  // ------------------------------------------------------------------

  JobCancellation _setCancellation(
    String id,
    JobCancelStage stage, [
    int? status,
  ]) {
    final request = JobCancellation(stage, status);
    state = state.copyWith(
      cancellations: {...state.cancellations, id: request},
    );
    return request;
  }

  void _confirmActive(String id) {
    final request = state.cancellations[id];
    if (request != null && request.stage == JobCancelStage.unverified) {
      _setCancellation(id, JobCancelStage.retryable, request.status);
    }
  }

  Future<void> cancel(String jobId) async {
    final previous = state.cancellations[jobId];
    if (previous != null && previous.stage != JobCancelStage.retryable) return;
    if (!state.jobs.any((job) => job.jobId == jobId && isActiveJob(job))) {
      return;
    }
    final generation = _connectionGeneration;
    final client = api;
    final request = _setCancellation(jobId, JobCancelStage.sending);
    bool pending() =>
        ref.mounted &&
        generation == _connectionGeneration &&
        identical(client, api) &&
        identical(state.cancellations[jobId], request);
    try {
      await client.requestVoid(
        '/api/jobs/${Uri.encodeComponent(jobId)}/cancel',
        method: 'POST',
      );
    } catch (error) {
      if (!pending()) return;
      _setCancellation(
        jobId,
        JobCancelStage.unverified,
        error is ApiError ? error.status : null,
      );
      await syncJobs();
      return;
    }
    // The server accepted a request. Only an observed outcome settles the job.
    if (pending()) _setCancellation(jobId, JobCancelStage.requested);
  }

  void _armSafetyTimer(JobProgress job) {
    _safetyTimers[job.jobId]?.cancel();
    _safetyTimers[job.jobId] = Timer(activeJobTimeout, () {
      _safetyTimers.remove(job.jobId);
      _endObservation(job);
    });
  }

  // A local timeout or an expired server snapshot only ends observation.
  // Refresh potentially committed data once, keeping the last known progress.
  void _endObservation(JobProgress job) {
    _applyJob(
      JobProgress(
        jobId: job.jobId,
        mediaId: job.mediaId,
        title: job.title,
        progressPercent: job.progressPercent,
        currentStep: ref.read(tProvider).activity.unknownOutcome,
        status: JobStatus.unknown,
        startedAt: job.startedAt,
        errorMessage: null,
        kind: job.kind,
        completedItems: job.completedItems,
        totalItems: job.totalItems,
      ),
    );
  }

  // Apply an SSE event.

  /// Lets tests supply pending matches without a network request. In
  /// production, connect and openModal refresh the list.
  @visibleForTesting
  void setPendingMatchesForTest(List<PendingMatchItemDto> items) {
    state = state.copyWith(pendingMatches: items);
  }

  /// Applies a raw SSE payload from the stream or a test.
  @visibleForTesting
  void applyJson(String raw) {
    JobProgress job;
    try {
      job = JobProgress.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return;
    }

    _applyJob(job, fromEvent: true);
  }

  void _protectFromSnapshots(String id) {
    for (final changed in _pendingSnapshots) {
      changed.add(id);
    }
  }

  void _applyJob(JobProgress job, {bool fromEvent = false}) {
    final wasActiveCount = state.jobs.where(isActiveJob).length;
    final index = state.jobs.indexWhere((entry) => entry.jobId == job.jobId);
    final previous = index == -1 ? null : state.jobs[index];
    if (previous != null) {
      // A stream's initial snapshot may arrive after a newer HTTP snapshot.
      // A late server update can resolve uncertainty, but must never
      // reverse a confirmed terminal outcome.
      if (!isActiveJob(previous) &&
          previous.status != JobStatus.unknown &&
          previous.status != job.status) {
        return;
      }
      if (previous.status == JobStatus.running &&
          job.status == JobStatus.queued) {
        return;
      }
    }
    if (fromEvent) {
      _protectFromSnapshots(job.jobId);
      if (isActiveJob(job)) _confirmActive(job.jobId);
    }
    List<JobProgress> jobs;
    if (index == -1) {
      jobs = [...state.jobs, job];
    } else {
      // Every event carries the full state, so this replaces rather than
      // merges.
      jobs = [
        for (final entry in state.jobs)
          if (entry.jobId == job.jobId) job else entry,
      ];
    }

    final wasTerminal = previous != null && !isActiveJob(previous);
    final nowTerminal = !isActiveJob(job);
    final nowActiveCount = jobs.where(isActiveJob).length;
    final activeCleared = wasActiveCount > 0 && nowActiveCount == 0;
    // The local timeout may have preceded the commit. Reconcile again on
    // confirmed success, but not on a replay of that same terminal event.
    final lateCompletion =
        previous?.status == JobStatus.unknown &&
        job.status == JobStatus.completed;
    final jobSettled = (nowTerminal && !wasTerminal) || lateCompletion;

    var nextProgressVersion = state.progressVersion;
    if (isActiveJob(job) &&
        (previous == null ||
            previous.progressPercent != job.progressPercent ||
            previous.currentStep != job.currentStep)) {
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - _progressRefreshedAt >=
          progressRefreshThrottle.inMilliseconds) {
        _progressRefreshedAt = now;
        nextProgressVersion++;
      }
    }

    state = state.copyWith(
      jobs: jobs,
      cancellations: nowTerminal && state.cancellations.containsKey(job.jobId)
          ? (Map.of(state.cancellations)..remove(job.jobId))
          : null,
      settledVersion: (jobSettled || activeCleared)
          ? state.settledVersion + 1
          : state.settledVersion,
      progressVersion: nextProgressVersion,
    );
    if (activeCleared || (wasActiveCount == 0 && nowActiveCount > 0)) {
      _updateSyncInterval();
    }

    if (jobSettled) {
      if (job.isFranchiseRelations) {
        ref.invalidate(uncheckedFranchiseRelationsProvider);
        ref.read(franchiseRevisionProvider.notifier).changed();
      }
      for (final listener in List.of(_jobSettledListeners)) {
        try {
          listener(job);
        } catch (e) {
          debugPrint('Error in jobSettled listener: $e');
        }
      }
    }

    if (isActiveJob(job)) {
      _evictionTimers.remove(job.jobId)?.cancel();
      // A batch job re-checks ambiguous rows as it walks through the import.
      _refreshPendingMatchesThrottled(false);

      _armSafetyTimer(job);
      return;
    }

    // Job is now terminal: clear safety timer.
    _safetyTimers.remove(job.jobId)?.cancel();

    if (jobSettled && (previous != null || job.isFranchiseRelations)) {
      // Completed / failed / cancelled jobs can leave newly parked rows
      // behind.
      _refreshPendingMatchesThrottled(true);
    }

    _evictionTimers[job.jobId]?.cancel();
    _evictionTimers[job.jobId] = Timer(completedTtl, () {
      _evictionTimers.remove(job.jobId);
      _protectFromSnapshots(job.jobId);
      final prevActive = state.jobs.where(isActiveJob).length;
      final remaining = state.jobs
          .where((entry) => entry.jobId != job.jobId)
          .toList(growable: false);
      final nextActive = remaining.where(isActiveJob).length;
      state = state.copyWith(
        jobs: remaining,
        settledVersion: (prevActive > 0 && nextActive == 0)
            ? state.settledVersion + 1
            : state.settledVersion,
      );
    });
  }
}

/// `export const jobsClient = new JobsClient();`
final jobsClientProvider = NotifierProvider<JobsClientController, JobsState>(
  JobsClientController.new,
);

/// `activeJobs` derived.
final activeJobsProvider = Provider<List<JobProgress>>((ref) {
  return ref.watch(jobsClientProvider).jobs.where(isActiveJob).toList();
});

/// `activeCount` derived.
final activeJobsCountProvider = Provider<int>(
  (ref) => ref.watch(activeJobsProvider).length,
);

/// `pendingCount` derived.
final pendingMatchesCountProvider = Provider<int>(
  (ref) => ref.watch(jobsClientProvider).pendingMatches.length,
);

final clarificationCountProvider = Provider<int>(
  (ref) => ref.watch(jobsClientProvider).clarificationCount,
);
