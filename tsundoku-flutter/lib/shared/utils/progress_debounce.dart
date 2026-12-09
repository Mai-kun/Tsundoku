import 'dart:async';

import 'package:flutter/widgets.dart';

typedef ProgressSender = Future<void> Function(String id, int value);

class ProgressDebounceOptions {
  final ProgressSender send;
  final void Function(String id, int value) onCommitted;
  final void Function(String id, Object error)? onError;
  final Duration? delay;

  const ProgressDebounceOptions({
    required this.send,
    required this.onCommitted,
    this.onError,
    this.delay,
  });
}

const Duration defaultDelay = Duration(seconds: 3);

final _activeDebouncers = <ProgressDebouncer>{};
AppLifecycleListener? _progressLifecycleListener;

/// Persist queued progress before a deliberate application exit.
Future<void> flushPendingProgressWrites() async {
  await Future.wait(_activeDebouncers.toList().map((entry) => entry.flush()));
}

void _flushForLifecycle() => unawaited(flushPendingProgressWrites());

class ProgressDebouncer {
  final ProgressDebounceOptions options;
  final Duration delay;
  Timer? _timer;
  ({String id, int value, ProgressSender send})? _pending;
  Future<void>? _sending;

  ProgressDebouncer(this.options) : delay = options.delay ?? defaultDelay;

  void _detachIfIdle() {
    if (_pending != null || _sending != null) return;
    _activeDebouncers.remove(this);
    if (_activeDebouncers.isEmpty) {
      _progressLifecycleListener?.dispose();
      _progressLifecycleListener = null;
    }
  }

  bool get hasPending => _pending != null;

  void schedule(String id, int value, {ProgressSender? send}) {
    _timer?.cancel();
    _pending = (id: id, value: value, send: send ?? options.send);
    _activeDebouncers.add(this);
    _progressLifecycleListener ??= AppLifecycleListener(
      onHide: _flushForLifecycle,
      onPause: _flushForLifecycle,
      onDetach: _flushForLifecycle,
    );
    _timer = Timer(delay, () => unawaited(flush()));
  }

  Future<void> flush() async {
    _timer?.cancel();
    _timer = null;
    final sending = _sending;
    if (sending != null) {
      await sending;
      if (_timer != null) return;
      return flush();
    }

    final task = _pending;
    if (task == null) return;
    _pending = null;
    final completed = Completer<void>();
    _sending = completed.future;
    try {
      await task.send(task.id, task.value);
      options.onCommitted(task.id, task.value);
    } catch (error) {
      options.onError?.call(task.id, error);
    } finally {
      _sending = null;
      completed.complete();
      _detachIfIdle();
    }
  }

  /// Drop a queued write and wait for an in-flight write before sending undo.
  Future<void> cancel() async {
    _timer?.cancel();
    _timer = null;
    _pending = null;
    _detachIfIdle();
    await _sending;
  }
}
