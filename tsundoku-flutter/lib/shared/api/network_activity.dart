/// Tracks active requests using a Riverpod notifier and timer.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Global request counter used by the header and background jobs spinners.
class NetworkActivityController extends Notifier<int> {
  /// Safety fallback: network activity indicator never stays active longer
  /// than 15s.
  static const Duration _safetyTimeout = Duration(milliseconds: 15000);

  Timer? _safetyTimer;

  @override
  int build() {
    ref.onDispose(() => _safetyTimer?.cancel());
    return 0;
  }

  void begin() {
    state = (state < 0 ? 0 : state) + 1;
    _armSafetyTimer();
  }

  void end([int count = 1]) {
    if (!ref.mounted) return;
    state = state > count ? state - count : 0;
    if (state == 0 && _safetyTimer != null) {
      _safetyTimer!.cancel();
      _safetyTimer = null;
    }
  }

  void reset() {
    state = 0;
    if (_safetyTimer != null) {
      _safetyTimer!.cancel();
      _safetyTimer = null;
    }
  }

  void _armSafetyTimer() {
    _safetyTimer?.cancel();
    _safetyTimer = Timer(_safetyTimeout, reset);
  }
}

/// Shared network activity provider.
final networkActivityProvider =
    NotifierProvider<NetworkActivityController, int>(
      NetworkActivityController.new,
    );

/// `$derived(this.activeRequests > 0)`.
final networkActivityLoadingProvider = Provider<bool>((ref) {
  return ref.watch(networkActivityProvider) > 0;
});
