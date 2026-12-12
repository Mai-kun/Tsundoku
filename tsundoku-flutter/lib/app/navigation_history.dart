import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/api/server_session.dart';
import '../shared/types/enums.dart';
import '../shared/types/models.dart';

/// A navigation snapshot for backward and forward history.
@immutable
class AppNavigationState {
  final AppView view;
  final String? mediaId;
  final MediaItem? mediaItem;
  final String? settingsTab;
  final String? listId;
  final String detailTab;

  const AppNavigationState({
    required this.view,
    this.mediaId,
    this.mediaItem,
    this.settingsTab,
    this.listId,
    this.detailTab = 'overview',
  });

  /// Compare route destinations without the transient media item.
  bool sameDestination(AppNavigationState other) {
    return view == other.view &&
        mediaId == other.mediaId &&
        settingsTab == other.settingsTab &&
        listId == other.listId &&
        detailTab == other.detailTab;
  }

  AppNavigationState copyWith({
    AppView? view,
    String? mediaId,
    MediaItem? mediaItem,
    String? settingsTab,
    String? listId,
    String? detailTab,
  }) {
    return AppNavigationState(
      view: view ?? this.view,
      mediaId: mediaId ?? this.mediaId,
      mediaItem: mediaItem ?? this.mediaItem,
      settingsTab: settingsTab ?? this.settingsTab,
      listId: listId ?? this.listId,
      detailTab: detailTab ?? this.detailTab,
    );
  }
}

/// Navigation entries and the cursor of the current entry.
@immutable
class NavigationHistoryState {
  final List<AppNavigationState> history;
  final int currentIndex;

  const NavigationHistoryState({
    required this.history,
    required this.currentIndex,
  });

  AppNavigationState get current => history[currentIndex];
  bool get canGoBack => currentIndex > 0;
  bool get canGoForward => currentIndex < history.length - 1;
}

/// Tracks backward and forward navigation.
class NavigationHistoryNotifier extends Notifier<NavigationHistoryState> {
  static const int maxHistoryLength = 100;

  @override
  NavigationHistoryState build() {
    ref.watch(serverDataRevisionProvider);
    return const NavigationHistoryState(
      history: <AppNavigationState>[AppNavigationState(view: AppViews.home)],
      currentIndex: 0,
    );
  }

  /// Discard forward history when navigating and ignore consecutive duplicates.
  void push(AppNavigationState next) {
    if (next.sameDestination(state.current)) {
      if (next.mediaItem != null && state.current.mediaItem == null) {
        final updated = List<AppNavigationState>.of(state.history);
        updated[state.currentIndex] = next;
        state = NavigationHistoryState(
          history: updated,
          currentIndex: state.currentIndex,
        );
      }
      return;
    }

    var nextList = <AppNavigationState>[
      ...state.history.sublist(0, state.currentIndex + 1),
      next,
    ];
    if (nextList.length > maxHistoryLength) {
      nextList = nextList.sublist(nextList.length - maxHistoryLength);
    }

    state = NavigationHistoryState(
      history: nextList,
      currentIndex: nextList.length - 1,
    );
  }

  /// Replace the current entry without creating a history step, such as on startup.
  void replaceCurrent(AppNavigationState next) {
    final updated = List<AppNavigationState>.of(state.history);
    updated[state.currentIndex] = next;
    state = NavigationHistoryState(
      history: updated,
      currentIndex: state.currentIndex,
    );
  }

  /// Remove a deleted franchise without leaving an invalid forward destination.
  AppNavigationState removeFranchise(String franchiseId) {
    bool keep(AppNavigationState entry) =>
        entry.view != AppViews.franchise || entry.mediaId != franchiseId;
    final previous = state.history
        .take(state.currentIndex)
        .where(keep)
        .toList();
    if (previous.isEmpty) {
      previous.add(const AppNavigationState(view: AppViews.home));
    }
    state = NavigationHistoryState(
      history: [
        ...previous,
        ...state.history.skip(state.currentIndex + 1).where(keep),
      ],
      currentIndex: previous.length - 1,
    );
    return state.current;
  }

  /// Move back, returning the restored snapshot or null.
  AppNavigationState? goBack() {
    if (!state.canGoBack) return null;
    final nextIndex = state.currentIndex - 1;
    state = NavigationHistoryState(
      history: state.history,
      currentIndex: nextIndex,
    );
    return state.history[nextIndex];
  }

  /// Move forward, returning the restored snapshot or null.
  AppNavigationState? goForward() {
    if (!state.canGoForward) return null;
    final nextIndex = state.currentIndex + 1;
    state = NavigationHistoryState(
      history: state.history,
      currentIndex: nextIndex,
    );
    return state.history[nextIndex];
  }

  /// Reset history to the initial snapshot.
  void reset(AppNavigationState initial) {
    state = NavigationHistoryState(
      history: <AppNavigationState>[initial],
      currentIndex: 0,
    );
  }
}

final navigationHistoryProvider =
    NotifierProvider<NavigationHistoryNotifier, NavigationHistoryState>(
      NavigationHistoryNotifier.new,
    );
