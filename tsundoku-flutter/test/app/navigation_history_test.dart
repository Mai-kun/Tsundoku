import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tsundoku_flutter/app/navigation_history.dart';
import 'package:tsundoku_flutter/shared/types/enums.dart';

void main() {
  test('NavigationHistoryNotifier tracks push, truncates forward tail, and deduplicates consecutive identical destinations', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(navigationHistoryProvider.notifier);

    expect(container.read(navigationHistoryProvider).current.view, AppViews.home);
    expect(container.read(navigationHistoryProvider).canGoBack, isFalse);
    expect(container.read(navigationHistoryProvider).canGoForward, isFalse);

    notifier.push(const AppNavigationState(view: AppViews.stats));
    notifier.push(const AppNavigationState(view: AppViews.stats)); // duplicate ignored
    notifier.push(const AppNavigationState(view: AppViews.settings, settingsTab: 'sources'));
    notifier.push(const AppNavigationState(view: AppViews.settings, settingsTab: 'appearance'));

    expect(container.read(navigationHistoryProvider).history.length, 4);
    expect(container.read(navigationHistoryProvider).currentIndex, 3);

    // Back x2 -> stats
    expect(notifier.goBack()?.settingsTab, 'sources');
    expect(notifier.goBack()?.view, AppViews.stats);
    expect(container.read(navigationHistoryProvider).canGoForward, isTrue);

    // Forward -> settings/sources
    final fwd = notifier.goForward();
    expect(fwd?.view, AppViews.settings);
    expect(fwd?.settingsTab, 'sources');

    // Pushing new destination from middle truncates tail (appearance)
    notifier.push(const AppNavigationState(view: AppViews.detail, mediaId: 'm1'));
    final state = container.read(navigationHistoryProvider);
    expect(state.history.length, 4);
    expect(state.canGoForward, isFalse);
    expect(state.current.mediaId, 'm1');
  });
}
