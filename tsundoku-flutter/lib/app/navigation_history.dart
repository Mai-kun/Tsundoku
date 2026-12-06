import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/types/enums.dart';
import '../shared/types/models.dart';

/// Снимок состояния навигации для двунаправленной истории (`Back` / `Forward`).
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

  /// Сравнение целевого состояния маршрута (без учёта транзиентного `mediaItem`).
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

/// Состояние стека истории навигации с курсором текущей позиции.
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

/// Двунаправленный контроллер истории навигации (`Back` / `Forward`).
class NavigationHistoryNotifier extends Notifier<NavigationHistoryState> {
  static const int maxHistoryLength = 100;

  @override
  NavigationHistoryState build() {
    return const NavigationHistoryState(
      history: <AppNavigationState>[
        AppNavigationState(view: AppViews.home),
      ],
      currentIndex: 0,
    );
  }

  /// Записывает новое состояние, обрезая «хвост» Forward и пропуская дубликаты подряд.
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

  /// Заменяет текущую запись без создания нового шага (например, при восстановлении маршрута на старте).
  void replaceCurrent(AppNavigationState next) {
    final updated = List<AppNavigationState>.of(state.history);
    updated[state.currentIndex] = next;
    state = NavigationHistoryState(
      history: updated,
      currentIndex: state.currentIndex,
    );
  }

  /// Шаг назад по истории; возвращает восстановленное состояние или `null`.
  AppNavigationState? goBack() {
    if (!state.canGoBack) return null;
    final nextIndex = state.currentIndex - 1;
    state = NavigationHistoryState(
      history: state.history,
      currentIndex: nextIndex,
    );
    return state.history[nextIndex];
  }

  /// Шаг вперёд по истории; возвращает восстановленное состояние или `null`.
  AppNavigationState? goForward() {
    if (!state.canGoForward) return null;
    final nextIndex = state.currentIndex + 1;
    state = NavigationHistoryState(
      history: state.history,
      currentIndex: nextIndex,
    );
    return state.history[nextIndex];
  }

  /// Полный сброс стека к стартовому состоянию.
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
