/// Updates offline mode optimistically and rolls it back if the request
/// fails.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api.dart';
import 'server_session.dart';

/// Immutable offline mode snapshot.
class OfflineModeState {
  final bool isOffline;
  final bool hasDatabases;
  final bool loading;

  const OfflineModeState({
    this.isOffline = false,
    this.hasDatabases = false,
    this.loading = false,
  });

  OfflineModeState copyWith({
    bool? isOffline,
    bool? hasDatabases,
    bool? loading,
  }) => OfflineModeState(
    isOffline: isOffline ?? this.isOffline,
    hasDatabases: hasDatabases ?? this.hasDatabases,
    loading: loading ?? this.loading,
  );

  @override
  bool operator ==(Object other) =>
      other is OfflineModeState &&
      other.isOffline == isOffline &&
      other.hasDatabases == hasDatabases &&
      other.loading == loading;

  @override
  int get hashCode => Object.hash(isOffline, hasDatabases, loading);
}

class OfflineModeController extends Notifier<OfflineModeState> {
  @override
  OfflineModeState build() {
    ref.watch(serverDataRevisionProvider);
    return const OfflineModeState();
  }

  bool _isCurrent(int revision) =>
      ref.mounted && revision == ref.read(serverDataRevisionProvider);

  Future<void> init() async {
    final revision = ref.read(serverDataRevisionProvider);
    state = state.copyWith(loading: true);
    try {
      final res = await ref.read(apiClientProvider).getOfflineMode();
      if (!_isCurrent(revision)) return;
      state = OfflineModeState(
        isOffline: res.offlineMode,
        hasDatabases: res.hasDatabases,
        loading: false,
      );
    } catch (_) {
      // Ignore background init failure.
      if (_isCurrent(revision)) state = state.copyWith(loading: false);
    }
  }

  Future<void> toggle(bool enable) async {
    final revision = ref.read(serverDataRevisionProvider);
    final prev = state.isOffline;
    state = state.copyWith(isOffline: enable);
    try {
      final serverValue = await ref
          .read(apiClientProvider)
          .setOfflineMode(enable);
      if (_isCurrent(revision)) state = state.copyWith(isOffline: serverValue);
    } catch (e) {
      if (_isCurrent(revision)) state = state.copyWith(isOffline: prev);
      rethrow;
    }
  }

  void refresh(OfflineModeResponse data) {
    state = state.copyWith(
      isOffline: data.offlineMode,
      hasDatabases: data.hasDatabases,
    );
  }
}

final offlineModeProvider =
    NotifierProvider<OfflineModeController, OfflineModeState>(
      OfflineModeController.new,
    );
