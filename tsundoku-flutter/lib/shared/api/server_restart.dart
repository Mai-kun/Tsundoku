/// Tracks server restarts with a two-phase probe. Dio timeouts and deadlines
/// can be overridden in tests.
library;

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

export 'package:meta/meta.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api.dart';
import 'server_session.dart';

/// True while the backend is restarting after a storage-mode switch or an
/// update apply. The window survives the restart by design, so background
/// refreshes hit a short window of network errors: those failures are
/// expected and must not surface as error toasts.
class ServerRestartController extends Notifier<bool> {
  @override
  bool build() {
    ref.watch(serverSessionEpochProvider);
    return false;
  }

  /// Sets the current server restart status.
  void setRestarting(bool value) => state = value;

  void Function(bool) get reporter {
    final epoch = ref.read(serverSessionEpochProvider);
    return (restarting) {
      if (ref.mounted && epoch == ref.read(serverSessionEpochProvider)) {
        setRestarting(restarting);
      }
    };
  }

  /// Allows tests to set the restart status directly.
  @visibleForTesting
  void setForTest(bool value) => state = value;
}

final serverRestartProvider = NotifierProvider<ServerRestartController, bool>(
  ServerRestartController.new,
);

String _probeUrl() =>
    '/api/settings/storage?t=${DateTime.now().millisecondsSinceEpoch}';

Future<bool> _probe(TsundokuApi api, Duration timeout) async {
  try {
    final cancel = CancelToken();
    final response = await api.dio
        .get<dynamic>(
          _probeUrl(),
          options: Options(
            headers: api.authHeaders,
            sendTimeout: timeout,
            receiveTimeout: timeout,
            validateStatus: (_) => true,
          ),
          cancelToken: cancel,
        )
        .timeout(
          timeout,
          onTimeout: () {
            cancel.cancel();
            throw TimeoutException('Server restart probe timed out', timeout);
          },
        );
    final code = response.statusCode ?? 0;
    return code >= 200 && code < 300;
  } catch (_) {
    return false;
  }
}

Future<void> _sleep(Duration duration) => Future<void>.delayed(duration);

/// Wait for the current process to stop responding before checking the new
/// process. A successful response from the old process would trigger a
/// premature reload. If it never stops within the timeout, continue as if no
/// restart was scheduled. The caller keeps its loading state until this
/// finishes.
Future<void> waitForBackendRestart(
  TsundokuApi api,
  bool restartScheduled, {
  void Function(bool isRestarting)? onRestartingChange,
  Duration downWindow = const Duration(seconds: 5),
  Duration upWindow = const Duration(seconds: 20),
  Duration downProbeTimeout = const Duration(milliseconds: 400),
  Duration upProbeTimeout = const Duration(milliseconds: 800),
  Duration pollInterval = const Duration(milliseconds: 150),
}) async {
  try {
    onRestartingChange?.call(true);
    if (!restartScheduled) {
      return;
    }

    // Phase 1: the current server must go down (graceful shutdown fits in
    // ~2 s).
    final downDeadline = DateTime.now().add(downWindow);
    var wentDown = false;
    while (DateTime.now().isBefore(downDeadline)) {
      if (!await _probe(api, downProbeTimeout)) {
        wentDown = true;
        break;
      }
      await _sleep(pollInterval);
    }
    if (!wentDown) {
      // No restart happened (or it already finished before the first poll).
      return;
    }

    // Phase 2: the new process comes up and starts responding.
    final upDeadline = DateTime.now().add(upWindow);
    while (DateTime.now().isBefore(upDeadline)) {
      if (await _probe(api, upProbeTimeout)) {
        return;
      }
      await _sleep(pollInterval);
    }
    throw TimeoutException(
      'The server did not respond after restarting',
      upWindow,
    );
  } finally {
    onRestartingChange?.call(false);
  }
}
